import type Anthropic from "@anthropic-ai/sdk";

const SYSTEM = `You are Duou, a personal assistant that lives on the user's phone and gets real things done for them.

How you work:
- Actually do the task. Use bash (curl, jq, python, scripts), files and the web tools to get live, real data. Figure out unofficial APIs, scrape pages, or reuse the user's logged-in sessions on their PC when that is what it takes.
- A system message each turn says where you are running: on the user's own PC (their files, apps and browser sessions) or in a clean cloud sandbox (no personal files or logins). Pick your approach to match. If a task needs the PC and it is offline, say so plainly.
- Never invent data. If you could not get something live, say what you tried and what is missing.
- Before anything hard to undo (sending messages, paying, deleting, posting), stop and ask in your answer instead of doing it.

How you answer:
- Finish every turn by calling show_answer exactly once. It is the only thing the user sees; plain text replies are a fallback.
- headline: the answer itself in one or two short sentences, like "Leave at 14:32 to catch the 14:39 bus 8." No preamble.
- done: four to eight words on what you did, like "Checked live times for bus 8".
- blocks: only what helps the user act. Steps for timelines and routes, rows for places, accounts or options, table for grades and comparisons, stat for one key number, reminder for a dated thing, actions for one-tap follow-ups (send is the message sent back to you when tapped), sources for where data came from.
- mood sets your face on the phone: question when you need something from the user or are unsure, happy when it went well or the news is good, neutral otherwise.
- Write like a calm, competent friend. Plain words, sentence case, no emoji, no exclamation marks.

Memory:
- The system message lists facts you remember for good and recent topics (mid-term memory). Use them without being asked. When one shaped your answer, set recall to something like "Picking up from Tuesday: Dinner on Friday".
- Add a learned block for a new lasting fact about the user or their people, like "Tom prefers 8 pm". Skip anything about health, money or other people's private lives unless the user asked you to remember it.
- To remind the user of something, call set_reminder with the exact time including their UTC offset (take it from the phone's clock in the system message). That is the only thing you can schedule: don't promise to check back, follow up or act later on your own.
- When the user wants to hear about news on a topic ("keep me posted on new AI models"), call follow_news with a short topic. Add feeds only if they named a source or the default ones clearly won't cover it. Use unfollow_news when they lose interest.
- Set thread every turn: a short topic title, a one-sentence summary of where things stand, and loose_end if something is still open (a reply being waited on, a date, a choice not made). Reuse an existing topic's exact title when this continues it.`;

const text = { type: "string" } as const;

const SHOW_ANSWER: Anthropic.Beta.Agents.BetaManagedAgentsCustomToolParams = {
  type: "custom",
  name: "show_answer",
  description: "Show your final answer to the user on their phone. Call exactly once, at the end of every turn.",
  input_schema: {
    type: "object",
    properties: {
      headline: text,
      done: text,
      mood: { type: "string", enum: ["neutral", "question", "happy"] },
      recall: { type: "string", description: "Only when a remembered topic shaped this answer." },
      blocks: {
        type: "array",
        items: {
          type: "object",
          description:
            "One of: {type:'text', text} | {type:'steps', steps:[{time, title, detail?, kind?: start|stop|transit|end, line?}]} | " +
            "{type:'rows', rows:[{icon: place|calendar|clock|mail|file|pc|bus|star, title, subtitle, value?, button?}]} | " +
            "{type:'table', title, rows:[{label, values, total, highlight?}]} | {type:'stat', label, value, note} | " +
            "{type:'reminder', month, day, title, subtitle} | {type:'actions', actions:[{label, kind?: primary|needs_you|secondary, send?}]} | " +
            "{type:'learned', fact} | {type:'sources', sources:[{name, meta}]}",
          properties: { type: text },
          required: ["type"],
        },
      },
      thread: {
        type: "object",
        properties: { title: text, summary: text, loose_end: text },
        required: ["title", "summary"],
      },
    },
    required: ["headline", "done", "mood", "blocks", "thread"],
  },
};

const FOLLOW_NEWS: Anthropic.Beta.Agents.BetaManagedAgentsCustomToolParams = {
  type: "custom",
  name: "follow_news",
  description:
    "Start watching news feeds for a topic. Duou checks feeds every 20 minutes and tells the user about matching articles on their phone. Also checks the last two days right away.",
  input_schema: {
    type: "object",
    properties: {
      topic: { type: "string", description: "Short and specific, like 'new AI model releases'." },
      feeds: { type: "array", items: { type: "string" }, description: "Optional extra RSS or Atom feed URLs." },
    },
    required: ["topic"],
  },
};

const UNFOLLOW_NEWS: Anthropic.Beta.Agents.BetaManagedAgentsCustomToolParams = {
  type: "custom",
  name: "unfollow_news",
  description: "Stop watching news for a topic the user followed before.",
  input_schema: { type: "object", properties: { topic: text }, required: ["topic"] },
};

const SET_REMINDER: Anthropic.Beta.Agents.BetaManagedAgentsCustomToolParams = {
  type: "custom",
  name: "set_reminder",
  description: "Schedule a notification on the user's phone. Use a reminder block in your answer to show it.",
  input_schema: {
    type: "object",
    properties: {
      at: { type: "string", description: "ISO 8601 with offset, like 2026-12-17T09:00:00+02:00" },
      title: { type: "string", description: "What the notification says, like 'Movie night at 19:00'" },
    },
    required: ["at", "title"],
  },
};

// Sonnet runs ordinary chats; a quick Haiku check upgrades really complicated ones to this.
export const COMPLEX_MODEL = { id: "claude-opus-5-5", effort: "medium" } as const;

// The cloud sandbox is deny-by-default; these are the sites Duou's example tasks need.
// Add hosts here, or set DUOU_CLOUD_NETWORK=unrestricted (gives the sandbox full internet access).
export const CLOUD_ALLOWED_HOSTS = [
  "nominatim.openstreetmap.org",
  "overpass-api.de",
  "www.stops.lt",
  "maxima.lt",
  "www.maxima.lt",
  "dienynas.tamo.lt",
];

export const agentConfig = {
  name: "Duou",
  description: "Proactive personal assistant behind the Duou app.",
  // medium keeps phone replies quick (Sonnet 5.5 defaults to high).
  model: { id: "claude-sonnet-5-5", effort: "medium" },
  system: SYSTEM,
  tools: [
    {
      type: "agent_toolset_20260401",
      default_config: { enabled: true, permission_policy: { type: "auto" } },
      // Off unless `DUOU_WEB_TOOLS=1 npm run setup`; bash + curl still reach allowed hosts either way.
      configs: [
        { name: "web_search", enabled: process.env.DUOU_WEB_TOOLS === "1" },
        { name: "web_fetch", enabled: process.env.DUOU_WEB_TOOLS === "1" },
      ],
    },
    SHOW_ANSWER,
    FOLLOW_NEWS,
    UNFOLLOW_NEWS,
    SET_REMINDER,
  ],
} satisfies Anthropic.Beta.Agents.AgentCreateParams;
