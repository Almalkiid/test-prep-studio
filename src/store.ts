import { get, setMany, update } from "idb-keyval";

import { withFullNames } from "./core/hock";
import { emptyProgress, upgrade } from "./core/session";
import type { Backup, Bank, Progress } from "./core/types";

export async function load(): Promise<{ bank: Bank | null; progress: Progress }> {
    const bank = await get<Bank>("bank");
    return { bank: bank === undefined ? null : withFullNames(bank), progress: upgrade((await get<Progress>("progress")) ?? emptyProgress()) };
}

/** Changes the saved progress in one step, starting from what is stored, so two open tabs cannot undo each other. */
export async function changeProgress(change: (p: Progress) => Progress): Promise<Progress> {
    let next = emptyProgress();
    await update<Progress>("progress", (saved) => (next = change(upgrade(saved ?? emptyProgress()))));
    return next;
}

export async function changeBank(change: (b: Bank | null) => Bank): Promise<Bank> {
    let next!: Bank;
    await update<Bank>("bank", (saved) => (next = change(saved === undefined ? null : withFullNames(saved))));
    return next;
}

export const restore = (backup: Backup) => setMany([["bank", backup.bank], ["progress", backup.progress]]);
