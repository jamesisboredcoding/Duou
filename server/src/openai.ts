// GPT through the OpenAI Responses API, for people who pick it in Settings. Same tools and prompt as Claude.
import { OWN_TOOLS, SYSTEM_PROMPT, type Brain, type Call } from "./agent.ts";
import type { Attachment } from "./chat.ts";

export const OPENAI_MODEL = process.env.OPENAI_MODEL ?? "";
/** For the small background jobs; falls back to OPENAI_MODEL. */
export const OPENAI_SMALL_MODEL = process.env.OPENAI_SMALL_MODEL || OPENAI_MODEL;
// shortcut: flagship list prices in US cents per million tokens as of 2026-12, for the spending cap only; set OPENAI_PRICES ("in,out,cached") for another model.
const [IN, OUT, CACHED] = (process.env.OPENAI_PRICES ?? "800,4000,40").split(",").map(Number) as [number, number, number];
const IMAGES = new Set(["image/jpeg", "image/png", "image/gif", "image/webp"]);
type Item = Record<string, unknown>;

/** The user's message as a Responses API input item. Files were already checked by attachmentBlocks. */
export function openaiMessage(texts: string[], files: Attachment[] = []): Item {
  return {
    role: "user",
    content: [
      ...texts.map((text) => ({ type: "input_text", text })),
      ...files.map((f) =>
        IMAGES.has(f.media_type) ? { type: "input_image", image_url: `data:${f.media_type};base64,${f.data}` }
        : f.media_type === "application/pdf" ? { type: "input_file", filename: f.name, file_data: `data:application/pdf;base64,${f.data}` }
        : { type: "input_text", text: `${f.name}:\n${Buffer.from(f.data, "base64").toString("utf8")}` },
      ),
    ],
  };
}

/** Every function call gets an output, so a chat that broke mid-turn can carry on. */
export function closeOpenAI(items: Item[]): Item[] {
  const answered = new Set(items.flatMap((i) => (i.type === "function_call_output" ? [i.call_id] : [])));
  const out = [...items];
  for (const i of items) {
    if (i.type === "function_call" && !answered.has(i.call_id)) out.push({ type: "function_call_output", call_id: i.call_id, output: "Cancelled before it ran." });
  }
  return out;
}

type Response = {
  output?: Item[];
  error?: { message?: string };
  usage?: { input_tokens?: number; output_tokens?: number; input_tokens_details?: { cached_tokens?: number } };
};

async function responses(body: Record<string, unknown>): Promise<Response> {
  const key = process.env.OPENAI_API_KEY;
  if (!key || !body.model) throw new Error("OpenAI isn't set up on this server: set OPENAI_API_KEY and OPENAI_MODEL.");
  const res = await fetch("https://api.openai.com/v1/responses", {
    method: "POST",
    headers: { authorization: `Bearer ${key}`, "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  const out = (await res.json()) as Response;
  if (!res.ok) throw new Error(`OpenAI API error (${res.status}): ${out.error?.message ?? "unknown"}`);
  return out;
}

/** US cents for one response, at the prices above. */
export const openaiCents = (u: Response["usage"] = {}) => {
  const cached = u.input_tokens_details?.cached_tokens ?? 0;
  return (((u.input_tokens ?? 0) - cached) * IN + cached * CACHED + (u.output_tokens ?? 0) * OUT) / 1_000_000;
};

const outputText = (output: Item[]) =>
  output.flatMap((o) => (o.type === "message" ? ((o.content as Item[] | undefined) ?? []) : [])).flatMap((c) => (c.type === "output_text" ? [String(c.text)] : [])).join("");

/** One structured answer from the small model, as JSON text. */
export async function openaiJson(o: { system: string; input: string; schema: Record<string, unknown> }) {
  const r = await responses({
    model: OPENAI_SMALL_MODEL,
    instructions: o.system,
    input: o.input,
    store: false,
    text: { format: { type: "json_schema", name: "result", schema: o.schema, strict: true } },
  });
  // shortcut: priced like OPENAI_MODEL, which overstates a cheaper small model; add its own prices if that matters.
  return { text: outputText(r.output ?? []) || "{}", cents: openaiCents(r.usage) };
}

type Own = { name: string; description: string; schema: unknown };

export function openaiBrain(items: Item[], o: { system: string; tools: Own[]; web: boolean } = { system: SYSTEM_PROMPT, tools: OWN_TOOLS, web: true }): Brain {
  return {
    async next(step) {
      const body = await responses({
          model: OPENAI_MODEL,
          instructions: o.system,
          input: items,
          tools: [...o.tools.map((t) => ({ type: "function", name: t.name, description: t.description, parameters: t.schema, strict: false })), ...(o.web ? [{ type: "web_search" }] : [])],
          // We keep the conversation ourselves; reasoning comes back encrypted so it can be sent again.
          store: false,
          include: ["reasoning.encrypted_content"],
          reasoning: { effort: "medium" },
          max_output_tokens: 16000,
      });
      const output = body.output ?? [];
      items.push(...output);
      const calls: Call[] = [];
      const text = outputText(output);
      for (const o of output) {
        if (o.type === "function_call") calls.push({ id: String(o.call_id), name: String(o.name), input: parse(o.arguments) });
        if (o.type === "web_search_call") step(`Searching for ${String((o.action as { query?: string } | undefined)?.query ?? "the web").slice(0, 48)}`);
      }
      const cents = openaiCents(body.usage);
      return { calls, text, cents, refused: output.some((o) => o.type === "message" && (o.content as Item[] | undefined)?.some((c) => c.type === "refusal")) };
    },
    reply(results) {
      items.push(
        ...results.map((r) => ({
          type: "function_call_output",
          call_id: r.id,
          output: r.image ? [{ type: "input_image", image_url: `data:${r.image.media_type};base64,${r.image.data}` }, { type: "input_text", text: r.text }] : r.text,
        })),
      );
    },
    history: () => closeOpenAI(items),
  };
}

function parse(args: unknown) {
  try {
    return JSON.parse(String(args)) as unknown;
  } catch {
    return {};
  }
}
