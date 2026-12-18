// Lee build-info.json (lo genera el workflow con commits, tamaños y hashes).
let cached;
export async function getBuildInfo() {
  if (!cached) {
    cached = fetch("build-info.json", { cache: "no-cache" })
      .then((r) => (r.ok ? r.json() : null))
      .catch(() => null);
  }
  return cached;
}

export function short(sha) {
  return sha ? String(sha).slice(0, 7) : "?";
}
