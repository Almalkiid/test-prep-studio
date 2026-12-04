import type { Attempt, Bank, Question } from "./types";

export const logHeader = (device: string) =>
    `---\ntest-prep-studio: answers\ndevice: ${device}\n---\nYour answers, saved by Test Prep Studio. Please do not edit.\n\n\`\`\`json\n`;

export const logLines = (attempts: Attempt[]) => attempts.map((a) => `${JSON.stringify(a)}\n`).join("");

const key = (a: Attempt) => `${a.id} ${a.at}`;

/** The answers from every device's file, oldest first, each one once. Lines that are not answers are skipped. */
export function readLogs(texts: string[]): Attempt[] {
    const found = new Map<string, Attempt>();
    for (const line of texts.join("\n").split("\n")) {
        if (!line.startsWith("{")) continue;
        try {
            const a = JSON.parse(line) as Attempt;
            if (typeof a.id === "string" && typeof a.at === "number" && typeof a.right === "boolean") found.set(key(a), a);
        } catch {
            // Half a line, for example while the file is still syncing
        }
    }
    return [...found.values()].sort((a, b) => a.at - b.at);
}

export function notIn(saved: Attempt[], attempts: Attempt[]): Attempt[] {
    const known = new Set(saved.map(key));
    return attempts.filter((a) => !known.has(key(a)));
}

/** A subject's questions as a note: the bank on the first line, then one question on each. */
export const bankNote = ({ questions, ...bank }: Bank) =>
    `---\ntest-prep-studio: questions\n---\nThe questions of ${bank.name}, saved by Test Prep Studio. Please do not edit.\n\n\`\`\`json\n` +
    [bank, ...questions].map((line) => `${JSON.stringify(line)}\n`).join("");

export function readBankNote(text: string): Bank | undefined {
    const lines = text.split("\n").filter((line) => line.startsWith("{")).flatMap((line) => {
        try {
            return [JSON.parse(line) as unknown];
        } catch {
            return []; // Half a line, for example while the note is still syncing
        }
    });
    const [bank, ...questions] = lines as [Omit<Bank, "questions"> | undefined, ...Question[]];
    return bank?.sections === undefined || questions.length === 0 ? undefined : { ...bank, questions };
}
