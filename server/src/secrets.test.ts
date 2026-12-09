import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { test } from "node:test";
import { seal, slug, unseal } from "./secrets.ts";
import { fill, locationVault, makeVault, mergeVaults, scrub } from "./vault.ts";

test("sealed secrets open only with their key and can't be altered", () => {
  const k = randomBytes(32);
  const s = seal('{"password":"hunter2"}', k);
  assert.doesNotMatch(Buffer.from(s, "base64").toString("latin1"), /hunter2/);
  assert.equal(unseal(s, k), '{"password":"hunter2"}');
  assert.throws(() => unseal(s, randomBytes(32)));
  const b = Buffer.from(s, "base64");
  b[b.length - 1] ^= 1;
  assert.throws(() => unseal(b.toString("base64"), k));
});

test("secrets become placeholders next to the location", () => {
  assert.equal(slug(" My Visa Card! "), "my_visa_card");
  const v = mergeVaults(locationVault({ lat: 54.6872, lon: 25.2797 }), makeVault({ passwords: { tamo: { username: "jonas", password: "hunter2" } } }));
  assert.deepEqual(fill({ cmd: "login &passwords.tamo.username& &passwords.tamo.password& near &location&" }, v), {
    cmd: "login jonas hunter2 near 54.68720,25.27970",
  });
  assert.equal(scrub("welcome jonas (hunter2)", v), "welcome &passwords.tamo.username& (&passwords.tamo.password&)");
});
