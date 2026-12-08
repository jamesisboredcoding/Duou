import type Anthropic from "@anthropic-ai/sdk";
import { COMPLEX_MODEL } from "./agent.ts";
import type { DuouConfig } from "./config.ts";
import { memory, settings, sql, type Memory, type Settings, type User } from "./db.ts";
import { follow, unfollow } from "./news.ts";
import { notify } from "./push.ts";

export type Where = "pc" | "cloud";
export type Send = (event: Record<string, unknown>) => void;

/** What the phone knows that the server can't: its clock, place, and files picked for this message. */
export interface PhoneContext {
  now?: string;
  timezone?: string;
  location?: { lat?: number; lon?: number; accuracy_m?: number };
}
export interface Attachment {
  name: string;
  media_type: string;
  data: string; // base64
}
export interface TurnRequest {
  chat_id?: string | null;
  message: string;
  attachments?: Attachment[];
  context?: PhoneContext;
}

export class Forbidden extends Error {}

const pending = new Map<string, (allow: boolean) => void>();
const APPROVAL_TIMEOUT_MS = 5 * 60_000;
const SESSION_BUDGET_CENTS = process.env.DUOU_SESSION_BUDGET_CENTS ?? "200";
const IMAGE_TYPES = new Set(["image/jpeg", "image/png", "image/gif", "image/webp"]);

export async function pcOnline(client: Anthropic, cfg: DuouConfig) {
  if (!cfg.pcEnvId) return false;
  try {
    const stats = await client.beta.environments.work.stats(cfg.pcEnvId);
    return (stats.workers_polling ?? 0) > 0;
  } catch {
    return false;
  }
}

/** Resolves an approval the phone answered. Callers check the chat is theirs first. */
export function decide(chatId: string, id: string, allow: boolean) {
  const resolve = pending.get(`${chatId}:${id}`);
  resolve?.(allow);
  return resolve !== undefined;
}

async function openChat(client: Anthropic, cfg: DuouConfig, user: User, req: TurnRequest): Promise<[string, Where]> {
  if (req.chat_id) {
    const [row] = await sql()<{ where: Where }[]>`select "where" from chats where id = ${req.chat_id} and user_id = ${user.id}`;
    if (!row) throw new Forbidden("That chat isn't yours");
    return [req.chat_id, row.where];
  }
  // The PC is the owner's machine: nobody else's tasks ever run there.
  const [online, complex] = await Promise.all([user.owner ? pcOnline(client, cfg) : false, isComplex(client, req.message)]);
  const where: Where = online ? "pc" : "cloud";
  const session = await client.beta.sessions.create({
    agent: complex ? { type: "agent_with_overrides", id: cfg.agentId!, model: COMPLEX_MODEL } : cfg.agentId!,
    environment_id: where === "pc" ? cfg.pcEnvId! : cfg.cloudEnvId!,
    title: req.message.slice(0, 80),
    budget: { type: "limit", max_list_cost: { amount: SESSION_BUDGET_CENTS, currency: "USD" } },
  });
  await sql()`insert into chats (id, user_id, "where", model, title)
    values (${session.id}, ${user.id}, ${where}, ${complex ? COMPLEX_MODEL.id : "claude-sonnet-5-5"}, ${req.message.slice(0, 80)})`;
  console.log(`[${where}${complex ? ", opus" : ""}] https://platform.claude.com/workspaces/default/sessions/${session.id}`);
  return [session.id, where];
}

export function attachmentBlocks(files: Attachment[] = []) {
  return files.map((f) => {
    if (IMAGE_TYPES.has(f.media_type)) {
      return { type: "image" as const, source: { type: "base64" as const, media_type: f.media_type, data: f.data } };
    }
    if (f.media_type === "application/pdf") {
      return { type: "document" as const, title: f.name, source: { type: "base64" as const, media_type: f.media_type, data: f.data } };
    }
    if (f.media_type.startsWith("text/")) {
      return {
        type: "document" as const,
        title: f.name,
        source: { type: "text" as const, media_type: "text/plain" as const, data: Buffer.from(f.data, "base64").toString("utf8") },
      };
    }
    throw new Error(`I can read photos, PDFs and text files, not ${f.name}`);
  });
}

/** Runs one turn to the end, even if the phone drops off. Returns the answer's headline, if any. */
export async function runTurn(
  client: Anthropic,
  cfg: DuouConfig,
  user: User,
  req: TurnRequest,
  send: Send,
  signal: AbortSignal,
) {
  const files = attachmentBlocks(req.attachments); // reject unsupported files before anything is created
  const offset = req.context?.now?.match(/([+-])(\d{2}):(\d{2})$/);
  const [[chatId, where], mem, prefs] = await Promise.all([
    openChat(client, cfg, user, req),
    memory(user.id),
    settings(user.id),
    offset ? sql()`update users set tz_offset_min = ${(offset[1] === "-" ? -1 : 1) * (+offset[2]! * 60 + +offset[3]!)} where id = ${user.id}` : null,
  ]);
  send({ type: "chat", chat_id: chatId, where });

  // Stream first, then send, so no early event arrives late. Not tied to the phone's connection:
  // the turn drains to idle even if the phone drops, so the session never stalls in requires_action.
  const stream = await client.beta.sessions.events.stream(chatId);
  await client.beta.sessions.events.send(chatId, {
    events: [
      { type: "user.message", content: [{ type: "text", text: req.message }, ...files] },
      { type: "system.message", content: [{ type: "text", text: contextText(req.context, where, mem, prefs) }] },
    ],
  });

  const steps: string[] = [];
  let answer: Record<string, unknown> | null = null;
  let fallback = "";
  const finish = async (final: Record<string, unknown> | null) => {
    if (final) send({ type: "answer", ...final });
    send({ type: "done" });
    await saveTurn(user, chatId, req.message, final, steps, prefs).catch((e) => console.warn(`[${chatId}] save failed`, e));
    return typeof final?.headline === "string" ? final.headline : "";
  };

  for await (const ev of stream) {
    switch (ev.type) {
      case "agent.tool_use": {
        const input = ev.input as Record<string, unknown>;
        const label = stepLabel(ev.name, input);
        steps.push(label);
        send({ type: "step", label, code: ev.name === "bash" ? String(input.command ?? "") : undefined });
        if (ev.evaluated_permission === "ask") {
          const allow = await askPhone(user.id, chatId, ev.id, ev.name, input, send, signal);
          await client.beta.sessions.events.send(chatId, {
            events: [
              allow
                ? { type: "user.tool_confirmation", tool_use_id: ev.id, result: "allow" }
                : { type: "user.tool_confirmation", tool_use_id: ev.id, result: "deny", deny_message: "The user said no." },
            ],
          });
        }
        break;
      }
      case "agent.custom_tool_use": {
        const input = ev.input as Record<string, unknown>;
        let result = `There is no tool called ${ev.name}.`;
        let isError = false;
        try {
          if (ev.name === "show_answer") {
            answer = input;
            result = "Shown to the user.";
          } else if (ev.name === "follow_news" && typeof input.topic === "string" && input.topic.trim()) {
            send({ type: "step", label: `Following news about ${clip(input.topic, 40)}` });
            const feeds = Array.isArray(input.feeds) ? input.feeds.filter((f): f is string => typeof f === "string") : [];
            await follow(client, user.id, input.topic.trim(), feeds);
            result = "Following. Matching articles will show up on the user's home screen and as notifications.";
          } else if (ev.name === "unfollow_news" && typeof input.topic === "string") {
            await unfollow(user.id, input.topic);
            result = "Stopped following.";
          } else if (ev.name === "set_reminder") {
            const at = new Date(String(input.at));
            if (Number.isNaN(at.getTime()) || at.getTime() < Date.now() - 60_000) throw new Error("at must be a future ISO time with offset");
            await sql()`insert into reminders (user_id, chat_id, at, title) values (${user.id}, ${chatId}, ${at}, ${String(input.title ?? "Reminder")})`;
            send({ type: "step", label: `Reminder set for ${at.toISOString().slice(0, 16).replace("T", " ")} UTC` });
            result = "Reminder saved. The phone gets a notification at that time.";
          }
        } catch (e) {
          console.warn(`[${chatId}] ${ev.name} failed`, e);
          result = `${ev.name} failed: ${e instanceof Error ? e.message : "unknown error"}`;
          isError = true;
        }
        await client.beta.sessions.events.send(chatId, {
          events: [
            { type: "user.custom_tool_result", custom_tool_use_id: ev.id, content: [{ type: "text", text: result }], is_error: isError },
          ],
        });
        break;
      }
      case "agent.message":
        for (const b of ev.content) if (b.type === "text") fallback += b.text;
        break;
      case "session.error":
        console.warn(`[${chatId}] session error`, ev.error);
        break;
      case "session.status_idle": {
        const reason = ev.stop_reason.type;
        if (reason === "requires_action") break;
        if (reason === "budget_reached") send({ type: "error", message: "This chat hit its spending cap. Start a new one." });
        if (reason === "retries_exhausted") send({ type: "error", message: "Claude kept failing on this one. Try again in a bit." });
        return finish(answer ?? (fallback.trim() ? { headline: fallback.trim(), done: "Finished", blocks: [] } : null));
      }
      case "session.status_terminated":
        send({ type: "error", message: "This chat ended. Start a new one." });
        return finish(null);
    }
  }
  return "";
}

/** Keeps the turn for reopening the chat, updates its topic (mid-term memory), and saves learned facts. */
async function saveTurn(user: User, chatId: string, prompt: string, answer: Record<string, unknown> | null, steps: string[], prefs: Settings) {
  const thread = answer?.thread as { title?: string; summary?: string; loose_end?: string } | undefined;
  const learned = ((answer?.blocks as { type?: string; fact?: string }[] | undefined) ?? [])
    .filter((b) => b.type === "learned" && typeof b.fact === "string" && b.fact.trim())
    .map((b) => b.fact!.trim());
  await sql().begin(async (tx) => {
    await tx`insert into turns (chat_id, user_id, prompt, answer, steps)
      values (${chatId}, ${user.id}, ${prompt}, ${answer ? tx.json(answer as never) : null}, ${tx.json(steps)})`;
    await tx`update chats set updated_at = now() where id = ${chatId}`;
    if (thread?.title && thread.summary) {
      await tx`insert into threads (chat_id, user_id, title, summary, loose_end)
        values (${chatId}, ${user.id}, ${thread.title}, ${thread.summary}, ${thread.loose_end || null})
        on conflict (chat_id) do update set title = excluded.title, summary = excluded.summary,
          loose_end = excluded.loose_end, updated_at = now()`;
    }
    for (const fact of prefs.learn ? learned : []) {
      await tx`insert into facts (user_id, text) values (${user.id}, ${fact}) on conflict do nothing`;
    }
  });
}

/** Haiku decides whether a new chat needs Opus. Any failure means no: Sonnet handles it. */
export async function isComplex(client: Anthropic, message: string) {
  try {
    const res = await client.messages.create({
      model: "claude-haiku-5-5",
      max_tokens: 64,
      thinking: { type: "disabled" },
      output_config: {
        effort: "low",
        format: {
          type: "json_schema",
          schema: { type: "object", properties: { level: { type: "string", enum: ["simple", "complex"] } }, required: ["level"], additionalProperties: false },
        },
      },
      system:
        "Rate a request to a personal assistant. complex: long multi-step work like researching across many sources, building or debugging code, reverse-engineering a website, or planning with many constraints. simple: everything else, including lookups, reminders, drafts, questions and small tasks.",
      messages: [{ role: "user", content: message.slice(0, 4000) }],
    });
    const text = res.content.find((b) => b.type === "text")?.text ?? "";
    return (JSON.parse(text) as { level?: string }).level === "complex";
  } catch (e) {
    console.warn("[route] classifier failed, using Sonnet", e instanceof Error ? e.message : e);
    return false;
  }
}

function askPhone(userId: string, chatId: string, id: string, tool: string, input: Record<string, unknown>, send: Send, signal: AbortSignal) {
  return new Promise<boolean>((resolve) => {
    const key = `${chatId}:${id}`;
    const finish = (allow: boolean) => {
      clearTimeout(timer);
      pending.delete(key);
      resolve(allow);
    };
    // Nobody answering within the window means no.
    const timer = setTimeout(() => finish(false), APPROVAL_TIMEOUT_MS);
    pending.set(key, finish);
    const title = approvalTitle(tool, input), detail = approvalDetail(tool, input);
    send({ type: "approval", id, title, detail });
    // App closed or phone asleep: ask through a notification instead.
    const ping = () =>
      void notify(userId, title, detail, { kind: "approval", chat_id: chatId, id, title, detail: detail.slice(0, 800) }, { urgent: true });
    if (signal.aborted) ping();
    else signal.addEventListener("abort", () => pending.has(key) && ping(), { once: true });
  });
}

const str = (v: unknown) => (typeof v === "string" ? v : "");
const firstLine = (s: string) => s.trim().split("\n")[0] ?? "";
const fileName = (input: Record<string, unknown>) => str(input.file_path ?? input.path).split("/").pop() || "a file";
const host = (url: string) => {
  try {
    return new URL(url).hostname.replace(/^www\./, "");
  } catch {
    return "a page";
  }
};
const clip = (s: string, n: number) => (s.length > n ? `${s.slice(0, n - 1)}…` : s);

export function stepLabel(tool: string, input: Record<string, unknown>) {
  switch (tool) {
    case "bash":
      return `Running ${clip(firstLine(str(input.command)), 48)}`;
    case "web_search":
      return `Searching for ${clip(str(input.query), 48)}`;
    case "web_fetch":
      return `Reading ${host(str(input.url))}`;
    case "read":
      return `Reading ${fileName(input)}`;
    case "write":
    case "edit":
      return `Writing ${fileName(input)}`;
    case "glob":
    case "grep":
      return "Looking through files";
    default:
      return `Using ${tool}`;
  }
}

function approvalTitle(tool: string, input: Record<string, unknown>) {
  if (tool === "bash") return "Run this on your behalf?";
  if (tool === "write" || tool === "edit") return `Change ${fileName(input)}?`;
  return `Let me use ${tool}?`;
}

function approvalDetail(tool: string, input: Record<string, unknown>) {
  if (tool === "bash") return clip(str(input.command), 400);
  if (tool === "write" || tool === "edit") return str(input.file_path ?? input.path);
  return clip(JSON.stringify(input), 400);
}

function weekday(iso?: string) {
  const d = iso ? new Date(iso) : new Date();
  // The phone sends its local time with offset; read the weekday off the local date part.
  const local = iso?.match(/^(\d{4})-(\d{2})-(\d{2})/);
  const day = local ? new Date(Date.UTC(+local[1]!, +local[2]! - 1, +local[3]!)) : d;
  return day.toLocaleDateString("en-GB", { weekday: "long", timeZone: "UTC" });
}

const PERMISSION_TEXT = { just_do_it: "do it without asking", ask_first: "ask first, in your answer", never: "never do it" };

/** The per-turn system message: where we run, the time and place, the user's rules, and what Duou remembers. */
export function contextText(ctx: PhoneContext = {}, where: Where, mem: Memory = { facts: [], threads: [] }, prefs?: Settings) {
  const lines = [
    where === "pc"
      ? "Where you're running: the user's own PC. Their files, apps and browser sessions are available. Ask before changing or deleting anything of theirs."
      : "Where you're running: a clean cloud sandbox with no personal files or logins. The user's PC is offline or not theirs to use.",
    `Now on the user's phone: ${ctx.now ?? new Date().toISOString()}${ctx.timezone ? ` (${ctx.timezone})` : ""}, ${weekday(ctx.now)}.`,
  ];
  const loc = ctx.location;
  lines.push(
    typeof loc?.lat === "number" && typeof loc.lon === "number"
      ? `User's location: ${loc.lat.toFixed(5)}, ${loc.lon.toFixed(5)} (within about ${Math.round(loc.accuracy_m ?? 0)} m). Use it for anything nearby; reverse-geocode with nominatim.openstreetmap.org if you need the place name. Don't repeat the coordinates back.`
      : "User's location: unknown (location is off or not allowed). Ask if a task needs it.",
  );
  if (prefs) {
    lines.push(
      "",
      "The user's rules for acting on their behalf:",
      ...Object.entries(prefs.permissions).map(([what, p]) => `- ${what}: ${PERMISSION_TEXT[p] ?? p}`),
      `- Spending: never above €${prefs.spending_limit} without asking, even where allowed.`,
    );
  }
  if (mem.facts.length) lines.push("", "Things you remember for good:", ...mem.facts.map((f) => `- ${f}`));
  if (mem.threads.length) {
    lines.push(
      "",
      "Recent topics, newest first (mid-term memory):",
      ...mem.threads.map((t) => `- ${t.title} (${t.updated_at.slice(0, 10)}): ${t.summary}${t.loose_end ? ` Loose end: ${t.loose_end}` : ""}`),
    );
  }
  return lines.join("\n");
}
