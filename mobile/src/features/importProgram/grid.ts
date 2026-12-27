/** Spreadsheets and CSV files as a grid of cells (`sheet_readers.dart`). */
import { DOMParser, type Element, type Node } from '@xmldom/xmldom';
import { strFromU8, unzipSync } from 'fflate';

import { ImportError } from './errors';

export type Cell = {
  /** What the cell shows. */
  text: string;
  /** Set when it holds a date, which is what Excel makes of "6-8". */
  date?: { month: number; day: number };
  link?: string;
};
/** Rows from the top. An empty cell is missing. */
export type Grid = readonly (readonly (Cell | undefined)[])[];

/** UTF-8, or Latin-1 when it isn't that. */
export function decodedText(bytes: Uint8Array): string {
  try {
    const text = strFromU8(bytes);
    // What a decoder that doesn't throw puts in place of bytes it can't read.
    if (!text.includes('\uFFFD')) return text;
  } catch {
    // Not UTF-8.
  }
  return strFromU8(bytes, true);
}

/** RFC 4180: quoted fields, quotes doubled inside them, and any kind of line ending. */
export function csvGrid(text: string): Grid {
  const rows: string[][] = [];
  let row: string[] = [];
  let field = '';
  let isQuoted = false;
  let isAfterQuote = false;
  const endField = () => {
    row.push(field);
    field = '';
    isAfterQuote = false;
  };
  const endRow = () => {
    endField();
    rows.push(row);
    row = [];
  };
  for (const letter of text.replace(/^\uFEFF+/, '').replace(/\r\n/g, '\n').replace(/\r/g, '\n')) {
    if (isQuoted) {
      isAfterQuote = letter === '"';
      if (isAfterQuote) isQuoted = false;
      else field += letter;
    } else if (letter === '"') {
      // Straight after a closing quote, it is a quote itself.
      if (isAfterQuote) field += '"';
      isQuoted = true;
    } else if (letter === ',') endField();
    else if (letter === '\n') endRow();
    else field += letter;
  }
  if (field || row.length > 0 || isAfterQuote) endRow();
  return rows.map((fields) => fields.map((one) => (one ? { text: one } : undefined)));
}

/** The first sheet of an `.xlsx`. */
export function xlsxGrid(bytes: Uint8Array): Grid {
  try {
    return workbookGrid(unzipSync(bytes, { filter: ({ name }) => /\.(xml|rels)$/.test(name) }));
  } catch {
    throw new ImportError({ kind: 'unreadable' });
  }
}

type Files = Record<string, Uint8Array>;
type Place = { row: number; column: number };
const keyOf = ({ row, column }: Place) => `${row},${column}`;

/** A range merged across a whole row would otherwise make every row thousands of cells wide. */
const lastMergedColumn = 255;

function workbookGrid(files: Files): Grid {
  const path = firstSheetPath(files);
  const sheet = xml(files, path);
  if (!sheet) throw new ImportError({ kind: 'unreadable' });
  const strings = xml(files, 'xl/sharedStrings.xml');
  const shared = strings ? childrenOf(strings, 'si').map(richText) : [];
  const styles = xml(files, 'xl/styles.xml');
  const dateStyles = styles ? dateStylesOf(styles) : new Set<number>();
  const links = linksOf(files, sheet, path);

  const cells = new Map<string, Cell & { place: Place }>();
  for (const element of within(sheet, 'c')) {
    const place = placeOf(attribute(element, 'r'));
    const cell = place && cellOf(element, shared, dateStyles);
    if (cell) cells.set(keyOf(place), { ...cell, link: links.get(keyOf(place)), place });
  }
  for (const merged of within(sheet, 'mergeCell')) {
    const [first, last] = (attribute(merged, 'ref') ?? '').split(':').map(placeOf);
    const cell = first && last && cells.get(keyOf(first));
    if (!cell) continue;
    for (let row = first.row; row <= last.row; row++) {
      for (let column = first.column; column <= Math.min(last.column, lastMergedColumn); column++) cells.set(keyOf({ row, column }), { ...cell, place: { row, column } });
    }
  }
  const places = [...cells.values()].map(({ place }) => place);
  const width = places.reduce((most, { column }) => Math.max(most, column + 1), 0);
  const height = places.reduce((most, { row }) => Math.max(most, row + 1), 0);
  return Array.from({ length: height }, (_, row) =>
    Array.from({ length: width }, (_unused, column) => {
      const cell = cells.get(keyOf({ row, column }));
      return cell && { text: cell.text, date: cell.date, link: cell.link };
    }),
  );
}

function xml(files: Files, path: string): Element | undefined {
  const file = files[path];
  return file && (new DOMParser().parseFromString(strFromU8(file), 'text/xml').documentElement ?? undefined);
}

/** The workbook names its sheets by the id of a relationship, which names the file. */
function firstSheetPath(files: Files): string {
  const workbook = xml(files, 'xl/workbook.xml');
  const relationships = xml(files, 'xl/_rels/workbook.xml.rels');
  const first = workbook && within(workbook, 'sheet')[0];
  const id = first && attribute(first, 'id');
  const relationship = relationships && id && within(relationships, 'Relationship').find((one) => attribute(one, 'Id') === id);
  const target = relationship && attribute(relationship, 'Target');
  if (!target) throw new ImportError({ kind: 'unreadable' });
  return target.startsWith('/') ? target.slice(1) : `xl/${target}`;
}

/** Each cell's link out of the workbook. One to somewhere within it has no relationship. */
function linksOf(files: Files, sheet: Element, path: string): Map<string, string> {
  const relationships = xml(files, path.replace(/([^/]+)$/, '_rels/$1.rels'));
  const targets = new Map(relationships ? within(relationships, 'Relationship').map((one) => [attribute(one, 'Id'), attribute(one, 'Target')]) : []);
  return new Map(
    within(sheet, 'hyperlink').flatMap((element): [string, string][] => {
      const place = placeOf(attribute(element, 'ref')?.split(':')[0]);
      const id = attribute(element, 'id');
      const target = id && targets.get(id);
      return place && target ? [[keyOf(place), target]] : [];
    }),
  );
}

/** The styles whose number format is a date: the built-in ones, and any with a day, month or year outside quotes and brackets. */
function dateStylesOf(styles: Element): Set<number> {
  const formats = new Set(['14', '15', '16', '17', '18', '19', '20', '21', '22']);
  for (const format of within(styles, 'numFmt')) {
    const id = attribute(format, 'numFmtId');
    const code = attribute(format, 'formatCode');
    if (id && code && /[dmy]/i.test(code.replace(/"[^"]*"|\[[^\]]*\]/g, ''))) formats.add(id);
  }
  const [used] = childrenOf(styles, 'cellXfs');
  return new Set((used ? childrenOf(used, 'xf') : []).flatMap((one, index) => (formats.has(attribute(one, 'numFmtId') ?? '') ? [index] : [])));
}

function cellOf(element: Element, shared: readonly string[], dateStyles: ReadonlySet<number>): Cell | undefined {
  const [value] = childrenOf(element, 'v').map(ownText);
  const kind = attribute(element, 't');
  if (kind === 'inlineStr') {
    const [inline] = childrenOf(element, 'is');
    return inline && { text: richText(inline) };
  }
  if (value === undefined) return undefined;
  switch (kind) {
    case 's': {
      const text = shared[Number(value)];
      return text === undefined ? undefined : { text };
    }
    case 'b':
      return { text: value === '1' ? 'TRUE' : 'FALSE' };
    case 'd':
      return { text: value, date: isoDate(value) };
    case 'str':
    case 'e':
      return { text: value };
  }
  const number = Number(value);
  if (value.trim() === '' || !Number.isFinite(number)) return { text: value };
  if (!dateStyles.has(Number(attribute(element, 's') ?? NaN))) return { text: String(number) };
  // Days, with 1 January 1970 as 25,569.
  const text = new Date(Math.round((number - 25569) * 86400e3)).toISOString().slice(0, 10);
  return { text, date: isoDate(text) };
}

/** The day a date is written as. It is never made a moment, which another time zone would put on another day. */
export function isoDate(text: string): Cell['date'] {
  const [, year, month, day] = /^\s*(\d{4})-(\d{2})-(\d{2})(?:T.*)?\s*$/.exec(text)?.map(Number) ?? [];
  if (!year || !month || !day) return undefined;
  const date = new Date(Date.UTC(year, month - 1, day));
  return date.getUTCMonth() === month - 1 && date.getUTCDate() === day ? { month, day } : undefined;
}

/** "B12" */
function placeOf(text: string | undefined): Place | undefined {
  const [, letters, digits] = /^([A-Za-z]+)([1-9]\d*)$/.exec(text ?? '') ?? [];
  if (!letters) return undefined;
  const column = [...letters.toUpperCase()].reduce((sum, letter) => sum * 26 + letter.charCodeAt(0) - 64, 0);
  return { row: Number(digits) - 1, column: column - 1 };
}

// XML, by local name whatever the prefix.

const within = (node: Element, name: string): Element[] => Array.from(node.getElementsByTagNameNS('*', name));
const isElement = (node: Node): node is Element => node.nodeType === 1;
const childrenOf = (node: Element, name: string): Element[] => Array.from(node.childNodes).filter(isElement).filter(({ localName }) => localName === name);
const attribute = (node: Element, name: string): string | undefined => Array.from(node.attributes).find(({ localName }) => localName === name)?.value;
/** The text directly inside, as text or CDATA. */
const ownText = (node: Element): string => Array.from(node.childNodes).map((child) => (child.nodeType === 3 || child.nodeType === 4 ? (child.nodeValue ?? '') : '')).join('');
/** A string's text across its runs, without the ones that say how to pronounce it. */
const richText = (node: Element): string =>
  Array.from(node.childNodes)
    .filter(isElement)
    .map((child) => (child.localName === 't' ? ownText(child) : child.localName === 'r' ? childrenOf(child, 't').map(ownText).join('') : ''))
    .join('');
