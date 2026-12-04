import { Platform, type Plugin } from "obsidian";

import { bankNote, logHeader, logLines, notIn, readBankNote, readLogs } from "../core/answer-log";
import { emptyProgress } from "../core/session";
import type { Attempt, Bank, Progress } from "../core/types";

/**
 * Stands in for idb-keyval in the plugin, so the app saves in Obsidian instead of the browser.
 * The first subject's questions are the plugin's data, and every other subject is a folder with a note of questions.
 * Answers are notes, one for each device, so two devices never write the same file.
 * The set in progress and the choices stay on the device.
 */
const FOLDER = "30 Resources/Test Prep Studio";
/** Where the first day's answers went */
const OLD_FOLDER = "Flashcards/Test Prep Studio";
const LOCAL = "test-prep-studio";
const folderOf = (id: string) => (id === "" ? FOLDER : `${FOLDER}/${id}`);
const questionsOf = (id: string) => `${folderOf(id)}/Questions.md`;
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

async function readAttempts(id: string): Promise<Attempt[]> {
    const { vault } = plugin.app;
    const folders = id === "" ? [FOLDER, OLD_FOLDER] : [folderOf(id)];
    const files = vault.getMarkdownFiles().filter((f) => f.name.startsWith("Answers ") && folders.includes(f.parent?.path ?? ""));
    return readLogs(await Promise.all(files.map((f) => vault.read(f))));
}

async function createNote(path: string, text: string): Promise<void> {
    const { vault } = plugin.app;
    let folder = "";
    for (const part of path.split("/").slice(0, -1)) {
        folder = folder === "" ? part : `${folder}/${part}`;
        if (vault.getFolderByPath(folder) === null) await vault.createFolder(folder);
    }
    await vault.create(path, text);
}

async function addAttempts(id: string, attempts: Attempt[]): Promise<void> {
    if (attempts.length === 0) return;
    const device = deviceId();
    const path = `${folderOf(id)}/Answers ${device}.md`;
    const file = plugin.app.vault.getFileByPath(path);
    if (file === null) await createNote(path, logHeader(device) + logLines(attempts));
    else await plugin.app.vault.append(file, logLines(attempts));
}

/** A key is "bank" or "progress", and then the subject when it is not the first one. */
const split = (key: string) => {
    const at = key.indexOf(":");
    return at === -1 ? { what: key, id: "" } : { what: key.slice(0, at), id: key.slice(at + 1) };
};
const localKey = (id: string) => (id === "" ? LOCAL : `${LOCAL}:${id}`);

async function read(key: string): Promise<unknown> {
    const { what, id } = split(key);
    if (what === "progress") {
        const local = plugin.app.loadLocalStorage(localKey(id)) as Partial<Progress> | null;
        return { ...emptyProgress(), ...local, attempts: await readAttempts(id) };
    }
    if (id === "") return (bank ??= plugin.loadData().then((data: { bank?: Bank } | null) => data?.bank));
    const file = plugin.app.vault.getFileByPath(questionsOf(id));
    return file === null ? undefined : readBankNote(await plugin.app.vault.read(file));
}

async function write(key: string, value: unknown): Promise<void> {
    const { what, id } = split(key);
    if (what === "progress") {
        const { attempts, ...local } = value as Progress;
        await addAttempts(id, notIn(await readAttempts(id), attempts));
        plugin.app.saveLocalStorage(localKey(id), local);
    } else if (id === "") {
        await plugin.saveData({ bank: value });
        bank = Promise.resolve(value as Bank);
    } else {
        const file = plugin.app.vault.getFileByPath(questionsOf(id));
        if (file === null) await createNote(questionsOf(id), bankNote(value as Bank));
        else await plugin.app.vault.modify(file, bankNote(value as Bank));
    }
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
export const keys = <T>() => inTurn(async () => {
    const notes = plugin.app.vault.getMarkdownFiles().filter((f) => f.name === "Questions.md" && f.parent?.parent?.path === FOLDER);
    const first = (await read("bank")) === undefined ? [] : ["bank"];
    return [...first, ...notes.map((f) => `bank:${f.parent!.name}`)] as T[];
});
