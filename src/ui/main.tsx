import "./app.css";

import { mount } from "./app";

mount(document.getElementById("app")!, {
    route: () => location.hash.slice(1),
    go: (route, quiet) => (quiet ? history.replaceState(null, "", `#${route}`) : (location.hash = route)),
    listen: (changed) => {
        addEventListener("hashchange", changed);
        return () => removeEventListener("hashchange", changed);
    },
    toTop: () => scrollTo(0, 0),
    hasKeys: () => true,
    pdfReader: async () => {
        const pdfjs = await import("pdfjs-dist/legacy/build/pdf.mjs");
        const worker = await import("pdfjs-dist/legacy/build/pdf.worker.min.mjs?url");
        pdfjs.GlobalWorkerOptions.workerSrc = worker.default;
        return pdfjs;
    },
    savesInNotes: false,
});
