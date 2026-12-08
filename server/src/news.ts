// News for you: poll feeds, embed new items locally, shortlist against followed topics, let Haiku confirm.
import type Anthropic from "@anthropic-ai/sdk";
import { sql } from "./db.ts";
import { notify } from "./push.ts";

export const DEFAULT_FEEDS = [
  "https://hnrss.org/frontpage",
  "https://www.theverge.com/rss/index.xml",
  "https://feeds.arstechnica.com/arstechnica/index",
  "https://techcrunch.com/feed/",
  "https://feeds.bbci.co.uk/news/world/rss.xml",
];

export interface FeedItem {
  id: string;
  title: string;
  link: string;
  summary: string;
  source: string;
  published: string;
}
// Embeddings run on this machine (all-MiniLM, ~25 MB, downloaded once on first use). No API key.
let extractor: Promise<(t: string[], o: object) => Promise<{ tolist(): number[][] }>> | undefined;
async function embed(texts: string[]): Promise<number[][]> {
  if (!texts.length) return [];
  extractor ??= import("@huggingface/transformers").then(
    (m) => m.pipeline("feature-extraction", "onnx-community/all-MiniLM-L6-v2-ONNX") as never,
  );
  return (await (await extractor)(texts, { pooling: "mean", normalize: true })).tolist();
}

/** Vectors are normalized, so the dot product is the cosine. */
export const cosine = (a: number[], b: number[]) => a.reduce((s, x, i) => s + x * (b[i] ?? 0), 0);

const ENTITIES: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " " };
const decode = (s: string) =>
  s.replace(/&(#x?[0-9a-f]+|\w+);/gi, (m, e: string) =>
    e[0] === "#" ? String.fromCodePoint(parseInt(e.slice(e[1] === "x" ? 2 : 1), e[1] === "x" ? 16 : 10)) : (ENTITIES[e] ?? m),
  );
// Feeds often escape their HTML, so decode, strip tags, then decode what the tags hid.
function clean(raw = "") {
  return decode(decode(raw.replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1")).replace(/<[^>]+>/g, " "))
    .replace(/\s+/g, " ")
    .trim();
}
const tag = (xml: string, name: string) => xml.match(new RegExp(`<${name}(?:\\s[^>]*)?>([\\s\\S]*?)</${name}>`, "i"))?.[1];

/** RSS 2.0 and Atom, the parts we need. */
export function parseFeed(xml: string, source: string): FeedItem[] {
  const blocks = xml.match(/<item[\s>][\s\S]*?<\/item>|<entry[\s>][\s\S]*?<\/entry>/gi) ?? [];
  return blocks.flatMap((b) => {
    const atomLink =
      b.match(/<link[^>]*rel=["']alternate["'][^>]*href=["']([^"']+)["']/i)?.[1] ?? b.match(/<link[^>]*href=["']([^"']+)["']/i)?.[1];
    const link = clean(atomLink ?? tag(b, "link"));
    const title = clean(tag(b, "title"));
    if (!title || !/^https?:\/\//.test(link)) return [];
    const summary = clean(tag(b, "description") ?? tag(b, "summary") ?? tag(b, "content")).slice(0, 400);
    const published = clean(tag(b, "pubDate") ?? tag(b, "published") ?? tag(b, "updated") ?? "");
    return [{ id: clean(tag(b, "guid") ?? tag(b, "id")) || link, title, link, summary, source, published }];
  });
}

async function fetchFeed(url: string): Promise<FeedItem[]> {
  const res = await fetch(url, { signal: AbortSignal.timeout(15_000), headers: { "user-agent": "duou-news/1.0" } });
  if (!res.ok) throw new Error(`${url}: ${res.status}`);
  return parseFeed(await res.text(), new URL(url).hostname.replace(/^(www|feeds)\./, ""));
}

interface Candidate {
  userId: string;
  topic: string;
  itemId: string;
  title: string;
  summary: string;
}

/** Haiku reads the embedding shortlist and keeps only real matches. */
async function confirm(client: Anthropic, pairs: Candidate[]) {
  if (!pairs.length) return [];
  const list = pairs.map((p, i) => `${i}. Topic: ${p.topic}\n   Article: ${p.title}. ${p.summary.slice(0, 200)}`).join("\n");
  const res = await client.messages.create({
    model: "claude-haiku-5-5",
    max_tokens: 2048,
    thinking: { type: "disabled" },
    output_config: {
      effort: "low",
      format: {
        type: "json_schema",
        schema: {
          type: "object",
          properties: {
            matches: {
              type: "array",
              items: {
                type: "object",
                properties: { n: { type: "integer" }, reason: { type: "string" } },
                required: ["n", "reason"],
                additionalProperties: false,
              },
            },
          },
          required: ["matches"],
          additionalProperties: false,
        },
      },
    },
    system:
      "You filter a news feed for one person. Keep an article only if it is clearly about the topic they follow, not merely the same field. reason: under 12 words, why it fits.",
    messages: [{ role: "user", content: list }],
  });
  const text = res.content.find((b) => b.type === "text")?.text ?? "{}";
  const picked = (JSON.parse(text) as { matches?: { n: number; reason: string }[] }).matches ?? [];
  return picked.flatMap(({ n, reason }) => (pairs[n] ? [{ ...pairs[n], reason }] : []));
}

// MiniLM scored a real hit ("Claude Opus 5.5" vs "new AI model releases") at 0.24 and a miss (MacBook) at 0.25: keep it loose, Haiku decides.
const SHORTLIST = 0.18;
const PER_TOPIC = 8;
/** Best candidates per topic among these items, by cosine of their embeddings. */
export function shortlist(items: { id: string; title: string; summary: string; vec: number[] }[], interests: { userId: string; topic: string; vec: number[] }[]) {
  return interests.flatMap((t) =>
    items
      .map((i) => ({ i, score: cosine(i.vec, t.vec) }))
      .filter((x) => x.score >= SHORTLIST)
      .sort((a, b) => b.score - a.score)
      .slice(0, PER_TOPIC)
      .map(({ i }) => ({ userId: t.userId, topic: t.topic, itemId: i.id, title: i.title, summary: i.summary })),
  );
}

/** Saves confirmed matches and tells each person about theirs (one notification per person per pass). */
async function record(found: Awaited<ReturnType<typeof confirm>>) {
  const fresh: typeof found = [];
  for (const m of found) {
    const [row] = await sql()`insert into news_matches (user_id, item_id, topic, reason)
      values (${m.userId}, ${m.itemId}, ${m.topic}, ${m.reason}) on conflict do nothing returning 1`;
    if (row) fresh.push(m);
  }
  for (const userId of new Set(fresh.map((m) => m.userId))) {
    const mine = fresh.filter((m) => m.userId === userId);
    const more = mine.length > 1 ? ` (+${mine.length - 1} more)` : "";
    void notify(userId, mine[0]!.title, `${mine[0]!.reason}${more}`, { kind: "news" });
  }
}

/** One polling pass: read every feed anyone uses, store new items, match them against everyone's topics. */
export async function poll(client: Anthropic) {
  const extra = (await sql()<{ url: string }[]>`select distinct url from feeds`).map((f) => f.url);
  const fresh: (FeedItem & { vec: number[] })[] = [];
  for (const url of new Set([...DEFAULT_FEEDS, ...extra])) {
    try {
      const items = await fetchFeed(url);
      if (!items.length) continue;
      const known = new Set(
        (await sql()<{ id: string }[]>`select id from news_items where id in ${sql()(items.map((i) => i.id))}`).map((r) => r.id),
      );
      const [{ primed }] = await sql()<{ primed: boolean }[]>`select exists (select 1 from news_items where feed = ${url}) as primed`;
      const added = items.filter((i) => !known.has(i.id));
      if (!added.length) continue;
      const vecs = await embed(added.map((i) => `${i.title}. ${i.summary}`));
      for (const [n, i] of added.entries()) {
        await sql()`insert into news_items (id, feed, title, link, summary, source, published, embedding)
          values (${i.id}, ${url}, ${i.title}, ${i.link}, ${i.summary}, ${i.source}, ${i.published}, ${vecs[n]!})
          on conflict do nothing`;
      }
      // A feed's first read is its backlog, not news.
      if (primed) fresh.push(...added.map((i, n) => ({ ...i, vec: vecs[n]! })));
    } catch (e) {
      console.warn("[news]", e instanceof Error ? e.message : e);
    }
  }
  if (!fresh.length) return;
  const interests = await sql()<{ user_id: string; topic: string; embedding: number[] }[]>`select user_id, topic, embedding from interests`;
  const pairs = shortlist(fresh, interests.map((t) => ({ userId: t.user_id, topic: t.topic, vec: t.embedding })));
  await record(await confirm(client, pairs));
  console.log(`[news] ${fresh.length} new items, ${pairs.length} shortlisted`);
}

/** Follow a topic: saved with its embedding, then the last two days of items are searched right away. */
export async function follow(client: Anthropic, userId: string, topic: string, feeds: string[] = []) {
  for (const url of feeds.filter((f) => /^https?:\/\/\S+$/.test(f)).slice(0, 10)) {
    await sql()`insert into feeds (user_id, url) values (${userId}, ${url}) on conflict do nothing`;
  }
  const [vec] = await embed([topic]);
  await sql()`insert into interests (user_id, topic, embedding) values (${userId}, ${topic}, ${vec!}) on conflict do nothing`;
  // shortcut: compares in Node (a few hundred items x 384 floats); move to pgvector if items run into the tens of thousands.
  const recent = await sql()<{ id: string; title: string; summary: string; embedding: number[] }[]>`
    select id, title, summary, embedding from news_items where created_at > now() - interval '48 hours'`;
  const pairs = shortlist(recent.map((r) => ({ ...r, vec: r.embedding })), [{ userId, topic, vec: vec! }]);
  await record(await confirm(client, pairs));
}

export async function unfollow(userId: string, topic: string) {
  await sql()`delete from interests where user_id = ${userId} and lower(topic) = lower(${topic})`;
}

export async function news(userId: string) {
  const [matches, topics] = await Promise.all([
    sql()<{ title: string; link: string; source: string; topic: string; reason: string; at: string }[]>`
      select i.title, i.link, i.source, m.topic, m.reason, m.created_at::text as at
      from news_matches m join news_items i on i.id = m.item_id
      where m.user_id = ${userId} order by m.created_at desc limit 40`,
    sql()<{ topic: string }[]>`select topic from interests where user_id = ${userId} order by created_at`,
  ]);
  return { topics: topics.map((t) => t.topic), matches: [...matches] };
}

export function startPolling(client: Anthropic, everyMs = 20 * 60_000) {
  const run = () => poll(client).catch((e) => console.warn("[news] poll failed", e));
  void run();
  return setInterval(run, everyMs);
}
