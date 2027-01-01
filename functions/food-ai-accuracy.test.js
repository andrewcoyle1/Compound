import { test } from "node:test";
import assert from "node:assert/strict";
import { score, total } from "./scripts/food-ai-accuracy.js";

test("an answer's foods are added up, and one without a figure counts as none", () => {
    assert.deepEqual(
        total([{ calories: 100, proteinGrams: 5, carbGrams: 10, fatGrams: 2 }, { calories: 50 }]),
        { kcal: 150, protein: 5, carbs: 10, fat: 2 },
    );
});

test("misses either way make the error, and only their sum the bias", () => {
    const pair = (weighed, guessed) => ({ weighed: { kcal: weighed }, guessed: { kcal: guessed } });
    assert.deepEqual(score([pair(500, 600), pair(500, 400)], "kcal"), { meals: 2, error: 0.2, bias: 0, within20: 1 });
    assert.deepEqual(score([pair(500, 250), pair(500, 500)], "kcal"), { meals: 2, error: 0.25, bias: -0.25, within20: 0.5 });
    assert.equal(score([pair(undefined, 400)], "kcal"), null);
});
