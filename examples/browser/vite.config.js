import { defineConfig } from "vite";
import { fileURLToPath } from "node:url";

const proxy = {
  "/api/native": {
    target: "http://127.0.0.1:4180",
    rewrite: (path) => path.replace("/api/native", "/api"),
  },
};

export default defineConfig({
  base: "./",
  server: {
    host: "127.0.0.1", port: 4178, strictPort: true, proxy,
    fs: { allow: [fileURLToPath(new URL("../../", import.meta.url))] },
  },
  preview: { host: "127.0.0.1", port: 4178, strictPort: true, proxy },
});
