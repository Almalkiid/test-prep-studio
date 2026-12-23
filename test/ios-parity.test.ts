import { expect, it } from "vitest";

import { readCreated } from "../src/core/created";
import { addToBank, parseHock, withFullNames } from "../src/core/hock";
import { pickNext, pickRetest, quotas, topicKey } from "../src/core/pick";
import { answeredToday, examScore, lowEnd, openMistakes, percent, scoreOf, streak, topicRows, verdict } from "../src/core/score";
import { emptyProgress, finishSet, newSet, readBackup, setAnswer, upgrade } from "../src/core/session";
import type { Attempt, Bank, Mix } from "../src/core/types";
import { SAMPLE } from "./sample";

// The answers the iPhone app must give too. When a rule changes here, `npm test -- -u` writes them again, and the
// iPhone tests fail until the Swift rule changes with it. Every question is made up.
process.env.TZ = "UTC";

let seed = 20261223;
const next = () => {
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const int = (n: number) => Math.floor(next() * n);
/** Every number drawn is written down, so Swift replays the same draw. */
const tape = () => {
    const numbers: number[] = [];
    return { numbers, random: () => { const n = next(); numbers.push(n); return n; } };
};
const NOW = Date.UTC(2026, 11, 23, 9, 30);
const DAY = 86_400_000;
const EXAM = ["Engagement Planning", "Information Gathering, Analysis, and Evaluation", "Engagement Supervision and Communication"];

function makeBank(name: string, sections: string[]): Bank {
    const questions = sections.flatMap((section, s) => Array.from({ length: 15 + int(30) }, (_, i) => ({
        id: `${s}.${i}`, section, topic: `Topic ${i % 5}`, unit: `Study Unit ${s * 3 + (i % 5 < 2 ? 1 : 2)}: U`, text: `Question ${i}`,
        options: ["one", "two", "three", "four"], answer: int(4), explanation: "Because",
    })));
    return addToBank(null, [{ name, questions, skipped: [] }]);
}

function history(bank: Bank): Attempt[] {
    const share = next();
    const skill = next();
    const asked = bank.questions.filter(() => next() < share);
    const all = [...asked, ...asked.filter(() => next() < 0.4), ...asked.filter(() => next() < 0.3)];
    let at = NOW - 12 * DAY;
    return all.map((q) => {
        at = Math.min(NOW, at + int((24 * DAY) / all.length));
        const right = next() < skill;
        return { id: q.id, at, chosen: right ? q.answer : (q.answer + 1) % 4, sure: next() < 0.7, right };
    });
}

const HOCK = [
    SAMPLE,
    SAMPLE.replaceAll("Part 2", "Part 3"),
    SAMPLE.replace("Correct Answer Explanation for A:", "Correct Answer Explanation for B:"),
    SAMPLE.replace("Which is red?", "Which is red?\nA. first list\nB. in the question\nC. itself\nand more"),
    SAMPLE.replaceAll("\n", "\r\n"),
    "nothing here",
];
const ai = (question: string, more = {}) => JSON.stringify({
    section: "Ch 1", topic: "T", question, options: ["A. one {1}", "B) two \"x\"", "three", "four"], answer: "b", explanation: "Why", ...more,
});
const REPLIES = [
    `Here:\n[${ai("First?")}, ${ai("No answer?", { answer: "F" })}, ${ai("First?")}, ${ai("Café 😀  two\nlines?")}, {"section": "Ch`,
    `[${ai("Numbers?", { options: [1, 2.5, 3] })}, ${ai("Same?", { options: ["a", "a"] })}, ${ai("Bare?", { section: "", topic: 5 })}, ${ai("Long answer?", { answer: "B. two" })}]`,
    "Sorry, I cannot read the book.",
];

it("writes the answers for the iPhone app", async () => {
    const cases = Array.from({ length: 40 }, (_, n) => {
        const bank = n % 2 === 0 ? makeBank("CIA Part 2", EXAM) : makeBank("Book", ["Zoo", "alpha", "Beta"].slice(0, 1 + int(3)));
        const attempts = n < 2 ? [] : history(bank);
        const keys = [...new Set(bank.questions.map(topicKey))];
        const picks = (["exam", "equal", "random"] as Mix[]).flatMap((mix) => [[], keys.filter(() => next() < 0.5)].map((topics) => {
            const { numbers, random } = tape();
            const setSize = [5, 10, 20, 50][int(4)];
            return { mix, topics, setSize, ids: pickNext(bank, attempts, { setSize, mix, topics }, random), numbers };
        }));
        const open = pickNext(bank, attempts, emptyProgress().settings, tape().random);
        const current = open.reduce((set, id, i) => setAnswer(set, i, { chosen: int(4), sure: next() < 0.5 }), newSet("new", open));
        const target = [0.7, 0.8, 0.9][int(3)];
        return {
            bank, attempts, target, picks, current,
            finished: finishSet({ ...emptyProgress(), attempts, current }, current, bank, NOW).attempts,
            sections: bank.sections.map(({ name }) => {
                const score = scoreOf(bank.questions.filter((q) => q.section === name), attempts);
                return { ...score, percent: percent(score), low: lowEnd(score), verdict: verdict(score, target), rows: topicRows(bank, name, attempts) };
            }),
            exam: examScore(bank, attempts),
            mistakes: openMistakes(attempts, NOW), retest: pickRetest(bank, attempts, 10, NOW),
            today: answeredToday(attempts, NOW), streak: streak(attempts, NOW),
        };
    });
    const shares = Array.from({ length: 60 }, () => {
        const { numbers, random } = tape();
        const weights = Array.from({ length: 1 + int(5) }, () => 1 + int(50));
        const available = weights.map(() => int(30));
        const size = 1 + int(60);
        return { weights, available, size, out: quotas(weights, available, size, random), numbers };
    });
    const short = { name: "CIA Part 2", sections: [{ name: "Supervision", weight: 10 }], questions: [{ ...cases[0].bank.questions[0], section: "Supervision" }] };
    const old = { ...emptyProgress(), settings: { setSize: 20, dailyGoal: 30, target: 0.9, topics: ["Supervision\nT"] } } as never;
    const backup = { app: "test-prep-studio", version: 1, bank: cases[2].bank, progress: { ...emptyProgress(), attempts: cases[2].attempts } };
    const files = [
        backup, {}, [], null, { ...backup, bank: null }, { ...backup, progress: {} }, { ...backup, app: "other" }, { ...backup, version: 2 },
        { ...backup, bank: { ...backup.bank, questions: [] } }, { ...backup, bank: { ...backup.bank, questions: [{ ...backup.bank.questions[0], answer: 9 }] } },
    ].map((value) => ({ text: JSON.stringify(value), ok: readBackup(JSON.stringify(value)) !== null }));
    const fixture = {
        now: NOW, cases, shares, files,
        hock: HOCK.map((text) => { const parsed = parseHock(text); return { text, parsed, bank: addToBank(null, [parsed]) }; }),
        created: REPLIES.map((reply) => ({ reply, ...readCreated(reply) })),
        names: { bank: short, full: withFullNames(short), progress: old, settings: upgrade(old).settings },
    };
    expect(cases.some((c) => typeof c.exam === "number")).toBe(true);
    await expect(`${JSON.stringify(fixture)}\n`).toMatchFileSnapshot("../ios/TestPrepStudioTests/Fixtures/parity.json");
});
