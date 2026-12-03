import { execFileSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

import * as pdfjs from "pdfjs-dist/legacy/build/pdf.mjs";
import { expect, it } from "vitest";

import { addToBank, parseHock } from "../src/core/hock";
import { pdfText } from "../src/core/pdf";

// Question banks are never in the repository: set HOCK_DIR to a folder of "Q & answer" PDFs to run this
const dir = process.env.HOCK_DIR ?? "";

it.runIf(existsSync(dir))("reads a real bank word for word", async () => {
    const files = readdirSync(dir, { recursive: true, encoding: "utf8" })
        .filter((f) => /answer\.pdf$/i.test(f) && /hock/i.test(f)).map((f) => join(dir, f));
    const parsed = [];
    const other: string[] = [];
    for (const file of files) {
        parsed.push(parseHock(await pdfText(pdfjs, new Uint8Array(readFileSync(file)))));
        // A second, independent PDF reader
        other.push(execFileSync("pdftotext", ["-layout", file, "-"], { encoding: "utf8", maxBuffer: 1e8 })
            .replace(/\f/g, "\n").replace(/^\d+\/\d+\/\d+, .*HOCK International.*$/gm, "").replace(/^https?:.*$/gm, ""));
    }
    const squash = (s: string) => s.replace(/\s+/g, "");
    const all = squash(other.join("\n"));
    const bank = addToBank(null, parsed);
    const different = bank.questions.filter((q) => !all.includes(squash(
        q.text + q.options.map((o, i) => `${"ABCDEFGH"[i]}. ${o}${i === q.answer ? "correct" : ""}`).join(""),
    )) || !all.includes(squash(q.explanation)));
    expect(bank.questions.length).toBeGreaterThan(0);
    process.stdout.write(`${JSON.stringify({
        files: files.length, questions: bank.questions.length, topics: new Set(bank.questions.map((q) => q.topic)).size,
        sections: bank.sections.map((s) => [s.name, bank.questions.filter((q) => q.section === s.name).length]),
        notFourOptions: bank.questions.filter((q) => q.options.length !== 4).map((q) => q.id),
    })}\n`);
    expect(parsed.flatMap((p) => p.skipped)).toEqual([]);
    expect(different).toEqual([]);
}, 120_000);
