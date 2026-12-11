import { execFile } from "node:child_process";

// The container from docker-compose.yml. The server runs on the host and execs into it, so the
// sandbox has no port of its own that a command inside could use to act as someone else.
const CONTAINER = process.env.DUOU_SANDBOX ?? "duou-sandbox";
const MAX_OUTPUT = 30_000;
const made = new Set<string>();

/** One Linux user per account, named from its id. */
export const linuxUser = (userId: string) => `u${userId.replace(/[^0-9a-f]/gi, "").slice(0, 30)}`;

function docker(args: string[], timeoutMs: number, input?: string) {
  return new Promise<{ code: number; out: string }>((resolve) => {
    const child = execFile("docker", args, { timeout: timeoutMs, maxBuffer: 20_000_000 }, (err, stdout, stderr) => {
      const code = err ? (typeof err.code === "number" ? err.code : 1) : 0;
      resolve({ code, out: stdout + (stderr ? `${stdout ? "\n" : ""}${stderr}` : "") });
    });
    child.stdin?.end(input ?? "");
  });
}

/** Runs a program in the sandbox with input on stdin: as root (user null), out of reach of every account's processes, or as this account. */
export async function sandboxRun(userId: string | null, argv: string[], input: string, timeoutSec: number) {
  const as = userId ? linuxUser(userId) : null;
  if (as) await ensureUser(as);
  const who = as ? ["-u", as, "-w", `/home/${as}`] : [];
  return docker(["exec", "-i", ...who, CONTAINER, ...argv], timeoutSec * 1000, input);
}

async function ensureUser(name: string) {
  if (made.has(name)) return;
  const r = await docker(
    // The home outlives the container (a rebuild, a restored backup) but its old uid doesn't: hand it back.
    ["exec", CONTAINER, "sh", "-c", 'id -u "$1" >/dev/null 2>&1 || { useradd -m -s /bin/bash "$1" 2>/dev/null; chown -R "$1:$1" "/home/$1" && chmod 700 "/home/$1"; }', "sh", name],
    30_000,
  );
  if (r.code !== 0) throw new Error(`The sandbox isn't running (docker compose up -d in server/): ${r.out.trim().slice(0, 200)}`);
  made.add(name);
}

/** Keeps the start and end of long output, where errors and results usually are. */
export function clipOutput(s: string, max = MAX_OUTPUT) {
  if (s.length <= max) return s;
  const half = Math.floor(max / 2);
  return `${s.slice(0, half)}\n\n[... ${s.length - max} characters cut ...]\n\n${s.slice(-half)}`;
}

const IMAGE_TYPES: Record<string, string> = { png: "image/png", jpg: "image/jpeg", jpeg: "image/jpeg", webp: "image/webp", gif: "image/gif" };

/** An image from this account's home directory, as base64, read as that user so it can't reach anyone else's. */
export async function readImage(userId: string, path: string) {
  const media_type = IMAGE_TYPES[path.split(".").pop()?.toLowerCase() ?? ""];
  if (!media_type) throw new Error("look takes png, jpg, webp or gif files");
  const name = linuxUser(userId);
  await ensureUser(name);
  const r = await docker(
    ["exec", "-u", name, "-w", `/home/${name}`, CONTAINER, "sh", "-c", '[ "$(stat -c %s "$1")" -le 4000000 ] || { echo "over 4 MB" >&2; exit 1; }; base64 -w0 "$1"', "sh", path],
    30_000,
  );
  if (r.code !== 0) throw new Error(`Couldn't read ${path}: ${r.out.trim().slice(0, 200)}`);
  return { media_type, data: r.out.trim() };
}

/** Kills everything this account has running in the sandbox, like a browser script stuck on a page. */
export const stopCommands = (userId: string) => docker(["exec", CONTAINER, "pkill", "-KILL", "-u", linuxUser(userId)], 10_000);

/** Runs a command as this account's user, in its home directory, which persists between chats. */
export async function bash(userId: string, command: string, timeoutSec = 120) {
  const name = linuxUser(userId);
  await ensureUser(name);
  const t = Math.min(Math.max(Math.round(timeoutSec), 1), 600);
  const r = await docker(
    ["exec", "-u", name, "-w", `/home/${name}`, "-e", `HOME=/home/${name}`, CONTAINER, "timeout", "-k", "5", String(t), "bash", "-lc", command],
    (t + 15) * 1000,
  );
  const note = r.code === 124 ? `\n[stopped after ${t}s]` : "";
  return { code: r.code, output: clipOutput(r.out) + note };
}
