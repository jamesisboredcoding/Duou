import assert from "node:assert/strict";
import { test } from "node:test";
import { checkWatch } from "./watch.ts";

test("watchers need something to run and a sane schedule", () => {
  assert.throws(() => checkWatch("script", "", 10), /run is required/);
  assert.throws(() => checkWatch("script", "curl x", null), /needs every_minutes/);
  assert.throws(() => checkWatch("script", "curl x", 2), /at least 5/);
  assert.throws(() => checkWatch("task", "check the forum", 10), /at least 30/);
  checkWatch("task", "check the forum", null); // a one-time task
  checkWatch("script", "curl x", 60);
});
