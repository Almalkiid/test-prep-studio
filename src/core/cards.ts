/** A note of flashcards, as the vault describes it. */
export interface CardNote {
    path: string;
    headings: string[];
}

export interface CardPlace {
    path: string;
    /** null opens the note at the top */
    heading: string | null;
}

const SMALL = new Set(["and", "the", "for", "of", "to", "in", "on", "a", "an", "be", "or", "its", "with", "during", "by", "from"]);
/** Words cut to four letters, so "Testing" and "Test" are the same word. */
const words = (text: string) => text.toLowerCase().replace(/[^a-z0-9]+/g, " ").split(" ")
    .filter((w) => w.length > 1 && !SMALL.has(w)).map((w) => w.slice(0, 4));
const plain = (text: string) => words(text).join(" ");

/** "Study Unit 1: Engagement Objectives and Scope" gives "enga obje scop". */
const unitTitle = (unit: string) => plain(unit.replace(/^[^:]*:/, ""));

/** How alike a topic and a heading are, 0 to 1: shared words over all words. Its numbering, such as "1b.", is left out. */
function likeness(topic: string, heading: string): number {
    const a = new Set(words(topic));
    const b = new Set(words(heading.replace(/^\s*[\d.]+[a-z]?\.?\s+/i, "")));
    const shared = [...a].filter((w) => b.has(w)).length;
    return shared === 0 ? 0 : shared / new Set([...a, ...b]).size;
}

/**
 * Where the flashcards for a topic are: in a note whose path names the unit, under the heading closest to the topic.
 * A heading needs a fifth of their words in common, or the note opens at the top. A heading that only repeats the
 * name of its note or folder is left out. null when no note names the unit.
 */
export function cardsFor(unit: string, topic: string, notes: CardNote[]): CardPlace | null {
    const title = unitTitle(unit);
    if (title === "") return null;
    const inUnit = notes.filter((note) => ` ${plain(note.path)} `.includes(` ${title} `));
    let best: CardPlace | null = null;
    let bestScore = -1;
    for (const note of inUnit) {
        if (best === null) { best = { path: note.path, heading: null }; bestScore = 0; }
        const names = note.path.replace(/\.md$/, "").split("/").map(plain);
        for (const heading of note.headings) {
            if (names.includes(plain(heading))) continue;
            const score = likeness(topic, heading);
            if (score >= 0.2 && score > bestScore) { best = { path: note.path, heading }; bestScore = score; }
        }
    }
    return best;
}
