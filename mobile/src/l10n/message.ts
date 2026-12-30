/**
 * The part of ICU MessageFormat the catalog uses: `{name}`, `plural` and `select`, nested.
 *
 * Hermes has no `Intl.PluralRules`, which every ICU library needs. English and Spanish tell only
 * one from other, and the catalog writes that as `=1`, so none is needed here.
 */
export type Argument = string | number;

/** `message` with its placeholders filled in. Throws on a malformed message or a missing argument. */
export function formatMessage(message: string, args: Readonly<Record<string, Argument>> = {}): string {
  let at = 0;

  const fail = (reason: string): never => {
    throw new Error(`${reason} at ${at} in "${message}"`);
  };
  const skipSpace = () => {
    while (/\s/.test(message.charAt(at))) at++;
  };
  /** Everything up to the first of `stops`, trimmed. */
  const word = (stops: string): string => {
    const start = at;
    while (at < message.length && !stops.includes(message.charAt(at))) at++;
    return message.slice(start, at).trim();
  };
  const expect = (character: string) => {
    if (message.charAt(at) !== character) fail(`Expected ${character}`);
    at++;
  };

  const text = (isNested: boolean): string => {
    let result = '';
    while (at < message.length) {
      const character = message.charAt(at);
      if (character === '{') {
        at++;
        result += placeholder();
      } else if (character === '}') {
        if (!isNested) fail('Unexpected }');
        return result;
      } else {
        result += character;
        at++;
      }
    }
    if (isNested) fail('Expected }');
    return result;
  };

  const placeholder = (): string => {
    const name = word(',}');
    const value = args[name] ?? fail(`No value for {${name}}`);
    if (message.charAt(at) === '}') {
      at++;
      return String(value);
    }
    expect(',');
    const kind = word(',}');
    if (kind !== 'plural' && kind !== 'select') fail(`Unknown format "${kind}"`);
    expect(',');

    const exact = kind === 'plural' ? `=${value}` : String(value);
    const category = kind === 'plural' && value === 1 ? 'one' : undefined;
    const branches = new Map<string, string>();
    for (skipSpace(); message.charAt(at) !== '}'; skipSpace()) {
      const branch = word('{}');
      expect('{');
      branches.set(branch, text(true));
      expect('}');
    }
    at++;
    return branches.get(exact) ?? (category && branches.get(category)) ?? branches.get('other') ?? fail(`No branch for ${name}`);
  };

  return text(false);
}
