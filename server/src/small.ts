import type Anthropic from "@anthropic-ai/sdk";
import { PRICES } from "./agent.ts";
import { cliJson } from "./cli.ts";
import { ownerJobs, recordSpend, type Settings } from "./db.ts";
import { OPENAI_SMALL_MODEL, openaiJson } from "./openai.ts";

/**
 * A small background job as JSON text, on Haiku or GPT as the owner picked in Settings → Advanced.
 * GPT picked but not set up on the server means Haiku. My Claude only ever runs the owner's own jobs (owner: true).
 */
export async function smallJson(
  client: Anthropic,
  job: keyof Settings["jobs"],
  o: { system: string; input: string; schema: Record<string, unknown>; maxTokens: number; owner?: boolean },
) {
  const who = (await ownerJobs())[job];
  if (who === "my_claude" && o.owner) {
    const r = await cliJson(o);
    recordSpend(null, "claude_subscription", job, r.cents);
    return r.text;
  }
  if (who === "openai" && OPENAI_SMALL_MODEL && process.env.OPENAI_API_KEY) {
    const r = await openaiJson(o);
    recordSpend(null, "openai", job, r.cents);
    return r.text;
  }
  const res = await client.messages.create({
    model: "claude-haiku-5-5",
    max_tokens: o.maxTokens,
    thinking: { type: "disabled" },
    output_config: { effort: "low", format: { type: "json_schema", schema: o.schema } },
    system: o.system,
    messages: [{ role: "user", content: o.input }],
  });
  const p = PRICES["claude-haiku-5-5"]!, u = res.usage;
  recordSpend(null, "claude_api", job, ((u.input_tokens ?? 0) * p.input + (u.cache_read_input_tokens ?? 0) * p.cacheRead + (u.output_tokens ?? 0) * p.output) / 1_000_000);
  return res.content.find((b) => b.type === "text")?.text ?? "{}";
}
