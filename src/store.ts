import { get, setMany, update } from "idb-keyval";

import { emptyProgress, upgrade } from "./core/session";
import type { Backup, Bank, Progress } from "./core/types";

export async function load(): Promise<{ bank: Bank | null; progress: Progress }> {
    return { bank: (await get<Bank>("bank")) ?? null, progress: upgrade((await get<Progress>("progress")) ?? emptyProgress()) };
}

/** Changes the saved progress in one step, starting from what is stored, so two open tabs cannot undo each other. */
export async function changeProgress(change: (p: Progress) => Progress): Promise<Progress> {
    let next = emptyProgress();
    await update<Progress>("progress", (saved) => (next = change(upgrade(saved ?? emptyProgress()))));
    return next;
}

export async function changeBank(change: (b: Bank | null) => Bank): Promise<Bank> {
    let next!: Bank;
    await update<Bank>("bank", (saved) => (next = change(saved ?? null)));
    return next;
}

export const restore = (backup: Backup) => setMany([["bank", backup.bank], ["progress", backup.progress]]);
