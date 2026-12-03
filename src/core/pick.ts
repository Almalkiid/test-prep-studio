import { firstAnswers, openMistakes } from "./score";
import type { Attempt, Bank, Question } from "./types";

type Random = () => number;
const PER_TOPIC = 2;

function shuffle<T>(items: T[], random: Random): T[] {
    const out = [...items];
    for (let i = out.length - 1; i > 0; i--) {
        const j = Math.floor(random() * (i + 1));
        [out[i], out[j]] = [out[j], out[i]];
    }
    return out;
}

/** How many questions each section gives: its exam share, and other sections fill in for one that has run out. */
export function quotas(weights: number[], available: number[], size: number): number[] {
    const out = weights.map(() => 0);
    let left = Math.min(size, available.reduce((a, b) => a + b, 0));
    while (left > 0) {
        const open = weights.map((w, i) => (available[i] > out[i] ? w : 0));
        const total = open.reduce((a, b) => a + b, 0);
        const share = open.map((w, i) => Math.min((w / total) * left, available[i] - out[i]));
        const whole = share.map(Math.floor);
        let given = whole.reduce((a, b) => a + b, 0);
        if (given === 0) {
            whole[share.indexOf(Math.max(...share))] = 1;
            given = 1;
        }
        whole.forEach((n, i) => (out[i] += n));
        left -= given;
    }
    return out;
}

/** The next set: only questions never answered, untried topics first, then the weakest. */
export function pickNext(bank: Bank, attempts: Attempt[], size: number, random: Random = Math.random): string[] {
    const first = firstAnswers(attempts);
    const unseen = bank.questions.filter((q) => !first.has(q.id));
    const pools = bank.sections.map((s) => unseen.filter((q) => q.section === s.name));
    const counts = quotas(bank.sections.map((s) => s.weight), pools.map((p) => p.length), size);

    const tally = new Map<string, { right: number; total: number }>();
    for (const q of bank.questions) {
        const answer = first.get(q.id);
        if (answer === undefined) continue;
        const key = topicKey(q);
        const row = tally.get(key) ?? { right: 0, total: 0 };
        row.total++;
        if (answer.right) row.right++;
        tally.set(key, row);
    }
    const strength = (key: string) => {
        const row = tally.get(key);
        // Untried topics come before every tried one; the +1/+2 keeps one lucky answer from looking like mastery
        return row === undefined ? -1 : (row.right + 1) / (row.total + 2);
    };
    return shuffle(pools.flatMap((pool, i) => fromTopics(pool, counts[i], strength, random)), random).map((q) => q.id);
}

const topicKey = (q: Question) => `${q.section}\n${q.topic}`;

function fromTopics(pool: Question[], count: number, strength: (key: string) => number, random: Random): Question[] {
    const topics = new Map<string, Question[]>();
    for (const q of shuffle(pool, random)) topics.set(topicKey(q), [...(topics.get(topicKey(q)) ?? []), q]);
    const order = [...topics.keys()].sort((a, b) => strength(a) - strength(b));
    const out: Question[] = [];
    // One from each topic in turn. Past two each, only when the section has too few topics left to fill the set
    for (let round = 0; out.length < count; round++) {
        for (const key of order) {
            const q = topics.get(key)![round];
            if (q !== undefined && out.length < count) out.push(q);
        }
        if (round >= PER_TOPIC - 1 && order.every((key) => topics.get(key)!.length <= round + 1)) break;
    }
    return out;
}

/** The mistakes waiting the longest. */
export function pickRetest(bank: Bank, attempts: Attempt[], size: number, now: number): string[] {
    const known = new Set(bank.questions.map((q) => q.id));
    return openMistakes(attempts, now).filter((id) => known.has(id)).slice(0, size);
}
