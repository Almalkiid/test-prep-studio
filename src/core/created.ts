import type { Question } from "./types";

/** What to ask an AI chat that has the book attached. */
export const instructions = (name: string, count: number) => `Read the attached book and write ${count} multiple-choice practice questions from it for "${name}".

Rules:
- Use only what the book says.
- Give four options. Exactly one is correct, and the other three are believable.
- Spread the questions over the chapters, and the correct answers over A, B, C and D.
- Test understanding, not the wording of the book.
- Explain in one or two sentences why the answer is correct.

Reply with one JSON code block and nothing else, like this:
[{"section": "Chapter name", "topic": "Topic in the chapter", "question": "...", "options": ["...", "...", "...", "..."], "answer": "B", "explanation": "..."}]`;

/** Reads the AI's reply. Each question is read on its own, so a reply that was cut off still gives the rest. */
export function readCreated(reply: string): { questions: Question[]; skipped: number } {
    const questions = new Map<string, Question>();
    let skipped = 0;
    for (const part of objectsIn(reply)) {
        const q = toQuestion(part);
        if (q === null) skipped++;
        else questions.set(q.id, q);
    }
    return { questions: [...questions.values()], skipped };
}

function objectsIn(text: string): string[] {
    const out: string[] = [];
    let start = -1;
    let quoted = false;
    for (let i = 0; i < text.length; i++) {
        if (start === -1) {
            if (text[i] === "{") start = i;
        } else if (quoted && text[i] === "\\") i++;
        else if (text[i] === '"') quoted = !quoted;
        else if (text[i] === "}" && !quoted) {
            out.push(text.slice(start, i + 1));
            start = -1;
        }
    }
    return start === -1 ? out : [...out, text.slice(start)];
}

function toQuestion(json: string): Question | null {
    let raw: Record<string, unknown>;
    try {
        raw = JSON.parse(json) as Record<string, unknown>;
    } catch {
        return null;
    }
    const text = (key: string) => (typeof raw[key] === "string" ? raw[key].replace(/\s+/g, " ").trim() : "");
    const options = Array.isArray(raw.options) ? raw.options.map((o) => String(o).replace(/^[A-H][.)]\s+/, "").trim()) : [];
    const answer = /^[A-H]$/i.test(text("answer")) ? text("answer").toUpperCase().charCodeAt(0) - 65 : -1;
    const asked = text("question");
    if (asked === "" || options.length < 2 || new Set(options).size < options.length || options[answer] === undefined) return null;
    const section = text("section") || "All questions";
    return {
        id: `ai ${hash(asked.toLowerCase())}`, section, topic: text("topic") || section, unit: section,
        text: asked, options, answer, explanation: text("explanation"),
    };
}

/** The same question always gets the same id, so pasting a reply twice adds nothing. */
function hash(text: string): string {
    let a = 0xdeadbeef;
    let b = 0x41c6ce57;
    for (const char of text) {
        a = Math.imul(a ^ char.codePointAt(0)!, 2654435761);
        b = Math.imul(b ^ char.codePointAt(0)!, 1597334677);
    }
    return (a >>> 0).toString(36) + (b >>> 0).toString(36);
}
