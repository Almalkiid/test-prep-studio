import type { Attempt } from "./types";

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
