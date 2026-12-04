import { fileURLToPath } from "node:url";
import { defineConfig } from "vite";

/** Builds the Obsidian plugin into plugin/. */
export default defineConfig({
    publicDir: "src/plugin/public",
    resolve: { alias: { "idb-keyval": fileURLToPath(new URL("src/plugin/vault-store.ts", import.meta.url)) } },
    build: {
        outDir: "plugin",
        lib: { entry: "src/plugin/main.ts", formats: ["cjs"], fileName: () => "main.js" },
        rollupOptions: { external: ["obsidian"], output: { exports: "default" } },
    },
});
