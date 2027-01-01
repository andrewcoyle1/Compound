import { test } from "node:test";
import assert from "node:assert/strict";
import { analyzePhoto, describeMeal, readLabel, FOOD_ITEMS, FOOD_LABEL } from "./food-ai.js";

const crisps = { name: "Potato crisps", amountGrams: 60, calories: 321, proteinGrams: 3.9, carbGrams: 31.8, fatGrams: 19.8 };

// Answers every call with `output`, and keeps what was asked.
function fakeAi(output) {
    const asked = [];
    return { asked, generate: async (request) => { asked.push(request); return { output }; } };
}

// Without a schema, genkit 1.45 lets Gemini answer with JSON of any shape.
test("every food call holds the model to a schema", async () => {
    const meals = fakeAi({ items: [crisps] });
    assert.deepEqual(await describeMeal(meals, "model", " Bowl of crisps "), [{ ...crisps, id: "1" }]);
    assert.deepEqual(await analyzePhoto(meals, "model", "AAAA"), [{ ...crisps, id: "1" }]);
    assert.ok(meals.asked.every((request) => request.output.schema === FOOD_ITEMS && request.model === "model"));
    assert.match(meals.asked[0].prompt, /"Bowl of crisps"/);
    assert.equal(meals.asked[1].prompt[0].media.url, "data:image/jpeg;base64,AAAA");

    const label = fakeAi({ name: "Oat Bar", measurementMethod: "weight", figuresFor: "serving", servingAmount: 30, calories: 129, fiber: null });
    assert.deepEqual(await readLabel(label, "model", "Energy 129 kcal"), { name: "Oat Bar", measurementMethod: "weight", calories: 430, fiber: null });
    assert.equal(label.asked[0].output.schema, FOOD_LABEL);
});

test("the schemas refuse what the model sent without them", () => {
    assert.ok(FOOD_ITEMS.safeParse({ items: [crisps] }).success);
    assert.ok(!FOOD_ITEMS.safeParse({ items: ["id", "name", "amountGrams"] }).success);
    assert.ok(!FOOD_LABEL.safeParse({ items: [] }).success);
});

test("a photo's note and the app's language reach the model, and neither is made up", async () => {
    const meals = fakeAi({ items: [crisps] });
    await analyzePhoto(meals, "model", "AAAA", { note: "200 g rice", language: "Spanish" });
    await analyzePhoto(meals, "model", "AAAA");
    await describeMeal(meals, "model", "crisps", { language: "Spanish" });
    const [noted, plain] = meals.asked.map((request) => request.prompt[1]?.text);
    assert.match(noted, /"200 g rice"/);
    assert.match(noted, /name in Spanish/);
    assert.doesNotMatch(plain, /The user says|Write each/);
    assert.match(meals.asked[2].prompt, /name in Spanish/);
});
