/**
 * How a Firestore value is read and written, matching the Swift app's decoder
 * (`firestore_values.dart` in the Flutter app). A model is a table of these, and
 * `contract.test.ts` holds every model to the fixtures in `contracts/firestore`.
 */
export interface Codec<T> {
  /** Reads a stored value; `undefined` is a field that is not there. Throws on one it can't read. */
  decode(value: unknown): T;
  /** The value to store; `undefined` leaves the field out. */
  encode(value: T): unknown;
}

export type Value<C> = C extends Codec<infer T> ? T : never;
export type Stored = Record<string, unknown>;

function check<T>(what: string, matches: (value: unknown) => value is T): Codec<T> {
  return {
    decode(value) {
      if (!matches(value)) throw new TypeError(`Expected ${what}, found ${JSON.stringify(value)}`);
      return value;
    },
    encode: (value) => value,
  };
}

export const string = check('a string', (value) => typeof value === 'string');
export const boolean = check('a boolean', (value) => typeof value === 'boolean');
/** Any number. Firestore stores a whole one as an integer, which every client reads as a double. */
export const double = check('a number', (value) => typeof value === 'number');
export const int = check('a whole number', (value): value is number => Number.isInteger(value));
export const date = check('a date', (value) => value instanceof Date);
export const map = check(
  'a map',
  (value): value is Stored => typeof value === 'object' && value !== null && !Array.isArray(value) && !(value instanceof Date),
);

/** One of a fixed set of strings; any other fails. */
export function oneOf<const T extends string>(values: readonly T[]): Codec<T> & { values: readonly T[] } {
  return { ...check(`one of ${values.join(', ')}`, (value): value is T => values.some((known) => known === value)), values };
}

/** A string that should be one of `values`, but is kept as it is when it isn't, so a newer client's survives. */
export function openOneOf<const T extends string>(_values: readonly T[]): Codec<T | (string & {})> {
  return string;
}

/** Missing or null reads as `undefined`, which is left out when written. */
export function optional<T>(codec: Codec<T>): Codec<T | undefined> {
  return {
    decode: (value) => (value == null ? undefined : codec.decode(value)),
    encode: (value) => (value === undefined ? undefined : codec.encode(value)),
  };
}

/** Missing or null reads as `fallback`; anything else must be readable. */
export function withDefault<T>(codec: Codec<T>, fallback: T): Codec<T> {
  return { ...codec, decode: (value) => (value == null ? fallback : codec.decode(value)) };
}

/** Whatever can't be read, missing included, reads as `fallback` (Swift's `try?`). */
export function lenient<T>(codec: Codec<T>): Codec<T | undefined>;
export function lenient<T>(codec: Codec<T>, fallback: T): Codec<T>;
export function lenient<T>(codec: Codec<T>, fallback?: T): Codec<T | undefined> {
  return {
    decode(value) {
      try {
        return codec.decode(value);
      } catch {
        return fallback;
      }
    },
    encode: (value) => (value === undefined ? undefined : codec.encode(value)),
  };
}

/** Unreadable or missing reads as null, and null is written as null rather than left out. */
export function lenientNull<T>(codec: Codec<T>): Codec<T | null> {
  const read = lenient(codec);
  return { decode: (value) => read.decode(value) ?? null, encode: (value) => (value === null ? null : codec.encode(value)) };
}

const array = check('a list', (value): value is unknown[] => Array.isArray(value));

export function list<T>(codec: Codec<T>): Codec<T[]> {
  return {
    decode: (value) => array.decode(value).map((element) => codec.decode(element)),
    encode: (value) => value.map((element) => codec.encode(element)),
  };
}

/** An element that can't be read costs only itself, and anything but a list reads as empty. */
export function lossyList<T>(codec: Codec<T>): Codec<T[]> {
  const read = lenient(codec);
  return {
    ...list(codec),
    decode: (value) => (Array.isArray(value) ? value.map((element) => read.decode(element)).filter((element) => element !== undefined) : []),
  };
}

/** Missing or null reads as empty, and an empty list is left out when written. */
export function omitEmpty<T>(codec: Codec<T[]>): Codec<T[]> {
  return { ...withDefault(codec, []), encode: (value) => (value.length > 0 ? codec.encode(value) : undefined) };
}

/** A map with any keys and one kind of value. */
export function record<T>(codec: Codec<T>): Codec<Record<string, T>> {
  const each = <From, To>(value: Record<string, From>, change: (value: From) => To) =>
    Object.fromEntries(Object.entries(value).map(([key, element]) => [key, change(element)]));
  return { decode: (value) => each(map.decode(value), codec.decode), encode: (value) => each(value, codec.encode) };
}

/** Stores a field under a name that isn't its property's in snake_case. */
export function named<T>(name: string, codec: Codec<T>): Codec<T> & { name: string } {
  return { ...codec, name };
}

type Fields = Record<string, Codec<unknown>>;
type OptionalKeys<F> = { [K in keyof F]: undefined extends Value<F[K]> ? K : never }[keyof F];
type Simplify<T> = { [K in keyof T]: T[K] };
export type ModelValue<F> = Simplify<
  { [K in Exclude<keyof F, OptionalKeys<F>>]: Value<F[K]> } & { [K in OptionalKeys<F>]?: Value<F[K]> }
>;

export interface Model<F, T = ModelValue<F>> extends Codec<T> {
  encode(value: T): Stored;
  /** Each property's stored name. Queries and partial updates take field names only from here. */
  keys: { readonly [K in keyof F]: string };
  fields: F;
}

const snakeCase = (property: string) => property.replace(/[A-Z]/g, (letter) => `_${letter.toLowerCase()}`);

type ModelOptions = {
  /** `camel` stores each field under its property's own name, as some Swift models do. */
  naming?: 'snake' | 'camel';
  /** Fills in what an older document lacks, before the fields are read. */
  upgrade?: (stored: Stored) => Stored;
};

/** A document or nested map with known fields. Unknown ones are ignored when read. */
export function model<F extends Record<string, Codec<any>>>(fields: F, { naming = 'snake', upgrade }: ModelOptions = {}): Model<F> {
  const entries = Object.entries(fields as Fields).map(([property, codec]) => {
    const key = 'name' in codec ? (codec.name as string) : naming === 'snake' ? snakeCase(property) : property;
    return { property, key, codec };
  });
  return {
    fields,
    keys: Object.fromEntries(entries.map(({ property, key }) => [property, key])) as Model<F>['keys'],
    decode(value) {
      const stored = upgrade ? upgrade(map.decode(value)) : map.decode(value);
      const result: Record<string, unknown> = {};
      for (const { property, key, codec } of entries) {
        try {
          const decoded = codec.decode(stored[key]);
          if (decoded !== undefined) result[property] = decoded;
        } catch (error) {
          throw new TypeError(`${key}: ${error instanceof Error ? error.message : error}`);
        }
      }
      return result as ModelValue<F>;
    },
    encode(value) {
      const stored: Stored = {};
      for (const { property, key, codec } of entries) {
        const encoded = codec.encode((value as Record<string, unknown>)[property]);
        if (encoded !== undefined) stored[key] = encoded;
      }
      return stored;
    },
  };
}
