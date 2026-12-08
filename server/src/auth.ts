// Accounts without a third party: scrypt password hashes and random sign-in tokens, both with Node's crypto.
import { createHash, randomBytes, scrypt, timingSafeEqual } from "node:crypto";
import { promisify } from "node:util";

const scryptAsync = promisify(scrypt) as (pw: string, salt: Buffer, len: number, opts: object) => Promise<Buffer>;
const PARAMS = { N: 16384, r: 8, p: 1, maxmem: 64 * 1024 * 1024 };

/** "scrypt$<salt>$<hash>", both base64url. */
export async function hashPassword(password: string) {
  const salt = randomBytes(16);
  const hash = await scryptAsync(password.normalize("NFKC"), salt, 32, PARAMS);
  return `scrypt$${salt.toString("base64url")}$${hash.toString("base64url")}`;
}

export async function checkPassword(password: string, stored: string) {
  const [kind, salt, hash] = stored.split("$");
  if (kind !== "scrypt" || !salt || !hash) return false;
  const want = Buffer.from(hash, "base64url");
  const got = await scryptAsync(password.normalize("NFKC"), Buffer.from(salt, "base64url"), want.length, PARAMS);
  return timingSafeEqual(got, want);
}

export const newToken = () => randomBytes(32).toString("base64url");
export const hashToken = (token: string) => createHash("sha256").update(token).digest("hex");

const list = (v?: string) => (v ?? "").split(",").map((s) => s.trim().toLowerCase()).filter(Boolean);
export const isOwner = (email: string, env = process.env) => list(env.DUOU_OWNER_EMAIL).includes(email.toLowerCase());
/** Only the owner and DUOU_ALLOWED_EMAILS can make an account: anyone else would be spending your API credits. */
export const mayJoin = (email: string, env = process.env) => isOwner(email, env) || list(env.DUOU_ALLOWED_EMAILS).includes(email.toLowerCase());

export function checkSignup(email: unknown, password: unknown, env = process.env): string | null {
  if (typeof email !== "string" || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return "That doesn't look like an email address";
  if (typeof password !== "string" || password.length < 10) return "Use a password of at least 10 characters";
  if (password.length > 200) return "That password is too long";
  if (!mayJoin(email, env)) return "This Duou is private. Ask its owner to add your email.";
  return null;
}

// Wrong passwords: 5 per email per 15 minutes, then wait. In memory, so a restart resets it.
const failures = new Map<string, number[]>();
const WINDOW_MS = 15 * 60_000;
export function lockedOut(email: string, now = Date.now()) {
  const recent = (failures.get(email) ?? []).filter((t) => now - t < WINDOW_MS);
  failures.set(email, recent);
  return recent.length >= 5;
}
export function failed(email: string, now = Date.now()) {
  failures.set(email, [...(failures.get(email) ?? []), now]);
}
