import type Anthropic from "@anthropic-ai/sdk";
import { ownerJobs, type Settings } from "./db.ts";
import { OPENAI_SMALL_MODEL, openaiJson } from "./openai.ts";

/**
 * A small background job as JSON text, on Haiku or GPT as the owner picked in Settings → Advanced.
 * GPT picked but not set up on the server means Haiku.
 */
export async function smallJson(
  client: Anthropic,
  job: keyof Settings["jobs"],
  o: { system: string; input: string; schema: Record<string, unknown>; maxTokens: number },
) {
  if ((await ownerJobs())[job] === "openai" && OPENAI_SMALL_MODEL && process.env.OPENAI_API_KEY) return openaiJson(o);
  const res = await client.messages.create({
    model: "claude-haiku-5-5",
    max_tokens: o.maxTokens,
    thinking: { type: "disabled" },
    output_config: { effort: "low", format: { type: "json_schema", schema: o.schema } },
    system: o.system,
    messages: [{ role: "user", content: o.input }],
  });
  return res.content.find((b) => b.type === "text")?.text ?? "{}";
}
