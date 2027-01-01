// The food callables' questions against the real model: a meal in words, a label, and a photo.
//
//   GCLOUD_PROJECT=compound-development node scripts/food-ai-eval.js [photo.jpg]
//
// Needs application-default credentials with Vertex AI access in that project, and writes nothing. Run it
// after changing a prompt or a schema in food-ai.js, the model, or genkit's version.

import { readFileSync } from "node:fs";
import { genkit } from "genkit";
import { vertexAI } from "@genkit-ai/google-genai";
import { analyzePhoto, describeMeal, readLabel } from "../food-ai.js";

const project = process.env.GCLOUD_PROJECT ?? "compound-development";
const ai = genkit({ plugins: [vertexAI({ projectId: project, location: "us" })] });
// index.js TEXT_MODEL; EVAL_MODEL tries another.
const model = vertexAI.model(process.env.EVAL_MODEL ?? "gemini-3.8-flash", { thinkingConfig: { thinkingLevel: "LOW" } });
const RUNS = 3;

const between = (value, low, high) => value >= low && value <= high;
const kcal = (items) => items.reduce((sum, item) => sum + item.calories, 0);
const meal = (words, low, high) => ({
    name: words, ask: () => describeMeal(ai, model, words), good: (items) => items.length > 0 && between(kcal(items), low, high),
});
const label = (name, text, expected) => ({
    name, ask: () => readLabel(ai, model, text),
    good: (answer) => Object.entries(expected).every(([key, value]) => (value === null ? answer[key] === null : Math.abs(answer[key] - value) < 0.6)),
});

const CASES = [
    meal("Bowl of crisps", 120, 700),
    meal("crisps", 80, 500),
    meal("Two eggs on toast", 180, 600),
    meal("Un bol de avena con plátano", 150, 700),
    {
        name: "named in Spanish", ask: () => describeMeal(ai, model, "two eggs on toast", { language: "Spanish" }),
        good: (items) => items.some((item) => /huevo/i.test(item.name)),
    },
    { name: "no food", ask: () => describeMeal(ai, model, "asdf qwerty"), good: (items) => items.length === 0 },
    label("label per 100 g", "Oat Biscuits. Nutrition per 100 g: Energy 1912 kJ / 456 kcal. Fat 18.2 g of which saturates 3.1 g. "
        + "Carbohydrate 62 g of which sugars 21 g. Fibre 6.4 g. Protein 8.1 g. Salt 0.5 g.",
    { calories: 456, fatTotal: 18.2, carbs: 62, protein: 8.1, sodiumMg: 200, ironMg: null }),
    label("label per serving", "Protein Bar. Serving size 1 bar (40 g). Amount per serving: Calories 160. Total Fat 6 g. "
        + "Total Carbohydrate 14 g. Protein 12 g. Sodium 100 mg.",
    { calories: 400, fatTotal: 15, carbs: 35, protein: 30, sodiumMg: 250, ironMg: null }),
];
const photo = process.argv[2];
if (photo) {
    const base64 = readFileSync(photo).toString("base64");
    CASES.push({ name: photo, ask: () => analyzePhoto(ai, model, base64), good: (items) => items.length > 0 && kcal(items) > 0 });
}

let failed = 0;
await Promise.all(CASES.map(async ({ name, ask, good }) => {
    for (let run = 1; run <= RUNS; run++) {
        const answer = await ask().catch((error) => ({ error: error.message }));
        const passed = !answer.error && good(answer);
        if (!passed) failed++;
        console.log(`${passed ? "PASS" : "FAIL"} ${name} #${run}${passed && run > 1 ? "" : ` ${JSON.stringify(answer)}`}`);
    }
}));
console.log(failed ? `${failed} failed` : "All passed");
process.exitCode = failed ? 1 : 0;
