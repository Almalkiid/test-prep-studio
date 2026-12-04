import { get, keys, setMany, update } from "idb-keyval";

import { notIn } from "./core/answer-log";
import { addToBank, withFullNames } from "./core/hock";
import { emptyProgress, upgrade } from "./core/session";
import type { Backup, Bank, Progress, Question } from "./core/types";

export interface Subject {
    id: string;
    bank: Bank;
    progress: Progress;
}

/** The first subject was saved before there could be several, so it keeps its plain keys. */
const FIRST = "main";
const keyOf = (what: "bank" | "progress", id: string) => (id === FIRST ? what : `${what}:${id}`);

export async function load(): Promise<Subject[]> {
    const banks = (await keys<string>()).filter((key) => key === "bank" || key.startsWith("bank:"));
    const subjects = await Promise.all(banks.map(async (key) => {
        const id = key === "bank" ? FIRST : key.slice(5);
        const bank = await get<Bank>(key);
        const progress = upgrade((await get<Progress>(keyOf("progress", id))) ?? emptyProgress());
        return bank === undefined ? [] : [{ id, bank: withFullNames(bank), progress }];
    }));
    return subjects.flat().sort((a, b) => a.bank.name.localeCompare(b.bank.name, "en", { numeric: true }));
}

/** Changes the saved progress in one step, starting from what is stored, so two open tabs cannot undo each other. */
export async function changeProgress(id: string, change: (p: Progress) => Progress): Promise<Progress> {
    let next = emptyProgress();
    await update<Progress>(keyOf("progress", id), (saved) => (next = change(upgrade(saved ?? emptyProgress()))));
    return next;
}

export const restore = (id: string, backup: Backup) =>
    setMany([[keyOf("bank", id), backup.bank], [keyOf("progress", id), backup.progress]]);

/** Adds questions to the subject with this name, or starts it. Returns the subject's id. */
export async function addQuestions(name: string, questions: Question[]): Promise<string> {
    const subjects = await load();
    const id = subjects.find((s) => s.bank.name.toLowerCase() === name.toLowerCase())?.id ?? newId(name, subjects);
    await update<Bank>(keyOf("bank", id), (saved) =>
        addToBank(saved === undefined ? null : withFullNames(saved), [{ name, questions, skipped: [] }]));
    return id;
}

/** Opens a backup as a subject. One that is already here gains the backup's questions and answers, and loses none. */
export async function openBackup(backup: Backup): Promise<string> {
    const { name, questions } = withFullNames(backup.bank);
    const subjects = await load();
    if (!subjects.some((s) => s.bank.name.toLowerCase() === name.toLowerCase())) {
        const id = newId(name, subjects);
        await restore(id, backup);
        return id;
    }
    const id = await addQuestions(name, questions);
    await changeProgress(id, (p) => ({
        ...p, attempts: [...p.attempts, ...notIn(p.attempts, backup.progress.attempts)].sort((a, b) => a.at - b.at),
    }));
    return id;
}

/** Also a folder name in Obsidian, so two ids never differ only in capitals. */
function newId(name: string, subjects: Subject[]): string {
    const plain = name.replace(/[\\/:*?"<>|#^[\]]/g, " ").replace(/\s+/g, " ").replace(/^[. ]+|[. ]+$/g, "").slice(0, 80).trim() || "Subject";
    const taken = new Set([FIRST, ...subjects.map((s) => s.id.toLowerCase())]);
    let id = plain;
    for (let i = 2; taken.has(id.toLowerCase()); i++) id = `${plain} ${i}`;
    return id;
}
