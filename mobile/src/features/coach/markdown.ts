/** A stretch of the coach's text in one style. */
export type Run = { text: string; isStrong?: boolean; isEmphasized?: boolean };

const styles = /\*\*(.+?)\*\*|(?<![\p{L}\p{N}*])\*(?![\s*])(.+?)(?<!\s)\*(?![\p{L}\p{N}*])|(?<![\p{L}\p{N}_])_(?![\s_])(.+?)(?<!\s)_(?![\p{L}\p{N}_])|`([^`]+)`|\[([^\]]+)\]\([^)\s]+\)/gu;

/** A line's heading marks and bullets, as they are to be read. */
function line(text: string): string {
  const heading = /^\s{0,3}#{1,6}\s+(.*?)\s*#*$/.exec(text)?.[1];
  if (heading !== undefined) return heading ? `**${heading.replaceAll('**', '')}**` : '';
  return text.replace(/^(\s*)[-*+]\s+/, '$1•\u00A0');
}

/**
 * The light Markdown the coach writes: bold, italics, headings and lists. What doesn't pair up shows as it came,
 * except in an answer still being written, where the end of a bold stretch is yet to come.
 */
export function runsOf(markdown: string, isStreaming = false): Run[] {
  const lines = markdown.trimEnd().split('\n').map(line);
  const last = lines.length - 1;
  if (isStreaming && (lines[last]!.split('**').length - 1) % 2 === 1) lines[last] = lines[last]!.endsWith('**') ? lines[last]!.slice(0, -2) : `${lines[last]}**`;
  const text = lines.join('\n');
  const runs: Run[] = [];
  let from = 0;
  for (const match of text.matchAll(styles)) {
    const [whole, strong, starred, underlined, code, link] = match;
    if (match.index > from) runs.push({ text: text.slice(from, match.index) });
    const emphasized = starred ?? underlined;
    runs.push(strong !== undefined ? { text: strong, isStrong: true } : emphasized !== undefined ? { text: emphasized, isEmphasized: true } : { text: code ?? link! });
    from = match.index + whole.length;
  }
  if (from < text.length) runs.push({ text: text.slice(from) });
  return runs;
}

/** For copying, and for VoiceOver. */
export const plainText = (markdown: string) => runsOf(markdown).map(({ text }) => text).join('');
