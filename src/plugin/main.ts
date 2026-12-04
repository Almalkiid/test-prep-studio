import { ItemView, loadPdfJs, Plugin, type WorkspaceLeaf } from "obsidian";

import { type Host, mount } from "../ui/app";
import css from "../ui/app.css?inline";
import { connect, forgetBank } from "./vault-store";

const VIEW = "test-prep-studio";

export default class TestPrepStudio extends Plugin {
    onload() {
        connect(this);
        this.registerView(VIEW, (leaf) => new StudioView(leaf));
        this.addRibbonIcon("list-checks", "Practice questions", () => void this.open());
        this.addCommand({ id: "open", name: "Practice questions", callback: () => void this.open() });
    }

    onExternalSettingsChange() {
        forgetBank();
        for (const leaf of this.app.workspace.getLeavesOfType(VIEW)) if (leaf.view instanceof StudioView) leaf.view.draw();
    }

    private async open() {
        const { workspace } = this.app;
        const leaf = workspace.getLeavesOfType(VIEW)[0] ?? workspace.getLeaf("tab");
        await leaf.setViewState({ type: VIEW, active: true });
        await workspace.revealLeaf(leaf);
    }
}

class StudioView extends ItemView {
    navigation = false;
    private route = "";
    private changed: (() => void) | null = null;
    private unmount: (() => void) | null = null;

    constructor(leaf: WorkspaceLeaf) { super(leaf); }
    getViewType() { return VIEW; }
    getDisplayText() { return "Test Prep Studio"; }
    getIcon() { return "list-checks"; }

    async onOpen() {
        this.contentEl.setCssStyles({ padding: "0 0 var(--view-bottom-spacing)", overflow: "hidden" });
        this.draw();
    }

    async onClose() { this.unmount?.(); }

    /** The app sits in a shadow root, so its styles and Obsidian's do not touch each other. */
    draw() {
        this.unmount?.();
        this.contentEl.empty();
        const frame = this.contentEl.createDiv();
        frame.setCssStyles({ height: "100%", overflowY: "auto" });
        const shadow = frame.attachShadow({ mode: "open" });
        const style = shadow.appendChild(createEl("style"));
        const paint = () => { style.textContent = styles(document.body.hasClass("theme-dark")); };
        paint();
        this.registerEvent(this.app.workspace.on("css-change", paint));
        const host: Host = {
            route: () => this.route,
            go: (route, quiet) => { this.route = route; if (!quiet) this.changed?.(); },
            listen: (changed) => { this.changed = changed; return () => { this.changed = null; }; },
            toTop: () => { frame.scrollTop = 0; },
            pdfReader: () => loadPdfJs(),
            savesInNotes: true,
            hasKeys: () => this.app.workspace.getActiveViewOfType(StudioView) === this,
        };
        const root = shadow.appendChild(createDiv());
        root.setCssStyles({ display: "contents" });
        this.unmount = mount(root, host);
    }
}

/** The web page's styles, made to fit a tab and to follow Obsidian's theme. */
const styles = (dark: boolean) => css
    .replace(/:root|\bbody\b/g, ":host")
    .replace(/\(prefers-color-scheme:\s*dark\)/g, dark ? "all" : "not all")
    .replace(/env\(safe-area-inset-\w+\)/g, "0px")
    .replace(/100dvh/g, "100%");
