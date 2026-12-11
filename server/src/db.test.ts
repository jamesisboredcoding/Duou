import assert from "node:assert/strict";
import { test } from "node:test";
import { checkPassword, checkSignup, failed, hashPassword, hashToken, isOwner, lockedOut } from "./auth.ts";
import { DEFAULT_SETTINGS, inQuietHours, isBriefTime, mergeSettings } from "./db.ts";
import { briefText } from "./schedule.ts";

const env = { DUOU_OWNER_EMAIL: "me@x.com", DUOU_ALLOWED_EMAILS: "friend@x.com, other@x.com" };

test("passwords hash with a salt and check in constant time", async () => {
  const h = await hashPassword("correct horse battery");
  assert.match(h, /^scrypt\$[\w-]+\$[\w-]+$/);
  assert.notEqual(h, await hashPassword("correct horse battery"));
  assert.equal(await checkPassword("correct horse battery", h), true);
  assert.equal(await checkPassword("wrong horse battery", h), false);
  assert.equal(await checkPassword("x", "garbage"), false);
  assert.equal(hashToken("abc").length, 64);
});

test("only the owner and allowed emails can make accounts", () => {
  assert.equal(checkSignup("Me@x.com", "long enough pw", env), null);
  assert.equal(checkSignup("friend@x.com", "long enough pw", env), null);
  assert.match(checkSignup("stranger@x.com", "long enough pw", env)!, /private/);
  assert.match(checkSignup("me@x.com", "short", env)!, /10 characters/);
  assert.match(checkSignup("not-an-email", "long enough pw", env)!, /email/);
  assert.match(checkSignup("me@x.com", "long enough pw", {})!, /private/); // nobody configured: nobody joins
  assert.equal(isOwner("ME@x.com", env), true);
  assert.equal(isOwner("friend@x.com", env), false);
});

test("five wrong passwords lock an email for 15 minutes", () => {
  const t0 = 1_000_000;
  for (let i = 0; i < 5; i++) failed("lock@x.com", t0);
  assert.equal(lockedOut("lock@x.com", t0 + 1000), true);
  assert.equal(lockedOut("lock@x.com", t0 + 16 * 60_000), false);
});

test("quiet hours wrap past midnight in the user's timezone", () => {
  const s = { ...DEFAULT_SETTINGS, quiet_from: "22:00", quiet_to: "07:00" };
  assert.equal(inQuietHours(s, 120, new Date("2026-12-08T21:30:00Z")), true); // 23:30 local
  assert.equal(inQuietHours(s, 120, new Date("2026-12-08T06:00:00Z")), false); // 08:00 local
  assert.equal(inQuietHours({ ...s, quiet_from: null }, 120, new Date("2026-12-08T21:30:00Z")), false);
  assert.equal(isBriefTime(DEFAULT_SETTINGS, 120, new Date("2026-12-08T05:30:20Z")), true); // 07:30 local
});

test("settings only take known keys of the right type", () => {
  const m = mergeSettings(DEFAULT_SETTINGS, { paused: true, spending_limit: "lots", morning_brief: null, quiet_to: "6am", evil: 1 });
  assert.equal(m.paused, true);
  assert.equal(m.spending_limit, 50);
  assert.equal(m.morning_brief, null);
  assert.equal(m.quiet_to, "07:00");
  assert.equal("evil" in m, false);
});

test("the brief says nothing when there's nothing", () => {
  assert.equal(briefText([], 0), null);
  assert.equal(briefText(["Dinner on Friday"], 2), "1 thing still open: Dinner on Friday. 2 new articles on topics you follow.");
});

test("job picks keep only known jobs and models", () => {
  const s = mergeSettings(DEFAULT_SETTINGS, { jobs: { news: "openai", brief: "gpt-9", hack: "openai" } });
  assert.deepEqual(s.jobs, { routing: "claude", brief: "claude", news: "openai", sensitive: "claude" });
  assert.deepEqual(mergeSettings(DEFAULT_SETTINGS, { mail_block: ["@News.Example.com", " x@y.z ", 5, "x@y.z"] }).mail_block, ["news.example.com", "x@y.z"]);
  assert.equal(DEFAULT_SETTINGS.jobs.news, "claude"); // the defaults aren't changed in place
  // My Claude is one person's subscription: never for news, which is checked once for everyone.
  const m = mergeSettings(DEFAULT_SETTINGS, { jobs: { brief: "my_claude", news: "my_claude" } });
  assert.equal(m.jobs.brief, "my_claude");
  assert.equal(m.jobs.news, "claude");
});

test("humor takes only its three values; personality is trimmed and capped", async () => {
  const { DEFAULT_SETTINGS, mergeSettings } = await import("./db.ts");
  assert.equal(mergeSettings(DEFAULT_SETTINGS, { humor: "playful" }).humor, "playful");
  assert.equal(mergeSettings(DEFAULT_SETTINGS, { humor: "evil" }).humor, "light");
  assert.equal(mergeSettings(DEFAULT_SETTINGS, { personality: `  ${"x".repeat(700)} ` }).personality.length, 600);
});

test("computer_steps is clamped to 20–1000 and must be a number", () => {
  assert.equal(mergeSettings(DEFAULT_SETTINGS, { computer_steps: 5000 }).computer_steps, 1000);
  assert.equal(mergeSettings(DEFAULT_SETTINGS, { computer_steps: 3 }).computer_steps, 20);
  assert.equal(mergeSettings(DEFAULT_SETTINGS, { computer_steps: "lots" }).computer_steps, 80);
});
