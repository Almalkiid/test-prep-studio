import { examScore } from "../src/core/score";
import { bankNote, readBankNote } from "../src/core/answer-log";
import { readCreated } from "../src/core/created";
import { logHeader, logLines, notIn, readLogs } from "../src/core/answer-log";
import { withFullNames } from "../src/core/hock";
import { expect, it } from "vitest";

import { emptyProgress, finishSet, newSet, readBackup, setAnswer, upgrade } from "../src/core/session";
import { makeBank, NOON } from "./sample";

const bank = makeBank({ A: 3 });
const set = setAnswer(setAnswer(newSet("new", ["A0", "A1"]), 0, { chosen: 0 }), 1, { chosen: 1, sure: false });

it("marks a set, and a second submit does not count twice", () => {
    const once = finishSet({ ...emptyProgress(), current: set }, set, bank, NOON);
    expect(once.attempts.map((a) => [a.id, a.right, a.sure])).toEqual([["A0", true, true], ["A1", false, false]]);
    expect(finishSet(once, set, bank, NOON)).toBe(once);
});
it("does not finish a set with blanks", () => {
    const open = { ...emptyProgress(), current: newSet("new", ["A0"]) };
    expect(finishSet(open, open.current, bank, NOON)).toBe(open);
});
it("restores its own backup and refuses anything else", () => {
    const backup = { app: "test-prep-studio", version: 1, bank, progress: emptyProgress() };
    expect(readBackup(JSON.stringify(backup))).toEqual(backup);
    for (const bad of ["", "{}", "[]", "null", JSON.stringify({ ...backup, bank: null }), JSON.stringify({ ...backup, progress: {} })]) {
        expect(readBackup(bad)).toBeNull();
    }
});
it("keeps progress saved before the set choices existed", () => {
    const old = { ...emptyProgress(), settings: { setSize: 20, dailyGoal: 30, target: 0.9 } } as ReturnType<typeof emptyProgress>;
    expect(upgrade(old).settings).toEqual({ setSize: 20, dailyGoal: 30, target: 0.9, mix: "exam", topics: [] });
});
it("gives a bank and choices saved with short section names their full names", () => {
    const q = { id: "1", section: "Supervision", topic: "T", unit: "", text: "", options: ["a", "b"], answer: 0, explanation: "" };
    const bank = withFullNames({ name: "CIA Part 2", sections: [{ name: "Supervision", weight: 10 }], questions: [q] });
    expect([bank.sections[0].name, bank.questions[0].section]).toEqual(Array(2).fill("Engagement Supervision and Communication"));
    const old = emptyProgress();
    old.settings.topics = ["Supervision\nT", "Engagement Planning\nU"];
    expect(upgrade(old).settings.topics).toEqual(["Engagement Supervision and Communication\nT", "Engagement Planning\nU"]);
    expect(upgrade(upgrade(old))).toEqual(upgrade(old));
});
it("reads the answers of two devices once each, oldest first, and skips half-synced lines", () => {
    const at = (id: string, when: number) => ({ id, at: when, chosen: 1, sure: true, right: false });
    const phone = logHeader("iphone-1") + logLines([at("a", 1), at("b", 3)]);
    const mac = logHeader("mac-1") + logLines([at("c", 2), at("a", 1)]) + '{"id":"d","at';
    const all = readLogs([phone, mac]);
    expect(all.map((a) => a.id)).toEqual(["a", "c", "b"]);
    expect(notIn(all, [at("a", 1), at("a", 9)])).toEqual([at("a", 9)]);
});
it("reads an AI reply with text around it, a bad question, a repeat and a cut-off end", () => {
    const q = (question: string, more = {}) => JSON.stringify({
        section: "Ch 1", topic: "T", question, options: ["A. one {1}", "B) two \"x\"", "three", "four"], answer: "b", explanation: "Why", ...more,
    });
    const reply = `Here you go:\n\`\`\`json\n[${q("First?")}, ${q("No answer?", { answer: "F" })}, ${q("First?")}, ${q("Second?")}, {"section": "Ch`;
    const { questions, skipped } = readCreated(reply);
    expect(questions.map((x) => [x.text, x.answer, x.options[0], x.section])).toEqual([["First?", 1, "one {1}", "Ch 1"], ["Second?", 1, "one {1}", "Ch 1"]]);
    expect(skipped).toBe(2);
    expect(readCreated("Sorry, I cannot read the book.")).toEqual({ questions: [], skipped: 0 });
    const bank = { name: "Book", sections: [{ name: "Ch 1", weight: 2 }], questions };
    expect(readBankNote(bankNote(bank))).toEqual(bank);
});
it("estimates the exam score with the exam's section weights", () => {
    const sections = [{ name: "A", weight: 50 }, { name: "B", weight: 40 }, { name: "C", weight: 10 }];
    const questions = sections.flatMap((s) => Array.from({ length: 20 }, (_, i) => (
        { id: s.name + i, section: s.name, topic: "T", unit: "U", text: "", options: [], answer: 0, explanation: "" })));
    const bank = { name: "CIA Part 2", sections, questions };
    const score = (a: number, b: number, c: number, answered = 20) => examScore(bank, questions.flatMap((q) => {
        const i = Number(q.id.slice(1));
        return i < answered ? [{ id: q.id, at: 0, chosen: 0, sure: true, right: i < { A: a, B: b, C: c }[q.section]! }] : [];
    }));
    expect([score(0, 0, 0), score(15, 15, 15), score(20, 20, 20)]).toEqual([250, 600, 750]);
    expect(score(20, 15, 0)).toBe(630); // 80% by weight, though 58% of the answers are right
    expect(score(9, 9, 9, 9)).toBe("more");
    expect(examScore({ ...bank, name: "CFA" }, [])).toBeNull();
});
