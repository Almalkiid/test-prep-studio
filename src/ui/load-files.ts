import { checkFile, parseHock, type Parsed } from "../core/hock";
import { pdfText, type PdfReader } from "../core/pdf";
import type { Question } from "../core/types";
import { addQuestions } from "../store";

/** Reads question PDFs into a subject, and returns its id and what to tell the user. `only` is the one subject allowed. */
export async function loadPdfs(
    reader: PdfReader, files: File[], report: (text: string) => void, only?: string,
): Promise<{ id: string | null; message: string }> {
    const parsed: Parsed[] = [];
    const problems: string[] = [];
    for (const [i, file] of files.entries()) {
        report(`Reading file ${i + 1} of ${files.length}`);
        try {
            const result = parseHock(await pdfText(reader, new Uint8Array(await file.arrayBuffer())));
            const { ok, problem } = checkFile(file.name, result);
            if (ok) parsed.push(result);
            if (problem !== null) problems.push(problem);
        } catch {
            problems.push(`${file.name}: could not be opened`);
        }
    }
    if (parsed.length === 0) return { id: null, message: ["Nothing was added.", ...problems].join("\n") };
    const { name } = parsed[0];
    if (parsed.some((p) => p.name !== name)) return { id: null, message: "These files are from different exams. Load one exam at a time." };
    if (only !== undefined && only !== name) {
        return { id: null, message: `This subject is ${only}, and these files are ${name}. Nothing was added.` };
    }
    const questions: Question[] = parsed.flatMap((p) => p.questions);
    const id = await addQuestions(name, questions);
    const count = new Set(questions.map((q) => q.id)).size;
    return { id, message: [`${count.toLocaleString("en")} questions loaded.`, ...problems].join("\n") };
}
