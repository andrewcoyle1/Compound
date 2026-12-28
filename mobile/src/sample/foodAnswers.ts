/** What the server answers about food in the sample build. */
export const sampleSearch = [
  { code: '5000000000012', name: 'Rolled Oats', brandName: 'Millstone', servingSize: '1 bowl (40 g)', servingWeight: 40, calories: 372, protein: 12, carbs: 60, fatTotal: 7.5, fiber: 9 },
  { code: '5000000000029', name: 'Oat Milk', brandName: 'Millstone', servingSize: '1 glass (200 ml)', servingWeight: 200, calories: 46, protein: 1, carbs: 6.7, fatTotal: 1.5, sodiumMg: 40 },
  { code: '5000000000036', name: 'Oat and Raisin Cookies', brandName: 'Corner Bakery', servingSize: '2 cookies (37.5 g)', servingWeight: 37.5, calories: 455, protein: 6, carbs: 65, fatTotal: 18, sugar: 28 },
];

export const sampleProduct = {
  code: '5000000000036', product_name: 'Oat and Raisin Cookies', brands: 'Corner Bakery', serving_size: '2 cookies (37.5 g)', serving_quantity: 37.5,
  nutriments: { 'energy-kcal_100g': 455, proteins_100g: 6, carbohydrates_100g: 65, fat_100g: 18, sugars_100g: 28 },
};

export const sampleEstimates = {
  items: [
    { id: '1', name: 'Scrambled Eggs', amountGrams: 120, calories: 178, proteinGrams: 12, carbGrams: 2, fatGrams: 13 },
    { id: '2', name: 'Sourdough Toast', amountGrams: 50, calories: 130, proteinGrams: 4.5, carbGrams: 25, fatGrams: 1 },
    { id: '3', name: 'Butter', amountGrams: 10, calories: 72, proteinGrams: 0.1, carbGrams: 0, fatGrams: 8.1 },
  ],
};

export const sampleLabel = { name: 'Peanut Butter', measurementMethod: 'weight', calories: 610, protein: 25, carbs: 13, fatTotal: 50, fatSaturated: 8, fiber: 6, sugar: 6, sodiumMg: 350 };
