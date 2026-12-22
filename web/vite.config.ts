import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { defineConfig, type Plugin } from "vite";

// Emits dist/sw.js from the template with a cache version derived from the
// bundle file names, so every deploy ships a byte-different service worker
// and the browser's update check picks it up.
function serviceWorker(): Plugin {
  const template = readFileSync(new URL("./sw.js", import.meta.url), "utf8");
  return {
    name: "cifras-service-worker",
    generateBundle(_options, bundle) {
      const names = Object.keys(bundle).sort();
      const version = createHash("sha256").update(names.join("\n")).digest("hex").slice(0, 12);
      const precache = ["./", ...names.filter((name) => name.startsWith("assets/")).map((name) => `./${name}`)];
      const source = template
        .replace("__BUILD_VERSION__", version)
        .replace("__PRECACHE_URLS__", JSON.stringify(precache));
      this.emitFile({ type: "asset", fileName: "sw.js", source });
    },
  };
}

export default defineConfig({
  base: "./",
  plugins: [serviceWorker()],
});
