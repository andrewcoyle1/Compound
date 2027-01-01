// What the food callables ask Gemini: a meal in words, a meal in a photo, and a nutrition label.
//
// Each call passes its answer's shape as an output schema, which Gemini is then held to. Asking for JSON
// with the shape only described in the prompt isn't enough: gemini-3.8-flash answered with empty lists and
// loose words (1 January 2027). Run scripts/food-ai-eval.js after changing a prompt, a schema, the model
// or genkit's version.

import { z } from "genkit";
import { foodItems, labelPer100 } from "./lib.js";

export const FOOD_ITEMS = z.object({
    items: z.array(z.object({
        name: z.string().describe("The food's name"),
        amountGrams: z.number().describe("The portion in grams"),
        calories: z.number().describe("Kilocalories in the portion"),
        proteinGrams: z.number(),
        carbGrams: z.number(),
        fatGrams: z.number(),
    })),
});

const printed = z.number().nullable();
export const FOOD_LABEL = z.object({
    name: z.string().nullable(),
    measurementMethod: z.enum(["weight", "volume"]),
    figuresFor: z.enum(["100", "serving"]),
    servingAmount: printed,
    calories: printed,
    protein: printed,
    carbs: printed,
    fatTotal: printed,
    fatSaturated: printed,
    fiber: printed,
    sugar: printed,
    sodiumMg: printed,
    potassiumMg: printed,
    calciumMg: printed,
    ironMg: printed,
});

// The foods in a meal the user described, or none when the words name no food.
export async function describeMeal(ai, model, description) {
    const { output } = await ai.generate({
        model,
        prompt: `You are a nutrition expert. The user described their meal as:
"${description.trim()}"

Break it down into individual food components. Estimate realistic portion sizes in grams and
calculate macronutrients per component. The description may be only a few words: when it gives no
amount, assume an ordinary portion. Return no items only when it names no food or drink.`,
        output: { schema: FOOD_ITEMS },
    });
    return foodItems(output);
}

// The foods in a photo, given as base64 JPEG.
export async function analyzePhoto(ai, model, imageBase64) {
    const { output } = await ai.generate({
        model,
        prompt: [
            { media: { url: `data:image/jpeg;base64,${imageBase64}`, contentType: "image/jpeg" } },
            { text: `You are a nutrition expert. Analyse the food in the image.
Include every distinct food item visible. Estimate realistic portion sizes in grams and
calculate macronutrients per portion.` },
        ],
        output: { schema: FOOD_ITEMS },
    });
    return foodItems(output);
}

// A label's figures per 100 g or 100 ml.
export async function readLabel(ai, model, labelText) {
    const { output } = await ai.generate({
        model,
        prompt: `You are a nutrition expert. Extract all nutrition information from the following label text.
Use null for any field that is not present in the label.
measurementMethod should be "weight" (per grams) or "volume" (per mL).
Copy the figures as printed. Never scale them to another amount. Convert units only: calories are
in kcal, not kJ, and a label that prints salt in grams has 400 mg of sodium for each gram of salt.
Take every figure from one column. If there is a column per 100 g or per 100 ml, use only that
one and set figuresFor to "100". Otherwise use the column for one serving or portion and set
figuresFor to "serving".
servingAmount is the size of one serving in grams, or in ml when measurementMethod is "volume",
as printed on the label (for example 30 for "3 biscuits (30 g)"). Use null if it is not printed.

Label text:
${labelText.trim()}`,
        output: { schema: FOOD_LABEL },
    });
    return labelPer100(output);
}
