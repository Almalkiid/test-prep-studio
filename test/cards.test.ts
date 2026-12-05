import { describe, expect, it } from "vitest";

import { cardsFor } from "../src/core/cards";

const unit6 = {
    path: "Flashcards/CIA/Part2/Unit 06 - Engagement Procedures and the Work Program/Unit 06.md",
    headings: ["Unit 06 - Engagement Procedures and the Work Program", "6a. Procedures to Evaluate Control Design",
        "6b. Testing Effectiveness and Efficiency of Controls", "6c. Evaluating Adequacy of the Work Program"],
};
const workpapers = { path: "Flashcards/Unit 14 - Workpapers/Unit 14.md", headings: ["Unit 14 - Workpapers", "14a. Organizing Information in Workpapers"] };
const notes = [unit6, workpapers, { path: "Notes/Work laptop.md", headings: ["Organizing Information"] }];

describe("finding the flashcards for a topic", () => {
    it("opens the heading closest to the topic, not the first one that shares words", () => {
        expect(cardsFor("Study Unit 6: Engagement Procedures and the Work Program", "Procedures to Test the Effectiveness of Controls", notes))
            .toEqual({ path: unit6.path, heading: "6b. Testing Effectiveness and Efficiency of Controls" });
    });
    it("skips the heading that only repeats the note's name, even when every heading has the unit's word", () => {
        expect(cardsFor("Study Unit 14: Workpapers", "Organize Information in Workpapers", notes))
            .toEqual({ path: workpapers.path, heading: "14a. Organizing Information in Workpapers" });
    });
    it("opens the note at the top when no heading is close", () => {
        expect(cardsFor("Study Unit 6: Engagement Procedures and the Work Program", "Budgets", notes)).toEqual({ path: unit6.path, heading: null });
    });
    it("finds nothing when no note names the unit", () => {
        expect(cardsFor("Study Unit 99: Astronomy", "Stars", notes)).toBeNull();
    });
});
