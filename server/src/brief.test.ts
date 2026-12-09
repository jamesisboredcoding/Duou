import assert from "node:assert/strict";
import { test } from "node:test";
import { briefKey, isQuiet, parseBrief } from "./brief.ts";

test("brief keeps real chips and drops invented chat ids", () => {
  const out = parseBrief(
    JSON.stringify({
      sentences: [
        { text: "Tom hasn't replied about Friday.", chip_label: "nudge him", chip_prompt: "Draft a nudge to Tom about Friday dinner", chat_id: "c1" },
        { text: "Two AI releases landed.", chip_label: "the short version", chip_prompt: "Summarize X and Y", chat_id: "made-up" },
        { text: "I'll remind you at 14:27.", chip_label: "", chip_prompt: "", chat_id: "" },
        { text: "  ", chip_label: "", chip_prompt: "", chat_id: "" },
      ],
    }),
    new Set(["c1"]),
  );
  assert.equal(out.length, 3);
  assert.equal(out[0]!.chip!.chat_id, "c1");
  assert.equal(out[1]!.chip!.chat_id, undefined);
  assert.equal(out[2]!.chip, undefined);
});

test("an empty day needs no brief, and the key changes with the data", () => {
  const empty = { local_now: "2026-12-08 20:00", open: [], reminders: [], done: [], news: [], mail: [] };
  assert.equal(isQuiet(empty), true);
  const withReminder = { ...empty, reminders: [{ at: "2026-12-09 14:27", title: "Bus" }] };
  assert.equal(isQuiet(withReminder), false);
  assert.notEqual(briefKey(empty), briefKey(withReminder));
});
