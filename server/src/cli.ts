// The owner's own Claude subscription: each turn runs the real Claude Code CLI (`claude -p`, through
// claude-headless) logged in on this machine. Duou's tools reach it as an MCP server on this same port.
// Owner only: a personal subscription is for its owner, never for other accounts on this server.
import { Claude } from "claude-headless";
import { randomBytes, randomUUID } from "node:crypto";
import { mkdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { OWN_TOOLS, SYSTEM_PROMPT, type Call, type ToolResult } from "./agent.ts";

type Exec = (call: Call) => Promise<ToolResult>;
const turns = new Map<string, Exec>();
// An empty folder: no CLAUDE.md or project files for the CLI to pick up.
const CWD = join(tmpdir(), "duou-claude-code");
mkdirSync(CWD, { recursive: true });
// restricted: no Bash or file-changing tools on this machine; commands go to the sandbox through Duou's bash tool.
const claude = new Claude({ cwd: CWD, restricted: true, minimal: true, claudePath: new URL("../bin/claude-login", import.meta.url).pathname });

/** One turn on Claude Code. Returns its session, to resume next time, and its final text. */
export async function cliTurn(o: { model: string; session: string | null; prompt: string; exec: Exec; step: (label: string) => void }) {
  const token = randomBytes(24).toString("hex");
  turns.set(token, o.exec);
  try {
    const url = `http://127.0.0.1:${process.env.PORT ?? 8787}/mcp/${token}`;
    let result: { is_error?: boolean; result?: string; session_id?: string; total_cost_usd?: number } | undefined;
    for await (const e of claude.messages.stream({
      model: o.model,
      system: SYSTEM_PROMPT,
      prompt: o.prompt,
      session_id: o.session ?? undefined,
      mcp_config: JSON.stringify({ mcpServers: { duou: { type: "http", url } } }),
      allowed_tools: ["mcp__duou", "WebSearch"],
    }) as AsyncIterable<{ type: string; message?: { content?: { type: string; name?: string; input?: { query?: string } }[] } }>) {
      if (e.type === "assistant") for (const b of e.message?.content ?? []) if (b.name === "WebSearch") o.step(`Searching for ${String(b.input?.query ?? "").slice(0, 48)}`);
      if (e.type === "result") result = e as typeof result;
    }
    if (!result || result.is_error) throw new Error(`Claude Code failed: ${result?.result ?? "no answer. Is the claude CLI installed and logged in here?"}`);
    // What the turn would have cost on the API; the subscription covers it.
    return { session: result.session_id ?? null, text: result.result ?? "", cents: (result.total_cost_usd ?? 0) * 100 };
  } finally {
    turns.delete(token);
  }
}

/** The subscription's 5-hour and weekly limits, from Claude Code's /usage (no model call). */
export const subscriptionUsage = () => claude.usage();

/** The MCP endpoint Claude Code calls during a turn (JSON-RPC over HTTP). Unknown tokens get nothing. */
export async function mcp(token: string, msg: Record<string, unknown>): Promise<{ status: number; body?: unknown }> {
  const exec = turns.get(token);
  if (!exec) return { status: 404 };
  if (msg.id === undefined) return { status: 202 }; // a notification
  const ok = (result: unknown) => ({ status: 200, body: { jsonrpc: "2.0", id: msg.id, result } });
  const params = (msg.params ?? {}) as { protocolVersion?: string; name?: string; arguments?: unknown };
  switch (msg.method) {
    case "initialize":
      return ok({ protocolVersion: params.protocolVersion ?? "2025-06-18", capabilities: { tools: {} }, serverInfo: { name: "duou", version: "1" } });
    case "ping":
      return ok({});
    case "tools/list":
      return ok({ tools: OWN_TOOLS.map((t) => ({ name: t.name, description: t.description, inputSchema: t.schema })) });
    case "tools/call": {
      const r = await exec({ id: randomUUID(), name: String(params.name), input: params.arguments ?? {} });
      return ok({ content: [{ type: "text", text: r.text }], isError: r.error });
    }
    default:
      return { status: 200, body: { jsonrpc: "2.0", id: msg.id, error: { code: -32601, message: `No method ${String(msg.method)}` } } };
  }
}
