// Writes functions/coach-maths.js from src/coach.ts: `npm run build`. A deploy uploads only
// functions/, so the functions need their own file. With --check, fails when it is out of date.
import { readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { build } from "esbuild";

const target = fileURLToPath(new URL("../../functions/coach-maths.js", import.meta.url));
const { outputFiles } = await build({
    entryPoints: [fileURLToPath(new URL("../src/coach.ts", import.meta.url))],
    absWorkingDir: fileURLToPath(new URL("..", import.meta.url)),
    bundle: true,
    write: false,
    format: "esm",
    target: "node22",
    charset: "utf8",
    banner: {
        js: "// Generated from maths/src by `npm run build` in maths/. Do not edit: change the TypeScript there.",
    },
});
const [{ text }] = outputFiles;

if (!process.argv.includes("--check")) {
    writeFileSync(target, text);
} else if (readFileSync(target, "utf8") !== text) {
    console.error("functions/coach-maths.js is out of date. Run `npm run build` in maths/ and commit it.");
    process.exit(1);
}
