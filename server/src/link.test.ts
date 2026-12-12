import assert from "node:assert/strict";
import { EventEmitter } from "node:events";
import test from "node:test";
import { contextText } from "./chat.ts";
import { computerAgent, describe, devicesTool, linkResult, openLink, parseDevice, pcBash, pcOpen, releaseComputers, startComputer, userStopped, whereText } from "./link.ts";

test("parseDevice reads the app's device and guesses phone or PC from the system", () => {
  assert.deepEqual(parseDevice({ kind: "pc", os: "Linux", distro: "Fedora Linux 44", name: "fedora" }), {
    kind: "pc", os: "linux", os_version: undefined, distro: "Fedora Linux 44", name: "fedora",
  });
  assert.equal(parseDevice({ os: "android" })?.kind, "phone");
  assert.equal(parseDevice({ os: "windows" })?.kind, "pc");
  assert.equal(parseDevice({}), undefined);
  assert.equal(parseDevice("pc"), undefined);
});

test("the context says which device the user writes from", () => {
  assert.match(contextText({ device: { kind: "pc", os: "linux", distro: "Fedora Linux 44", name: "fedora" } }), /writing from their PC: Linux, Fedora Linux 44, called fedora/);
  assert.match(contextText({ device: { kind: "phone", os: "android", os_version: "15" } }), /writing from their phone: Android, 15\./);
  assert.match(contextText({}), /device: unknown/);
  assert.equal(describe({ kind: "phone", os: "ios" }), "phone: iOS");
});

/** A fake GET /link: records what the server sends, and the app answers every command with ok. */
function fakeApp(userId: string, device = { kind: "pc" as const, os: "linux", name: "fedora" }) {
  const req = new EventEmitter();
  const sent: Record<string, unknown>[] = [];
  const res = {
    destroyed: false,
    writableEnded: false,
    writeHead() {},
    write(chunk: string) {
      if (!chunk.startsWith("data: ")) return;
      const e = JSON.parse(chunk.slice(6)) as Record<string, unknown>;
      sent.push(e);
      if (e.type === "command") queueMicrotask(() => linkResult(userId, String(e.id), true, ""));
    },
  };
  openLink(req as never, res as never, userId, device);
  return { session: String(sent[0]!.session), sent, close: () => req.emit("close") };
}

test("computer use: the user's rule, Stop until the next message, commands on the PC, and the agent loop", async () => {
  const step = () => {};
  const yes = async () => true;
  let asked = 0;
  const askYes = async () => (asked++, true);
  const phone = fakeApp("u1", { kind: "phone", os: "android" } as never);
  const pc = fakeApp("u1");
  try {
    assert.match(devicesTool("u1").text, /phone: Android[^]*PC: Linux, called fedora/);
    assert.equal(devicesTool("u2").text, "No device has Duou open right now.");
    assert.match(whereText("u1", "c1", "pc"), /on the user's PC: Linux, called fedora/);
    assert.match(whereText("u2", "c1", "pc"), /isn't open on a PC/);

    assert.match((await startComputer("u1", "c1", phone.session, "just_do_it", yes, "t", step)).error!, /No such PC/);
    assert.match((await startComputer("u1", "c1", undefined, "never", yes, "t", step)).error!, /never/);
    assert.match((await startComputer("u1", "c1", undefined, "ask_first", async () => false, "t", step)).error!, /said no/);

    // Asked once for the turn, then commands and computer use go ahead.
    assert.equal((await pcBash("u1", "c1", "ls", 5, "ask_first", askYes)).error, false);
    assert.deepEqual([pc.sent.at(-1)!.action, pc.sent.at(-1)!.command], ["bash", "ls"]);
    assert.equal("error" in (await startComputer("u1", "c1", undefined, "ask_first", askYes, "t", step)), false);
    assert.equal(asked, 1);
    assert.equal(pc.sent.at(-1)!.action, "start_computer_use");
    assert.match((await startComputer("u1", "c2", undefined, "just_do_it", yes, "t", step)).error!, /Another chat/);

    // The agent: acts until the model stops calling the tool, then reports.
    const replies: unknown[] = [];
    const script = [
      { calls: [{ id: "1", name: "computer", input: { action: "click", x: 10, y: 20 } }], text: "", cents: 1 },
      { calls: [], text: "Opened it.", cents: 1 },
    ];
    const brain = { next: async () => script.shift()!, reply: (r: unknown) => replies.push(r), history: () => [] };
    const r = await computerAgent({ userId: "u1", chatId: "c1", brain, step, stopped: () => false });
    assert.equal(r.text, "Opened it.");
    assert.equal(r.cents, 2);
    assert.deepEqual([pc.sent.at(-1)!.action, pc.sent.at(-1)!.command, pc.sent.at(-1)!.x], ["computer", "click", 10]);

    assert.equal(userStopped("u1", pc.session), true);
    assert.match((await startComputer("u1", "c1", undefined, "just_do_it", yes, "t", step)).error!, /pressed Stop/);
    releaseComputers("c1"); // the user's next message may ask again, and is asked again
    assert.equal("error" in (await startComputer("u1", "c1", undefined, "ask_first", askYes, "t", step)), false);
    assert.equal(asked, 2);
    releaseComputers("c1");
    assert.equal(pc.sent.at(-1)!.action, "stop_computer_use");
  } finally {
    pc.close();
    phone.close();
  }
});

test("open_on_pc follows its own rule, asking every time on ask_first, and doesn't approve computer use", async () => {
  const pc = fakeApp("u3");
  let asked = 0;
  try {
    assert.match((await pcOpen("u3", "c3", { app: "Firefox" }, "never", async () => true)).text, /never/);
    assert.match((await pcOpen("u3", "c3", { app: "Firefox" }, "ask_first", async () => (asked++, false))).text, /said no/);
    assert.equal((await pcOpen("u3", "c3", { target: "https://tamo.lt" }, "ask_first", async () => (asked++, true))).error, false);
    assert.equal(asked, 2);
    assert.equal((await pcOpen("u3", "c3", {}, "just_do_it", async () => true)).error, true);
    assert.equal(pc.sent.filter((e) => e.action === "open").length, 1);
    assert.match((await startComputer("u3", "c3", undefined, "ask_first", async () => false, "t", () => {})).error!, /said no/);
  } finally {
    pc.close();
    releaseComputers("c3");
  }
});
