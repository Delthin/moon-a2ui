import { defineConfig } from "vite";
import { fileURLToPath } from "node:url";
import { readFileSync } from "node:fs";

const proxy = {
  "/api/native": {
    target: "http://127.0.0.1:4180",
    rewrite: (path) => path.replace("/api/native", "/api"),
  },
};

export default defineConfig({
  base: "./",
  build: { license: { fileName: "NPM-LICENSES.json" } },
  plugins: [{
    name: "distribution-notices",
    apply: "build",
    generateBundle: {
      order: "post",
      handler(_, bundle) {
        const metadata = bundle["NPM-LICENSES.json"];
        if (!metadata || metadata.type !== "asset") this.error("Missing npm license metadata");
        const licenses = JSON.parse(String(metadata.source));
        if (!licenses.length || licenses.some((item) => !item.name || !item.version || !item.identifier || !item.text)) {
          this.error("A bundled npm dependency lacks a license identifier or full license text");
        }
        this.emitFile({
          type: "asset",
          fileName: "NPM-LICENSES.txt",
          source: licenses.map((item) => `${item.name} ${item.version} (${item.identifier})\n\n${item.text}`).join("\n\n----------------------------------------\n\n") + "\n",
        });
        for (const path of [
          "LICENSE", "NOTICE", "MOONBIT-CORE-NOTICE", "MOONBIT-REGEXP-NOTICE",
          "SIMDUTF-LICENSE", "UNICODE-DATA-LICENSE", "internal/jsonschema/LICENSE",
          "internal/jsonschema/JSON-SCHEMA-LICENSE", "internal/jsonschema/vendor.patch",
          "internal/formatting/UNICODE-LICENSE",
        ]) {
          this.emitFile({
            type: "asset",
            fileName: path,
            source: readFileSync(fileURLToPath(new URL(`../../${path}`, import.meta.url))),
          });
        }
      },
    },
  }],
  server: {
    host: "127.0.0.1", port: 4178, strictPort: true, proxy,
    fs: { allow: [fileURLToPath(new URL("../../", import.meta.url))] },
  },
  preview: { host: "127.0.0.1", port: 4178, strictPort: true, proxy },
});
