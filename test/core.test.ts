import { describe, expect, it } from "vitest";

import { addToBank, checkFile, parseHock } from "../src/core/hock";
import { pickNext, pickRetest, quotas, topicKey } from "../src/core/pick";
import { lowEnd, openMistakes, scoreOf, streak, topicRows, verdict } from "../src/core/score";
import type { Attempt, SetChoice } from "../src/core/types";
import { attempt, makeBank, NOON, SAMPLE } from "./sample";

const choice = (setSize: number, more: Partial<SetChoice> = {}): SetChoice => ({ setSize, mix: "exam", topics: [], ...more });

describe("reading a bank", () => {
    it("reads a question across line and page breaks", () => {
        const { name, questions } = parseHock(SAMPLE);
        expect(name).toBe("CIA Part 2");
        expect(questions).toEqual([{
            id: "CIA25 1.1", topic: "Counting Things", unit: "Study Unit 9: Fruit", section: "Information Gathering, Analysis, and Evaluation",
            text: "How many apples are in the box?", options: ["One", "Two, which is correct"], answer: 1,
            explanation: "There are two apples.",
        }]);
    });
    it("leaves out a question whose two answer marks disagree", () => {
        expect(parseHock(SAMPLE).skipped).toEqual(["CIA25 1.2"]);
    });
    it("finds nothing in another PDF", () => {
        expect(parseHock("An invoice\nTotal 5").questions).toEqual([]);
    });
    it("accepts a file with its answers, and says what is wrong with any other", () => {
        const file = (questions: number, skipped: number) => checkFile("a.pdf", {
            name: "", questions: makeBank({ A: questions }).questions, skipped: Array.from({ length: skipped }, String),
        });
        expect(file(81, 0)).toEqual({ ok: true, problem: null });
        expect(file(79, 2)).toEqual({ ok: true, problem: "a.pdf: 2 questions left out because their answer was unclear" });
        expect(file(2, 79)).toEqual({ ok: false, problem: "a.pdf: the answers are not in this file. Choose the version that shows them" });
        expect(file(0, 0)).toEqual({ ok: false, problem: "a.pdf: no questions found" });
    });
    it("does not duplicate a PDF loaded twice", () => {
        const parsed = parseHock(SAMPLE);
        expect(addToBank(addToBank(null, [parsed]), [parsed]).questions).toHaveLength(1);
    });
});

describe("choosing questions", () => {
    it("follows the exam shares, and fills in for a section that has run out", () => {
        expect(quotas([50, 40, 10], [99, 99, 99], 10)).toEqual([5, 4, 1]);
        expect(quotas([50, 40, 10], [2, 99, 0], 10)).toEqual([2, 8, 0]);
        expect(quotas([50, 40, 10], [1, 1, 1], 10)).toEqual([1, 1, 1]);
    });
    it("finishes the whole bank with no question repeated", () => {
        const bank = makeBank({ A: 700, B: 490, C: 180 }, 20);
        const attempts: Attempt[] = [];
        let sets = 0;
        for (;;) {
            const ids = pickNext(bank, attempts, choice(10));
            if (ids.length === 0) break;
            sets++;
            for (const id of ids) attempts.push(attempt(id, Math.random() < 0.7));
        }
        expect(sets).toBe(137);
        expect(new Set(attempts.map((a) => a.id)).size).toBe(1370);
        expect(attempts).toHaveLength(1370);
    });
    it("gives at most two questions from a topic", () => {
        const bank = makeBank({ A: 100 }, 5);
        const topics = pickNext(bank, [], choice(10)).map((id) => bank.questions.find((q) => q.id === id)!.topic);
        for (const t of new Set(topics)) expect(topics.filter((x) => x === t)).toHaveLength(2);
    });
    it("gives a small section its share over many small sets", () => {
        let small = 0;
        for (let i = 0; i < 2000; i++) small += quotas([50, 40, 10], [99, 99, 99], 5)[2];
        expect(small / 2000).toBeGreaterThan(0.4);
        expect(small / 2000).toBeLessThan(0.6);
    });
    it("asks only the chosen topics, the same number from each when equal", () => {
        const bank = makeBank({ A: 100, B: 100 }, 10);
        const topics = ["A\nA topic 1", "A\nA topic 2", "B\nB topic 3"];
        const count = (ids: string[]) => topics.map((t) => ids.filter((id) => `${id[0]}\n${id[0]} topic ${id.slice(-1)}` === t).length);
        expect(count(pickNext(bank, [], choice(9, { topics, mix: "equal" })))).toEqual([3, 3, 3]);
        for (const mix of ["exam", "equal", "random"] as const) {
            const ids = pickNext(bank, [], choice(50, { topics, mix }));
            expect(ids).toHaveLength(30);
            expect(count(ids)).toEqual([10, 10, 10]);
        }
    });
    it("counts a whole section once, next to a topic ticked on its own", () => {
        const bank = makeBank({ A: 100, B: 100 }, 10);
        const topics = [...new Set(bank.questions.filter((q) => q.section === "A").map(topicKey)), "B\nB topic 3"];
        const ids = pickNext(bank, [], choice(10, { topics, mix: "equal" }));
        expect(ids.filter((id) => id.startsWith("A"))).toHaveLength(5);
    });
    it("counts a whole unit once, next to a topic ticked on its own", () => {
        const bank = makeBank({ A: 100 }, 10);
        // Topics 0 to 3 are one unit, and the rest another
        for (const q of bank.questions) q.unit = Number(q.topic.slice(-1)) < 4 ? "Unit 1" : "Unit 2";
        const topics = [0, 1, 2, 3, 7].map((i) => `A\nA topic ${i}`);
        const ids = pickNext(bank, [], choice(10, { topics, mix: "equal" }));
        expect(bank.questions.filter((q) => ids.includes(q.id) && q.unit === "Unit 1")).toHaveLength(5);
    });
    it("splits equally between sections when every topic is chosen", () => {
        const ids = pickNext(makeBank({ A: 700, B: 490 }), [], choice(10, { mix: "equal" }));
        expect(ids.filter((id) => id.startsWith("A"))).toHaveLength(5);
    });
    it("takes untried topics first, then the weakest", () => {
        const bank = makeBank({ A: 40 }, 4);
        const tried = [attempt("A0", false), attempt("A1", true), attempt("A2", true)];
        const topic = (ids: string[]) => ids.map((id) => Number(id.slice(1)) % 4);
        expect(topic(pickNext(bank, tried, choice(1)))).toEqual([3]);
        expect(topic(pickNext(bank, [...tried, attempt("A3", true)], choice(1)))).toEqual([0]);
    });
});

describe("scoring", () => {
    const bank = makeBank({ A: 20 }, 1);
    it("counts only the first answer", () => {
        expect(scoreOf(bank.questions, [attempt("A0", false), attempt("A0", true), attempt("A1", true)]))
            .toEqual({ right: 1, total: 2 });
    });
    it("says Ready only when clearly above the target", () => {
        expect(lowEnd({ right: 108, total: 120 })).toBeCloseTo(0.846, 2);
        expect(verdict({ right: 108, total: 120 }, 0.8)).toBe("Ready");
        expect(verdict({ right: 77, total: 96 }, 0.8)).toBe("Almost");
        expect(verdict({ right: 18, total: 24 }, 0.8)).toBe("Not yet");
        expect(verdict({ right: 9, total: 9 }, 0.8)).toBe("Not enough yet");
    });
    it("lists the weakest topic first and unproven topics last", () => {
        const b = makeBank({ A: 30 }, 2);
        const answers = b.questions.flatMap((q, i) => (i % 2 === 0 ? [attempt(q.id, i > 10)] : i < 5 ? [attempt(q.id, false)] : []));
        expect(topicRows(b, "A", answers).map((r) => r.topic)).toEqual(["A topic 0", "A topic 1"]);
    });
    it("closes a mistake after right and sure on two days", () => {
        const wrong = attempt("x", false, true, 5);
        expect(openMistakes([wrong], NOON)).toEqual(["x"]);
        expect(openMistakes([wrong, attempt("x", true, true, 2)], NOON)).toEqual(["x"]);
        expect(openMistakes([wrong, attempt("x", true, true, 0)], NOON)).toEqual([]);
        expect(openMistakes([wrong, attempt("x", true, true, 2), attempt("x", true, true, 1)], NOON)).toEqual([]);
        expect(openMistakes([wrong, attempt("x", true, true, 2), attempt("x", true, false, 1)], NOON)).toEqual(["x"]);
        expect(openMistakes([attempt("y", true, false)], NOON)).toEqual(["y"]);
        expect(pickRetest(bank, [attempt("A1", false, true, 1), attempt("A0", false)], 1, NOON)).toEqual(["A1"]);
    });
    it("keeps the streak until today is over", () => {
        expect(streak([attempt("a", true, true, 1), attempt("b", true, true, 2)], NOON)).toBe(2);
        expect(streak([attempt("a", true, true, 0), attempt("b", true, true, 2)], NOON)).toBe(1);
        expect(streak([attempt("a", true, true, 2)], NOON)).toBe(0);
    });
});
