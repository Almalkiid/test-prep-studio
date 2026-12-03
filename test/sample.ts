import type { Attempt, Bank, Question } from "../src/core/types";

/** Made-up text in the layout of a HOCK "Q & answer" PDF. */
export const SAMPLE = `7/14/25, 2:48 AM CIA Part 2 – Test Bank – HOCK International
1. Question ID: CIA25 1.1 (Topic: Counting
Things)
How many apples are in
the box?
A.
B.
1. Question ID: CIA25 1.1 (Topic: Counting Things)
How many apples are in
the box?
A. One
B. Two, which is
correctcorrect
Study Unit 9: Fruit covers the
information for this question.
This question is answered correctly on the first attempt by 90% of students.
Correct Answer Explanation for B:
There are
7/14/25, 2:48 AM CIA Part 2 – Test Bank – HOCK International
https://www.hockinternational.com/mystudies/cia-testbank/part-2/ 3/78
two apples.
Question 1 of 2
2. Question ID: CIA25 1.2 (Topic: Counting Things)
Which is red?
A. Sky
B. Rosecorrect
Study Unit 2: Colours covers the information for this question.
Correct Answer Explanation for A:
The two marks disagree.
Question 2 of 2
`;

export function makeBank(sizes: Record<string, number>, topics = 10): Bank {
    const questions: Question[] = Object.entries(sizes).flatMap(([section, n]) =>
        Array.from({ length: n }, (_, i) => ({
            id: `${section}${i}`, section, topic: `${section} topic ${i % topics}`, unit: "", text: "", options: ["a", "b"],
            answer: 0, explanation: "",
        })),
    );
    const weight: Record<string, number> = { A: 50, B: 40, C: 10 };
    return { name: "Test", sections: Object.keys(sizes).map((name) => ({ name, weight: weight[name] ?? 1 })), questions };
}

const DAY = 86_400_000;
export const NOON = new Date(2026, 11, 3, 12).getTime();
export const attempt = (id: string, right: boolean, sure = true, daysAgo = 0): Attempt => ({
    id, right, sure, chosen: right ? 0 : 1, at: NOON - daysAgo * DAY,
});
