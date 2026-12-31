import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

const app = join(__dirname, 'app');
const routes = readdirSync(app, { recursive: true, encoding: 'utf8' }).filter((file) => file.endsWith('.tsx'));

/** Without one, an error in the route takes the whole app down. */
it.each(routes)('%s contains its own errors', (file) => {
  expect(readFileSync(join(app, file), 'utf8')).toMatch(/^export \{ (Screen|Cover)Error as ErrorBoundary \} from '@\/ScreenError';$/m);
});
