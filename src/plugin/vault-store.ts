import { Platform, type Plugin } from "obsidian";

import { logHeader, logLines, notIn, readLogs } from "../core/answer-log";
import { emptyProgress } from "../core/session";
import type { Attempt, Bank, Progress } from "../core/types";

/**
 * Stands in for idb-keyval in the plugin, so the app saves in Obsidian instead of the browser.
 * The bank is the plugin's data. Answers are notes, one for each device, so two devices never write the same file.
 * The set in progress and the choices stay on the device.
 */
const FOLDER = "Flashcards/Test Prep Studio";
const LOCAL = "test-prep-studio";
let plugin: Plugin;
let bank: Promise<Bank | undefined> | null = null;
let queue: Promise<unknown> = Promise.resolve();

export const connect = (owner: Plugin) => { plugin = owner; bank = null; };
/** The bank arrived or changed through sync. */
export const forgetBank = () => { bank = null; };

function deviceId(): string {
    const saved: unknown = plugin.app.loadLocalStorage(`${LOCAL}-device`);
    if (typeof saved === "string") return saved;
    const id = `${Platform.isIosApp ? "iphone" : Platform.isMacOS ? "mac" : "device"}-${Math.random().toString(36).slice(2, 6)}`;
    plugin.app.saveLocalStorage(`${LOCAL}-device`, id);
    return id;
}

async function readAttempts(): Promise<Attempt[]> {
    const { vault } = plugin.app;
    const files = vault.getMarkdownFiles().filter((f) => f.parent?.path === FOLDER);
    return readLogs(await Promise.all(files.map((f) => vault.read(f))));
}

async function addAttempts(attempts: Attempt[]): Promise<void> {
    if (attempts.length === 0) return;
    const { vault } = plugin.app;
    const device = deviceId();
    const path = `${FOLDER}/Answers ${device}.md`;
    const file = vault.getFileByPath(path);
    if (file !== null) return vault.append(file, logLines(attempts));
    let folder = "";
    for (const part of FOLDER.split("/")) {
        folder = folder === "" ? part : `${folder}/${part}`;
        if (vault.getFolderByPath(folder) === null) await vault.createFolder(folder);
    }
    await vault.create(path, logHeader(device) + logLines(attempts));
}

async function read(key: string): Promise<unknown> {
    if (key === "bank") return (bank ??= plugin.loadData().then((data: { bank?: Bank } | null) => data?.bank));
    const local = plugin.app.loadLocalStorage(LOCAL) as Partial<Progress> | null;
    return { ...emptyProgress(), ...local, attempts: await readAttempts() };
}

async function write(key: string, value: unknown): Promise<void> {
    if (key === "bank") {
        await plugin.saveData({ bank: value });
        bank = Promise.resolve(value as Bank);
        return;
    }
    const { attempts, ...local } = value as Progress;
    await addAttempts(notIn(await readAttempts(), attempts));
    plugin.app.saveLocalStorage(LOCAL, local);
}

/** One at a time, so a quick second tap starts from what the first one saved. */
function inTurn<T>(work: () => Promise<T>): Promise<T> {
    const result = queue.then(work);
    queue = result.catch(() => undefined);
    return result;
}

export const get = <T>(key: string) => inTurn(() => read(key) as Promise<T | undefined>);
export const setMany = (entries: [string, unknown][]) => inTurn(async () => {
    for (const [key, value] of entries) await write(key, value);
});
export const update = <T>(key: string, change: (saved: T | undefined) => T) =>
    inTurn(async () => write(key, change((await read(key)) as T | undefined)));
