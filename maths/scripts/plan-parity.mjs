// Writes contracts/fixtures/plan-parity.json from the training plan in src/: `npm run plan-parity`. The Swift copy is
// held to it. Write it again only after a deliberate change to the plan's rules, read the diff, and raise
// PLAN_GENERATOR when an existing plan's weeks change. Everyone in it is made up.
import { writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import {
    PLAN_GENERATOR, PLAN_HEALTH, PLAN_LIMITS, PLAN_PROFILES, PLAN_PROGRESS, PLAN_WORKOUTS, PLAN_ZONES, TRAINING_PLAN,
    addDays, adjustWeek, daysBetween, ftpFromTwentyMinutes, planCheck, planSettingsAt, testWeeks, thresholdPace,
    trainingSeason, weekWorkouts, zoneTarget,
} from "../src/index.ts";

export const target = fileURLToPath(new URL("../../contracts/fixtures/plan-parity.json", import.meta.url));

const DISTANCES = Object.keys(TRAINING_PLAN.distances);
const PROFILES = Object.keys(PLAN_PROFILES);
const AREAS = Object.keys(PLAN_HEALTH.loads);
const START = "2027-01-01";

/** The same numbers every time. */
function numbers(seed) {
    let state = seed;
    const random = () => ((state = (state * 48271) % 2147483647) - 1) / 2147483646;
    const int = (a, b) => a + Math.floor(random() * (b - a + 1));
    return { random, int, pick: (from) => from[int(0, from.length - 1)], some: (from, share) => from.filter(() => random() < share) };
}

/** Made-up answers. Minutes are not all in fives, so that the rounding is tried. */
function answersFor(distance, n, r) {
    const weeks = TRAINING_PLAN.distances[distance].leastWeeks + r.int(0, 9);
    const day = addDays(START, 7 * weeks + r.int(0, 6));
    const isSparse = n % 7 === 6;
    const usual = isSparse ? r.int(0, 90) : r.int(150, 520);
    const answers = {
        from: addDays(START, r.int(0, 6)),
        races: [{ day, distance, priority: n % 9 === 8 ? "B" : "A" }],
        usualMinutes: usual,
        mostMinutes: usual + r.int(0, 320),
        longest: { swim: r.int(0, 60), ride: r.int(20, 170), run: r.int(0, 95) },
        longRideDay: r.int(5, 7),
        longRunDay: r.int(5, 7),
        poolDays: r.some([1, 2, 3, 4, 5, 6, 7], 0.4),
        liftDays: r.some([1, 2, 3, 4, 5], 0.45),
        restDays: r.some([1, 3, 5], 0.3),
        goal: r.pick(["finish", "time"]),
        racedBefore: r.random() < 0.4,
        careful: r.some(["swim", "ride", "run"], 0.12),
        afterBreak: r.random() < 0.25,
    };
    if (n % 3 === 1) answers.usualBySport = { swim: r.int(0, 110), ride: r.int(0, 260), run: r.int(15, 200) };
    if (n % 4 === 2) answers.weakSport = r.pick(["swim", "ride", "run"]);
    if (n % 4 === 3) answers.fixed = [
        { day: r.int(1, 7), kind: r.pick(["swim", "ride", "run"]), minutes: r.int(25, 95), effort: r.pick(["easy", "hard"]) },
        { day: r.int(1, 7), kind: "run", minutes: r.int(20, 60), effort: "easy" },
    ];
    if (n % 5 === 4) answers.crossTrain = r.random() < 0.7;
    if (n % 6 === 2) answers.races.push({ day: addDays(day, -7 * r.int(3, 5)), distance: r.pick(DISTANCES), priority: "B" });
    if (n % 6 === 4) answers.races.push({ day: addDays(day, -7 * r.int(2, 5) - 1), distance: "tenK", priority: "C" });
    return answers;
}

const SETTINGS = [
    {},
    { "hardShare.base": 0.9, longRunStep: 1.05, easierEvery: 3.4 },
    { "distance.longest.ride": 143, "distances.half.longest.ride": 177, "distance.sessions.run": 2 },
    { brick: 27, "most.ride": 300, "most.run": 52, runGrowth: 0.001, carry: 0.6, shortest: 5, "nothing.here": 3 },
];

/** Training that follows `weeks` at `share` of their minutes, up to the day before `until`. */
const doneFor = (weeks, share, until, r) => weeks.flatMap((week) => week.sessions
    .filter((s) => s.kind !== "lift" && s.day < until && share(week) > 0)
    .map((s) => ({ day: s.day, kind: s.kind, minutes: Math.max(1, Math.round(s.minutes * share(week) * (0.95 + r.random() * 0.1))) })));

/** One way for a plan to go, `today` being in week `at`. */
function going(kind, weeks, at, r) {
    const today = addDays(weeks[at].monday, r.int(0, 6));
    const lately = (week) => week.number > at - 2;
    const share = {
        asPlanned: () => 1,
        extra: () => 1.3,
        behind: (week) => (lately(week) ? 0.55 : 0.95),
        nothingLately: (week) => (lately(week) ? 0 : 0.95),
        declined: (week) => (lately(week) ? 0.4 : 0.95),
        ill: (week) => (lately(week) ? 0 : 1),
        sore: (week) => (lately(week) ? 0.5 : 1),
        idle: () => 0,
        longBreak: (week) => (daysBetween(week.monday, today) > 34 ? 0.9 : 0),
    }[kind];
    const before = weeks.slice(Math.max(0, at - 2), at);
    const states = {
        ill: before.map((w) => ({ monday: w.monday, illness: r.pick(["headCold", "feverOrChest"]) })),
        sore: before.map((w) => ({ monday: w.monday, sore: [{ area: r.pick(AREAS), pain: r.int(6, 9), isWorse: false }] })),
        declined: before.slice(-1).map((w) => ({ monday: w.monday, declinedOn: addDays(today, -r.pick([13, 14])) })),
    }[kind] ?? [];
    return { done: doneFor(weeks, share, today, r), states, today };
}
const GOING = ["asPlanned", "behind", "nothingLately", "ill", "sore", "idle", "longBreak", "declined", "extra"];

const clean = (value) => JSON.parse(JSON.stringify(value));

function healthFor(r) {
    const health = {};
    if (r.random() < 0.7) health.sore = Array.from({ length: r.int(1, 2) }, () => ({ area: r.pick(AREAS), pain: r.int(0, 9), isWorse: r.random() < 0.2 }));
    if (r.random() < 0.3) health.illness = r.pick(["headCold", "feverOrChest"]);
    if (r.random() < 0.5) health.daysOff = r.pick([0, 2, 3, 6, 7, 13, 14, 27, 28]);
    return health;
}

function seasonCase(name, answers, profile, changes, n, r) {
    const settings = planSettingsAt(changes, PLAN_PROFILES[profile]);
    const season = trainingSeason(answers, settings);
    const { weeks } = season;
    const at = (share) => Math.min(weeks.length - 1, Math.floor(weeks.length * share));
    const indexes = weeks.length === 0 ? [] : [...new Set([1, at(0.4 + (n % 4) * 0.08), at(0.4 + (n % 4) * 0.08) + 1, at(0.85)])].filter((i) => i < weeks.length);
    return {
        name, answers, profile, changes, expected: season,
        testWeeks: testWeeks(weeks),
        workouts: indexes.map((index) => ({ index, expected: weekWorkouts(weeks, index, settings) })),
        adjusted: weeks.length === 0 ? [] : [0.2, 0.5, 0.75, 1].map((share) => {
            const index = at(share);
            const health = healthFor(r);
            return { index, health, expected: adjustWeek(weeks[index], health) };
        }),
        checks: weeks.length < 6 ? [] : [0, 1].map((k) => {
            const kind = GOING[(2 * n + k) % GOING.length];
            const input = going(kind, weeks, Math.max(5, at(0.4 + k * 0.3)), r);
            return { kind, ...input, expected: planCheck(answers, weeks, input.done, input.states, input.today, settings) };
        }),
    };
}

export function planParity() {
    const seasons = [];
    PROFILES.forEach((profile, p) => DISTANCES.forEach((distance, d) => {
        for (const half of [0, 1]) {
            const n = seasons.length;
            const r = numbers(1000 + 7919 * n);
            const changes = half === 0 ? {} : SETTINGS[(p + d) % SETTINGS.length];
            seasons.push(seasonCase(`${distance}, ${profile}, ${half + 1}`, answersFor(distance, n, r), profile, changes, n, r));
        }
    }));
    const r = numbers(5);
    const plain = { ...answersFor("half", 0, r), from: "2027-01-04", poolDays: [2, 4], liftDays: [1, 4], restDays: [5], careful: [], usualMinutes: 300, mostMinutes: 540 };
    const extra = (name, change, n) => seasons.push(seasonCase(name, { ...plain, ...change }, "standard", {}, n, r));
    extra("a half, then a marathon", { races: [{ day: "2027-04-11", distance: "half", priority: "A" }, { day: "2027-07-25", distance: "marathon", priority: "A" }] }, 1);
    extra("two races too close together, and one outside", { races: [{ day: "2027-04-07", distance: "olympic", priority: "A" }, { day: "2027-05-09", distance: "half", priority: "A" }, { day: "2027-08-01", distance: "tenK", priority: "C" }] }, 2);
    extra("a race too soon", { races: [{ day: "2027-02-07", distance: "half", priority: "A" }] }, 3);
    extra("no race", { races: [] }, 4);
    const some = (sports, change, n) => {
        const own = numbers(9000 + n);
        seasons.push(seasonCase(`no race, ${sports.join(" and ")}`, { ...plain, races: [], sports, ...change }, PROFILES[n % 3], n % 2 ? SETTINGS[n % 4] : {}, n, own));
    };
    some(["swim", "ride", "run"], { mostMinutes: 480 }, 0);
    some(["swim", "ride", "run"], { mostMinutes: 300 }, 3);
    some(["run"], { usualMinutes: 130, mostMinutes: 300, goal: "time" }, 4);
    some(["ride"], { usualMinutes: 200, mostMinutes: 615, longRideDay: 7 }, 5);
    some(["swim"], { usualMinutes: 90, mostMinutes: 180, poolDays: [1, 3, 5], restDays: [] }, 6);
    some(["ride", "run"], { afterBreak: true, careful: ["run"], usualBySport: { swim: 0, ride: 175, run: 92 }, liftDays: [6] }, 7);
    some(["swim", "run"], { usualMinutes: 100, mostMinutes: 900, weakSport: "swim", fixed: [{ day: 3, kind: "run", minutes: 40, effort: "hard" }] }, 8);
    some([], {}, 9);

    const thresholds = [
        {}, { runPace: 300, ftp: 210, swimPace: 110, heartRate: { rest: 52, max: 186 } },
        { runPace: 333, ftp: 187, swimPace: 97 }, { heartRate: { rest: 60, max: 60 } }, { ftp: 0, runPace: 0 },
    ];
    const efforts = [
        [[3000, 720], [850, 180], 1000], [[2710, 720], [790, 180], 1000], [[500, 480], [275, 240], 100],
        [[400, 480], [400, 240], 100], [[400, 300], [200, 300], 100], [[400, 300], [0, 100], 100], [[200, 300], [300, 100], 100],
    ];
    return clean({
        generator: PLAN_GENERATOR,
        constants: { limits: PLAN_LIMITS, profiles: PLAN_PROFILES, zones: PLAN_ZONES, workouts: PLAN_WORKOUTS, health: PLAN_HEALTH, progress: PLAN_PROGRESS },
        settings: SETTINGS.flatMap((changes) => PROFILES.map((profile) => ({ profile, changes, expected: planSettingsAt(changes, PLAN_PROFILES[profile]) }))),
        zoneTargets: thresholds.flatMap((t) => ["swim", "ride", "run"].flatMap((kind) => [1, 2, 3, 4, 5].map((zone) => ({ kind, zone, thresholds: t, expected: zoneTarget(kind, zone, t) })))),
        ftp: [0, 199, 210, 250, 263].map((watts) => ({ watts, expected: ftpFromTwentyMinutes(watts) })),
        thresholdPaces: efforts.map(([a, b, per]) => {
            const [longer, shorter] = [a, b].map(([meters, seconds]) => ({ meters, seconds }));
            return { longer, shorter, per, expected: thresholdPace(longer, shorter, per) };
        }),
        seasons,
    });
}

/** JSON with a line for each small value, so that a diff shows which week changed. */
export function lines(value, indent = "") {
    const short = JSON.stringify(value);
    if (value === null || typeof value !== "object" || short.length <= 220) return short;
    const inner = `${indent} `;
    const parts = Array.isArray(value)
        ? value.map((v) => inner + lines(v, inner))
        : Object.entries(value).map(([key, v]) => `${inner}${JSON.stringify(key)}:${lines(v, inner)}`);
    const [open, close] = Array.isArray(value) ? "[]" : "{}";
    return `${open}\n${parts.join(",\n")}\n${indent}${close}`;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) writeFileSync(target, `${lines(planParity())}\n`);
