// Genera dist/build-info.json: commits fijados, fecha y tamaño + sha256 de cada archivo pesado.
// Uso: node scripts/build-info.mjs dist
import { createHash } from "node:crypto";
import { readdir, readFile, stat, writeFile } from "node:fs/promises";
import { join, relative } from "node:path";

const dist = process.argv[2] || "dist";
const files = {};
async function walk(dir) {
  for (const e of await readdir(dir, { withFileTypes: true })) {
    const p = join(dir, e.name);
    if (e.isDirectory()) await walk(p);
    else {
      const buf = await readFile(p);
      files[relative(dist, p).split("\\").join("/")] = {
        size: (await stat(p)).size,
        sha256: createHash("sha256").update(buf).digest("hex"),
      };
    }
  }
}
for (const d of ["cores", "games"]) await walk(join(dist, d)).catch(() => {});

const env = process.env;
const info = {
  site_commit: env.GITHUB_SHA || "local",
  built_at: new Date().toISOString().replace(/\.\d+Z$/, "Z"),
  mkxpz_repo: env.MKXPZ_REPO,
  mkxpz_commit: env.MKXPZ_COMMIT,
  retroarch_commit: env.RETROARCH_COMMIT,
  emsdk_version: env.EMSDK_VERSION,
  wasi_sdk_version: env.WASI_SDK_VERSION,
  files,
};
await writeFile(join(dist, "build-info.json"), JSON.stringify(info, null, 2));
console.log(JSON.stringify(info, null, 2));
