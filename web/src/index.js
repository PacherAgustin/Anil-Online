import "./common.css";
import { getBuildInfo, short } from "./build-info.js";

const info = await getBuildInfo();
document.getElementById("info").textContent = info
  ? [
      `Sitio:     ${short(info.site_commit)} (${info.built_at})`,
      `mkxp-z:    ${short(info.mkxpz_commit)} (${info.mkxpz_repo})`,
      `RetroArch: ${short(info.retroarch_commit)}`,
      `emsdk ${info.emsdk_version} · WASI SDK ${info.wasi_sdk_version}`,
    ].join("\n")
  : "build-info.json no disponible (¿modo desarrollo?)";
