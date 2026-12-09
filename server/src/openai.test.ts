import assert from "node:assert/strict";
import { test } from "node:test";
import { closeOpenAI, openaiMessage } from "./openai.ts";

test("unanswered GPT tool calls get closed", () => {
  const items = closeOpenAI([
    { type: "function_call", call_id: "a", name: "bash", arguments: "{}" },
    { type: "function_call_output", call_id: "a", output: "ok" },
    { type: "function_call", call_id: "b", name: "bash", arguments: "{}" },
  ]);
  assert.deepEqual(items.at(-1), { type: "function_call_output", call_id: "b", output: "Cancelled before it ran." });
  assert.equal(items.length, 4);
});

test("files become GPT input parts", () => {
  const m = openaiMessage(["hi"], [{ name: "a.png", media_type: "image/png", data: "QQ==" }, { name: "n.txt", media_type: "text/plain", data: "aGk=" }]);
  assert.deepEqual(m.content, [
    { type: "input_text", text: "hi" },
    { type: "input_image", image_url: "data:image/png;base64,QQ==" },
    { type: "input_text", text: "n.txt:\nhi" },
  ]);
});
