import assert from "node:assert/strict";
import { test } from "node:test";
import { attachmentBlocks, contextText, decide, stepLabel } from "./chat.ts";
import { DEFAULT_SETTINGS } from "./db.ts";

test("step labels read like the trail", () => {
  assert.equal(stepLabel("bash", { command: "curl -s https://x.lt/a\njq ." }), "Running curl -s https://x.lt/a");
  assert.equal(stepLabel("web_fetch", { url: "https://www.stops.lt/vilnius" }), "Reading stops.lt");
  assert.equal(stepLabel("read", { file_path: "/home/j/Docs/slides.pptx" }), "Reading slides.pptx");
  assert.equal(stepLabel("bash", { command: "x".repeat(80) }).length, "Running ".length + 48);
  assert.equal(stepLabel("mystery", {}), "Using mystery");
});

test("context carries where, rules, facts and threads", () => {
  const t = contextText(
    { now: "2026-12-08T10:00:00+02:00" },
    "cloud",
    { facts: ["Tom is vegan"], threads: [{ title: "Dinner on Friday", summary: "Booked Lupa.", loose_end: "Waiting on Tom", updated_at: "2026-12-07T10:00:00Z", kept: false }] },
    DEFAULT_SETTINGS,
  );
  assert.match(t, /clean cloud sandbox/);
  assert.match(t, /- Tom is vegan/);
  assert.match(t, /Dinner on Friday \(2026-12-07\): Booked Lupa\. Loose end: Waiting on Tom/);
  assert.match(t, /Post publicly: never do it/);
  assert.match(t, /never above €50/);
  assert.match(contextText(undefined, "pc"), /user's own PC/);
});

test("attachments become image and document blocks, others are refused", () => {
  const [img, pdf, txt] = attachmentBlocks([
    { name: "a.jpg", media_type: "image/jpeg", data: "AAAA" },
    { name: "b.pdf", media_type: "application/pdf", data: "AAAA" },
    { name: "c.txt", media_type: "text/plain", data: Buffer.from("hello").toString("base64") },
  ]);
  assert.equal(img!.type, "image");
  assert.equal(pdf!.type, "document");
  assert.deepEqual((txt as { source: unknown }).source, { type: "text", media_type: "text/plain", data: "hello" });
  assert.throws(() => attachmentBlocks([{ name: "x.zip", media_type: "application/zip", data: "" }]), /not x\.zip/);
});

test("approvals only resolve when something is waiting", () => {
  assert.equal(decide("sesn_x", "sevt_y", true), false);
});

test("context has local weekday and location", () => {
  const t = contextText({ now: "2026-12-08T23:30:00+02:00", location: { lat: 54.6872, lon: 25.2797, accuracy_m: 30 } }, "cloud");
  assert.match(t, /Tuesday/);
  assert.match(t, /54\.68720, 25\.27970 \(within about 30 m\)/);
  assert.match(contextText({}, "cloud"), /location: unknown/);
});
