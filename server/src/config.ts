import { readFileSync, writeFileSync } from "node:fs";

/** IDs created by `npm run setup`. Keep out of git. */
export interface DuouConfig {
  agentId?: string;
  cloudEnvId?: string;
  pcEnvId?: string;
}

const path = new URL("../.duou.json", import.meta.url);

export function loadConfig(): DuouConfig {
  try {
    return JSON.parse(readFileSync(path, "utf8")) as DuouConfig;
  } catch {
    return {};
  }
}

export function saveConfig(cfg: DuouConfig) {
  writeFileSync(path, JSON.stringify(cfg, null, 2) + "\n", { mode: 0o600 });
}
