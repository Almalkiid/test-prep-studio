import { addToBank, checkFile, parseHock, type Parsed } from "../core/hock";
import { pdfText } from "../core/pdf";
import { changeBank } from "../store";

/** Reads question PDFs into the bank and returns what to tell the user. */
export async function loadPdfs(files: File[], report: (text: string) => void): Promise<string> {
    const pdfjs = await import("pdfjs-dist/legacy/build/pdf.mjs");
    const worker = await import("pdfjs-dist/legacy/build/pdf.worker.min.mjs?url");
    pdfjs.GlobalWorkerOptions.workerSrc = worker.default;
    const parsed: Parsed[] = [];
    const problems: string[] = [];
    for (const [i, file] of files.entries()) {
        report(`Reading file ${i + 1} of ${files.length}`);
        try {
            const result = parseHock(await pdfText(pdfjs, new Uint8Array(await file.arrayBuffer())));
            const { ok, problem } = checkFile(file.name, result);
            if (ok) parsed.push(result);
            if (problem !== null) problems.push(problem);
        } catch {
            problems.push(`${file.name}: could not be opened`);
        }
    }
    const names = new Set(parsed.map((p) => p.name));
    if (names.size > 1) return "These files are from different exams. Load one exam at a time.";
    let mixed = "";
    let total = 0;
    if (parsed.length > 0) {
        await changeBank((bank) => {
            if (bank !== null && bank.name !== parsed[0].name) {
                mixed = `Your bank is ${bank.name}, and these files are ${parsed[0].name}. Nothing was added.`;
                return bank;
            }
            const next = addToBank(bank, parsed);
            total = next.questions.length;
            return next;
        });
    }
    if (mixed !== "") return mixed;
    return [total > 0 ? `${total.toLocaleString("en")} questions in your bank.` : "Nothing was added.", ...problems].join("\n");
}
