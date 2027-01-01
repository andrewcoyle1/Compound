// What the Gemini library really sends, and what it makes of a reply. Every other test stands in for the
// library itself, which is how genkit 1.45 broke the food callables unnoticed: it began to honor an option
// 1.42 had dropped. Here only the network is replaced.
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { genkit } from "genkit";
import { vertexAI } from "@genkit-ai/google-genai";
import { GoogleAuth } from "google-auth-library";
import { analyzePhoto, describeMeal, readLabel } from "./food-ai.js";
import { coachEnvironment, defineCoachTools, fixtureSource, runCoach } from "./coach.js";
import { FIXTURE_ACCOUNTS, FIXTURE_NOW } from "./coach-fixtures.js";
import { aiVersions } from "./scripts/ai-versions.js";

const index = readFileSync(new URL("./index.js", import.meta.url), "utf8");
const realFetch = globalThis.fetch;
const realToken = GoogleAuth.prototype.getAccessToken;
let sent = [];
let answer; // (body, url) => Response

before(() => {
    GoogleAuth.prototype.getAccessToken = async () => "token";
    globalThis.fetch = async (url, init) => {
        const body = JSON.parse(init.body);
        sent.push(body);
        return answer(body, String(url));
    };
});
after(() => {
    globalThis.fetch = realFetch;
    GoogleAuth.prototype.getAccessToken = realToken;
});

const gemini = (location) => genkit({ plugins: [vertexAI({ projectId: "demo", location })] });
// A model as index.js sets it up, read from there so that a change of model or settings is tested too.
function modelFromIndex(constant) {
    const [, name, config] = index.match(new RegExp(`const ${constant} = vertexAI\\.model\\(([^,]+), \\{ thinkingConfig: \\{ (.+?) \\} \\}\\)`));
    const model = name.startsWith("\"") ? JSON.parse(name) : index.match(new RegExp(`const ${name} = "([^"]+)"`))[1];
    const [key, value] = config.split(": ");
    return vertexAI.model(model, { thinkingConfig: { [key]: JSON.parse(value) } });
}

// The answer's shape as Gemini is told it, in either of the two APIs the library uses.
const schemaSent = (body) => body.response_format?.schema
    ?? body.generationConfig?.responseJsonSchema ?? body.generationConfig?.responseSchema;
// A reply in the API that was called.
const reply = (value) => (body, url) => Response.json(url.endsWith("/interactions")
    ? { id: "i", status: "completed", steps: [{ type: "model_output", content: [{ type: "text", text: JSON.stringify(value) }] }] }
    : { candidates: [{ index: 0, finishReason: "STOP", content: { role: "model", parts: [{ text: JSON.stringify(value) }] } }] });

test("the food calls tell Gemini the shape of the answer, and read it back", async () => {
    const ai = gemini("us");
    const model = modelFromIndex("TEXT_MODEL");
    const crisps = { name: "Crisps", amountGrams: 30, calories: 160, proteinGrams: 2, carbGrams: 15, fatGrams: 10 };

    for (const ask of [() => describeMeal(ai, model, "crisps"), () => analyzePhoto(ai, model, "AAAA")]) {
        sent = [];
        answer = reply({ items: [crisps] });
        assert.deepEqual(await ask(), [{ ...crisps, id: "1" }]);
        assert.equal(sent.length, 1);
        assert.deepEqual(Object.keys(schemaSent(sent[0])?.properties?.items?.items?.properties ?? {}).sort(), Object.keys(crisps).sort());
    }
    assert.match(JSON.stringify(sent[0]), /AAAA/, "the photo is sent");

    sent = [];
    const label = {
        name: "Bar", measurementMethod: "weight", figuresFor: "100", servingAmount: null, calories: 400, protein: 30, carbs: 35, fatTotal: 15,
        fatSaturated: null, fiber: null, sugar: null, sodiumMg: 250, potassiumMg: null, calciumMg: null, ironMg: null,
    };
    answer = reply(label);
    assert.equal((await readLabel(ai, model, "Energy 400 kcal")).calories, 400);
    assert.deepEqual(Object.keys(schemaSent(sent[0])?.properties ?? {}).sort(), Object.keys(label).sort());
});

test("the coach offers Gemini its tools, runs the one it asks for and streams the answer", async () => {
    const ai = gemini("eu");
    const source = fixtureSource(FIXTURE_ACCOUNTS.cutting);
    const event = (parts, finishReason) => new Response(
        `data: ${JSON.stringify({ candidates: [{ index: 0, finishReason, content: { role: "model", parts } }] })}\r\n\r\n`,
        { headers: { "Content-Type": "text/event-stream" } },
    );
    sent = [];
    answer = (_, url) => {
        assert.match(url, /^https:\/\/aiplatform\.eu\./, "the coach stays in the EU");
        return sent.length === 1 ? event([{ functionCall: { name: "get_steps", args: { days: 7 } } }], "STOP") : event([{ text: "About 10,500 a day." }], "STOP");
    };
    const streamed = [];
    const text = await runCoach({
        ai, model: modelFromIndex("COACH_MODEL"), tools: defineCoachTools(ai), config: { temperature: 0.3, maxOutputTokens: 4096 },
        source, env: await coachEnvironment(source, FIXTURE_NOW), history: [], message: "How are my steps?", context: null,
        onChunk: (chunk) => streamed.push(chunk),
    });
    assert.equal(text, "About 10,500 a day.");
    assert.deepEqual(streamed, [text]);
    assert.equal(sent.length, 2);
    assert.equal(sent[0].tools.flatMap((tool) => tool.functionDeclarations).length, 10);
    assert.match(JSON.stringify(sent[1].contents), /averagePerRecordedDay/, "the tool's answer goes back to the model");
});

test("no function asks for JSON without saying its shape", () => {
    for (const file of ["index.js", "food-ai.js", "coach.js", "coach-blocks.js"]) {
        const code = readFileSync(new URL(`./${file}`, import.meta.url), "utf8").replace(/^\s*\/\/.*$/gm, "");
        assert.doesNotMatch(code, /responseMimeType|format: "json"/, `${file}: pass output: { schema } instead`);
    }
});

// The real models are only ever asked by live-check.js, so this is what makes someone run it.
test("the Gemini library and models are the ones the live check last passed with", () => {
    const record = new URL("./scripts/live-check.json", import.meta.url);
    assert.ok(existsSync(record), "run scripts/live-check.js --local");
    const { libraries, models } = JSON.parse(readFileSync(record, "utf8"));
    assert.deepEqual({ libraries, models }, aiVersions(),
        "The library or a model changed since the real models were last tried. Run scripts/live-check.js --local on a computer "
        + "signed in to compound-development, and commit the live-check.json it writes.");
});

test("live-check.js calls every function", () => {
    const script = readFileSync(new URL("./scripts/live-check.js", import.meta.url), "utf8");
    const names = [...index.matchAll(/^export const (\w+) = on[A-Z]\w+\(/gm)].map(([, name]) => name);
    assert.ok(names.length >= 30);
    assert.deepEqual(names.filter((name) => !script.includes(name)), []);
});
