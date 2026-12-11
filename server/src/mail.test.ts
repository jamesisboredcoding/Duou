import assert from "node:assert/strict";
import { test } from "node:test";
import { isBulk, isCritical } from "./mail.ts";

test("bulk mail is caught by its headers or the muted list, and critical subjects still get through", () => {
  assert.equal(isBulk("List-Unsubscribe: <mailto:x@news.shop.com>\r\n", "deals@news.shop.com", []), true);
  assert.equal(isBulk("Precedence: bulk\r\n", "a@b.c", []), true);
  assert.equal(isBulk("", "tomas@gmail.com", []), false);
  assert.equal(isBulk("", "promo@mail.shop.com", ["shop.com"]), true); // a muted domain covers its subdomains
  assert.equal(isBulk("", "tomas@gmail.com", ["tomas@gmail.com"]), true);
  assert.equal(isBulk("", "notshop.com@x.y", ["shop.com"]), false);
  assert.equal(isCritical("Your payment was declined"), true);
  assert.equal(isCritical("New sign-in to your account"), true);
  assert.equal(isCritical("50% off everything this weekend"), false);
});

test("isMuted matches an address, its domain and subdomains, not lookalikes", async () => {
  const { isMuted } = await import("./mail.ts");
  assert.ok(isMuted("news@mail.oldapp.com", ["oldapp.com"]));
  assert.ok(isMuted("Bob@Example.org", ["bob@example.org"]));
  assert.ok(!isMuted("x@notoldapp.com", ["oldapp.com"]));
});
