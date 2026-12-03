/** The parts of pdfjs-dist used here, so the app and the tests can each pass their own build of it. */
export interface PdfReader {
    getDocument(source: { data: Uint8Array; verbosity: number }): { promise: Promise<any> };
}

export async function pdfText(reader: PdfReader, data: Uint8Array): Promise<string> {
    const pdf = await reader.getDocument({ data, verbosity: 0 }).promise;
    let text = "";
    for (let page = 1; page <= pdf.numPages; page++) {
        const content = await (await pdf.getPage(page)).getTextContent();
        for (const item of content.items) text += item.str + (item.hasEOL ? "\n" : "");
        text += "\n";
    }
    return text;
}
