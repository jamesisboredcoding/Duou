// Runs on your PC: lets Duou's agent run bash and file tools here. Outbound only; nothing listens.
import Anthropic from "@anthropic-ai/sdk";
import { EnvironmentWorker } from "@anthropic-ai/sdk/helpers/beta/environments";
import { mkdirSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { loadConfig } from "./config.ts";

const environmentKey = process.env.ANTHROPIC_ENVIRONMENT_KEY;
const environmentId = process.env.DUOU_PC_ENV_ID ?? loadConfig().pcEnvId;
if (!environmentKey || !environmentId) {
  console.error("Set ANTHROPIC_ENVIRONMENT_KEY (and run `npm run setup` once so the PC environment exists).");
  process.exit(1);
}
// Tool calls inherit this process's environment: keep every credential out of the agent's reach.
for (const k of ["ANTHROPIC_ENVIRONMENT_KEY", "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN"]) delete process.env[k];

// File tools are confined here; bash is not, it runs as you.
const workdir = process.env.DUOU_PC_WORKDIR ?? join(homedir(), "Duou");
mkdirSync(workdir, { recursive: true });

const ctrl = new AbortController();
process.once("SIGINT", () => ctrl.abort());
process.once("SIGTERM", () => ctrl.abort());

console.log(`Duou can now work on this PC (files in ${workdir}). Ctrl+C to stop.`);
await new EnvironmentWorker({
  client: new Anthropic({ authToken: environmentKey }),
  environmentId,
  environmentKey,
  workdir,
  signal: ctrl.signal,
}).run();
