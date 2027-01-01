import { readFileSync } from "node:fs";

const read = (path) => readFileSync(new URL(path, import.meta.url), "utf8");

// The installed versions of the Gemini library and the models the functions call: what live-check.js passed with
// (live-check.json), and what `npm test` holds it to.
export function aiVersions() {
    const { packages } = JSON.parse(read("../package-lock.json"));
    const code = read("../index.js").replace(/^\s*\/\/.*$/gm, "");
    return {
        libraries: Object.fromEntries(["genkit", "@genkit-ai/google-genai"].map((name) => [name, packages[`node_modules/${name}`].version])),
        models: [...new Set(code.match(/(?<=")(gemini|imagen)-[^"]+/g))].sort(),
    };
}
