// Saved logins are typed in only here, never by the model's own code: a password placeholder stays unfilled in every
// other tool (see withCards in chat.ts). The server drives a browser as root in the sandbox, which no account's
// processes can reach, checks the page is on the login's saved website right before each keystroke, and hands the
// model only the cookies that come back.
import { sandboxRun } from "./sandbox.ts";

// Hosts where every customer gets a subdomain: there the whole host has to match, not just the last two parts.
const SHARED = ["github.io", "vercel.app", "netlify.app", "pages.dev", "web.app", "firebaseapp.com", "herokuapp.com", "blogspot.com", "onrender.com", "azurewebsites.net", "appspot.com", "workers.dev"];

/** The domain a page must be on (or under) to get this login: "https://dienynas.tamo.lt/x" gives "tamo.lt". */
export function siteBase(site: string): string | null {
  let host: string;
  try {
    host = new URL(/^[a-z]+:\/\//i.test(site.trim()) ? site.trim() : `https://${site.trim()}`).hostname.toLowerCase().replace(/\.$/, "");
  } catch {
    return null;
  }
  const parts = host.split(".");
  if (parts.length < 2 || parts.some((p) => !p) || /^[\d.]+$/.test(host)) return null;
  if (SHARED.some((s) => host === s || host.endsWith(`.${s}`))) return host;
  // shortcut: guesses two-part country suffixes (co.uk, com.au); a real public suffix list if a login ever needs one.
  const twoPart = parts.length >= 3 && parts.at(-1)!.length === 2 && ["co", "com", "org", "net", "gov", "edu", "ac", "ne", "or"].includes(parts.at(-2)!);
  return parts.slice(twoPart ? -3 : -2).join(".");
}

export const onSite = (url: string, base: string) => {
  try {
    const u = new URL(url);
    return u.protocol === "https:" && (u.hostname === base || u.hostname.endsWith(`.${base}`));
  } catch {
    return false;
  }
};

// The same check as onSite, in the browser script, run before every fill and the submit.
const SCRIPT = String.raw`
import json, sys
from urllib.parse import urlsplit
from playwright.sync_api import sync_playwright
a = json.load(sys.stdin)
B = a["base"]
def out(ok, note, pg=None, ctx=None):
    r = {"ok": ok, "note": note}
    if pg:
        r["url"] = pg.url
        try:
            r["title"] = pg.title()
            r["text"] = pg.inner_text("body")[:1500]
            r["password_field_left"] = pg.locator("input[type=password]").first.is_visible()
        except Exception:
            pass
    if ctx and ok:
        r["state"] = ctx.storage_state()
    print(json.dumps(r))
    sys.exit(0)
with sync_playwright() as p:
    b = p.chromium.launch()
    try:
        ctx = b.new_context(storage_state=a.get("state"))
    except Exception:
        ctx = b.new_context()
    pg = ctx.new_page()
    def here():
        u = urlsplit(pg.url)
        h = (u.hostname or "").lower()
        return u.scheme == "https" and (h == B or h.endswith("." + B))
    def guard(what):
        if not here():
            out(False, "Stopped before " + what + ": the page is on " + (urlsplit(pg.url).hostname or pg.url) + ", not on " + B + ", the website saved with this login.", pg)
    def settle(ms):
        try:
            pg.wait_for_load_state("networkidle", timeout=ms)
        except Exception:
            pass
    pg.goto(a["url"], wait_until="domcontentloaded", timeout=45000)
    settle(8000)
    guard("typing anything")
    pw = pg.locator(a.get("password_selector") or "input[type=password]").first
    user = pg.locator(a.get("username_selector") or "input[type=email], input[autocomplete=username], input[name*=user i], input[name*=login i], input[name*=email i], input[type=text]").first
    try:
        pw.wait_for(state="visible", timeout=6000)
    except Exception:
        # Username first, password on the next step (Google, Microsoft and the like).
        if not a.get("username"):
            out(False, "No password field on the page, and this login has no username to type first.", pg)
        try:
            user.wait_for(state="visible", timeout=5000)
        except Exception:
            out(False, "No login form found on the page. Pass username_selector and password_selector, or open the login page first.", pg)
        guard("typing the username")
        user.fill(a["username"])
        user.press("Enter")
        settle(10000)
        try:
            pw.wait_for(state="visible", timeout=15000)
        except Exception:
            out(False, "Typed the username, but no password field came up.", pg)
    else:
        if a.get("username") and user.count() and user.is_visible():
            guard("typing the username")
            user.fill(a["username"])
    guard("typing the password")
    pw.fill(a["password"])
    guard("submitting")
    if a.get("submit_selector"):
        pg.locator(a["submit_selector"]).first.click()
    else:
        pw.press("Enter")
    pg.wait_for_timeout(1500)
    settle(15000)
    out(True, "Submitted.", pg, ctx)
`;

export interface LoginInput {
  url: string;
  state: string;
  username_selector?: string;
  password_selector?: string;
  submit_selector?: string;
}

/** Logs in with a saved login and saves the cookies to `state` in the account's home, for its own Playwright scripts. */
export async function logIn(userId: string, login: Record<string, string>, i: LoginInput): Promise<{ text: string; error: boolean }> {
  if (!login.password) return { text: "That login has no password saved.", error: true };
  const base = siteBase(login.site ?? "");
  if (!base) return { text: "That login has no website saved, so I won't type its password anywhere. Ask the user to add the website to it in Secrets.", error: true };
  if (!onSite(i.url, base)) return { text: `url must be an https page on ${base}, the website saved with this login.`, error: true };
  if (!i.state || i.state.includes("\0")) return { text: "state is required: a file path in your home directory, like tamo-state.json", error: true };
  // An earlier session, if there is one, so a site that remembers the device doesn't ask again.
  const prev = await sandboxRun(userId, ["sh", "-c", 'cat -- "$1" 2>/dev/null', "sh", i.state], "", 15);
  let state: unknown;
  try {
    state = prev.code === 0 && prev.out.trim() ? JSON.parse(prev.out) : undefined;
  } catch {
    state = undefined;
  }
  const input = JSON.stringify({ base, url: i.url, username: login.username ?? "", password: login.password, state, username_selector: i.username_selector, password_selector: i.password_selector, submit_selector: i.submit_selector });
  const r = await sandboxRun(null, ["timeout", "-k", "5", "120", "python3", "-c", SCRIPT], input, 135);
  const line = r.out.trim().split("\n").at(-1) ?? "";
  let res: { ok: boolean; note: string; url?: string; title?: string; text?: string; password_field_left?: boolean; state?: unknown };
  try {
    res = JSON.parse(line);
  } catch {
    return { text: `The browser failed: ${r.out.replace(login.password, "&password&").trim().slice(-600)}`, error: true };
  }
  if (res.state) {
    const w = await sandboxRun(userId, ["sh", "-c", 'umask 077 && cat > "$1"', "sh", i.state], JSON.stringify(res.state), 15);
    if (w.code !== 0) return { text: `Logged in, but couldn't save the cookies to ${i.state}: ${w.out.trim().slice(0, 200)}`, error: true };
  }
  const page = [res.url && `Now on: ${res.url}`, res.title && `Title: ${res.title}`, res.password_field_left && "A password field is still showing: the login may have failed.", res.text && `Page text:\n${res.text}`];
  const saved = res.state ? `Cookies saved to ${i.state}: load them with browser.new_context(storage_state="${i.state}").` : "";
  return { text: [res.note, saved, ...page].filter(Boolean).join("\n"), error: !res.ok };
}
