// How far the AI's estimates of photographed meals are from what was weighed.
//
//   GCLOUD_PROJECT=compound-development node scripts/food-ai-accuracy.js meals [folder]
//   GCLOUD_PROJECT=compound-development node scripts/food-ai-accuracy.js nutrition5k [dishes]
//
// `meals` reads photos of your own meals, and their weighed figures, from a folder outside git
// (weighed-meals/ unless you name one). Its meals.json is a list of
//   { "photo": "lunch.jpg", "kcal": 640, "protein": 42, "carbs": 61, "fat": 24, "note": "cooked in butter" }
// A meal with a note is asked about without it and with it. `nutrition5k` asks about dishes of that public
// dataset (Thames et al. 2021, arXiv:2103.03375), photographed from above in a canteen: a baseline, not what anyone here eats.
//
// Needs application-default credentials with Vertex AI access in that project, and writes nothing there. Run it
// before and after changing the prompt or the model (EVAL_MODEL tries another), on the same meals.

import { readFileSync, realpathSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { genkit } from "genkit";
import { vertexAI } from "@genkit-ai/google-genai";
import { analyzePhoto } from "../food-ai.js";

const FIGURES = ["kcal", "protein", "carbs", "fat"];
const AT_ONCE = 8;

// What the foods of an answer come to.
export const total = (items) => {
    const sum = (key) => items.reduce((all, item) => all + (item[key] ?? 0), 0);
    return { kcal: sum("calories"), protein: sum("proteinGrams"), carbs: sum("carbGrams"), fat: sum("fatGrams") };
};

// `error`: the mean miss of a meal as a share of the mean meal, as in the published comparisons. `bias`: how far all
// of them are off together, so a minus says too low. `within20`: the share of meals less than 20% out.
export function score(pairs, figure) {
    const known = pairs.filter(({ weighed }) => Number.isFinite(weighed[figure]));
    const sum = (value) => known.reduce((all, pair) => all + value(pair), 0);
    const truth = sum(({ weighed }) => weighed[figure]);
    if (!truth) return null;
    const miss = ({ weighed, guessed }) => guessed[figure] - weighed[figure];
    return {
        meals: known.length,
        error: sum((pair) => Math.abs(miss(pair))) / truth,
        bias: sum(miss) / truth,
        within20: sum((pair) => (Math.abs(miss(pair)) <= 0.2 * pair.weighed[figure] ? 1 : 0)) / known.length,
    };
}

function ownMeals(folder) {
    return JSON.parse(readFileSync(join(folder, "meals.json"), "utf8")).map((meal) => ({
        name: meal.photo, weighed: meal, note: meal.note, photo: async () => readFileSync(join(folder, meal.photo)),
    }));
}

async function nutrition5k(count) {
    const root = "https://storage.googleapis.com/nutrition5k_dataset/nutrition5k_dataset";
    const read = async (path) => {
        const response = await fetch(`${root}/${path}`);
        if (!response.ok) throw new Error(`${response.status} for ${path}`);
        return Buffer.from(await response.arrayBuffer());
    };
    const ids = (await read("dish_ids/splits/depth_test_ids.txt")).toString().split("\n").filter(Boolean);
    const rows = new Map((await read("metadata/dish_metadata_cafe1.csv")).toString().split("\n").map((line) => {
        const [id, kcal, , fat, carbs, protein] = line.split(",");
        return [id, { kcal: +kcal, fat: +fat, carbs: +carbs, protein: +protein }];
    }));
    // The same ones each time, from across the list. Nearly empty plates say nothing about a meal.
    const dishes = ids.filter((id) => rows.get(id)?.kcal >= 100);
    const step = Math.max(1, Math.floor(dishes.length / count));
    return dishes.filter((_, index) => index % step === 0).slice(0, count).map((id) => ({
        name: id, weighed: rows.get(id), photo: () => read(`imagery/realsense_overhead/${id}/rgb.png`),
    }));
}

async function run([kind, argument]) {
    const meals = kind === "meals" ? ownMeals(argument ?? fileURLToPath(new URL("../../weighed-meals", import.meta.url)))
        : kind === "nutrition5k" ? await nutrition5k(Number(argument ?? 30)) : null;
    if (!meals?.length) throw new Error("Say `meals [folder]` or `nutrition5k [dishes]`.");
    const project = process.env.GCLOUD_PROJECT ?? "compound-development";
    const name = process.env.EVAL_MODEL ?? "gemini-3.8-flash";
    const ai = genkit({ plugins: [vertexAI({ projectId: project, location: "us" })] });
    const model = vertexAI.model(name, { thinkingConfig: { thinkingLevel: "LOW" } }); // index.js TEXT_MODEL
    const runs = Number(process.env.RUNS ?? 2);

    const questions = meals.flatMap((meal) => [undefined, ...(meal.note ? [meal.note] : [])]
        .flatMap((note) => Array.from({ length: runs }, () => ({ meal, note }))));
    const answers = [];
    const failures = [];
    const ask = async () => {
        for (let question = questions.shift(); question; question = questions.shift()) {
            const { meal, note } = question;
            try {
                meal.base64 ??= meal.photo().then((photo) => photo.toString("base64"));
                const items = await analyzePhoto(ai, model, await meal.base64, { note });
                if (!items.length) throw new Error("no foods");
                answers.push({ name: meal.name, note, weighed: meal.weighed, guessed: total(items) });
            } catch (error) {
                failures.push(`${meal.name}: ${error.message}`);
            }
        }
    };
    await Promise.all(Array.from({ length: AT_ONCE }, ask));

    console.log(`${name}, ${meals.length} meals, ${runs} runs each, ${failures.length} without an answer`);
    for (const failure of failures) console.log(`  ${failure}`);
    for (const { name: meal, note, weighed, guessed } of answers.sort((one, other) => one.name.localeCompare(other.name))) {
        console.log(`  ${meal}${note ? " + note" : ""}: ${FIGURES.map((key) => `${key} ${Math.round(guessed[key])}/${Math.round(weighed[key])}`).join("  ")}`);
    }
    const percent = (share) => `${Math.round(share * 100)}%`;
    const noted = new Set(answers.filter(({ note }) => note).map(({ name: meal }) => meal));
    const groups = [["Photo alone", answers.filter(({ note }) => !note)]];
    if (noted.size) {
        groups.push(["Photo alone, meals with a note", answers.filter((answer) => !answer.note && noted.has(answer.name))]);
        groups.push(["Photo and note", answers.filter(({ note }) => note)]);
    }
    for (const [title, group] of groups) {
        console.log(title);
        for (const figure of FIGURES) {
            const result = score(group, figure);
            if (result) console.log(`  ${figure}: error ${percent(result.error)}, bias ${percent(result.bias)}, within 20% ${percent(result.within20)} (${result.meals} answers)`);
        }
    }
    if (!answers.length) process.exitCode = 1;
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) await run(process.argv.slice(2));
