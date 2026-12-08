// One-time (and re-runnable) setup: creates or updates the agent and both environments.
import Anthropic from "@anthropic-ai/sdk";
import { agentConfig, CLOUD_ALLOWED_HOSTS } from "./agent.ts";
import { loadConfig, saveConfig } from "./config.ts";

const client = new Anthropic();
const cfg = loadConfig();

if (cfg.agentId) {
  const a = await client.beta.agents.update(cfg.agentId, agentConfig);
  console.log(`Updated agent ${a.id} (version ${a.version})`);
} else {
  const a = await client.beta.agents.create(agentConfig);
  cfg.agentId = a.id;
  console.log(`Created agent ${a.id}`);
}

const cloud: Anthropic.Beta.Environments.EnvironmentCreateParams["config"] = {
  type: "cloud",
  networking:
    process.env.DUOU_CLOUD_NETWORK === "unrestricted"
      ? { type: "unrestricted" }
      : { type: "limited", allow_package_managers: true, allowed_hosts: CLOUD_ALLOWED_HOSTS },
};
if (cfg.cloudEnvId) {
  await client.beta.environments.update(cfg.cloudEnvId, { config: cloud });
} else {
  cfg.cloudEnvId = (await client.beta.environments.create({ name: "duou-cloud", config: cloud })).id;
}
cfg.pcEnvId ??= (await client.beta.environments.create({ name: "duou-pc", config: { type: "self_hosted" } })).id;
saveConfig(cfg);

console.log(`
Saved to server/.duou.json
  cloud environment: ${cfg.cloudEnvId} (${cloud.networking?.type} networking)
  PC environment:    ${cfg.pcEnvId}

To let Duou use your PC: open the PC environment in the Console (Managed Agents > Environments),
click "Generate environment key", then on the PC run:
  ANTHROPIC_ENVIRONMENT_KEY=sk-ant-oat01-... npm run pc`);
