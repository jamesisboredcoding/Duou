import assert from "node:assert/strict";
import { test } from "node:test";
import { onSite, siteBase } from "./login.ts";

test("a login's website gives the domain its password may be typed on", () => {
  assert.equal(siteBase("tamo.lt"), "tamo.lt");
  assert.equal(siteBase("https://dienynas.tamo.lt/login"), "tamo.lt");
  assert.equal(siteBase("www.bbc.co.uk"), "bbc.co.uk");
  assert.equal(siteBase("me.github.io"), "me.github.io");
  assert.equal(siteBase(""), null);
  assert.equal(siteBase("localhost"), null);
  assert.equal(siteBase("192.168.1.1"), null);
});

test("only https pages on that domain pass", () => {
  assert.ok(onSite("https://dienynas.tamo.lt/prisijungimas", "tamo.lt"));
  assert.ok(onSite("https://tamo.lt/", "tamo.lt"));
  assert.ok(!onSite("http://tamo.lt/", "tamo.lt"));
  assert.ok(!onSite("https://tamo.lt.evil.com/", "tamo.lt"));
  assert.ok(!onSite("https://eviltamo.lt/", "tamo.lt"));
  assert.ok(!onSite("https://evil.com/?tamo.lt", "tamo.lt"));
  assert.ok(!onSite("https://other.github.io/", "me.github.io"));
  assert.ok(!onSite("not a url", "tamo.lt"));
});
