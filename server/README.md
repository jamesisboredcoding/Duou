# Duou server

The app talks to this; this talks to Claude through the Messages API in its own tool loop. Commands run in a
sandbox container next to the database, one Linux user per account.

```
phone ──HTTP/SSE──▶ server (this) ──▶ Claude (Messages API) ──▶ bash in the sandbox container, web search, Duou's own tools
                         └──▶ Postgres (accounts, memory, chats)
```

## Run it

```sh
cp .env.example .env              # then fill it in: API key, a database password, your email
docker compose up -d --build      # server (http://127.0.0.1:8787), Postgres 17 and the sandbox
docker compose logs -f server     # watch it
```

For My Claude, log in once inside the server container (the login is kept in the `duou-claude` volume):
`docker compose exec server bin/claude-login auth login`.

Forgot a password? Set a new one for any account with `docker compose exec server bin/set-password you@example.com`.
It asks for the password twice and signs that account out on its phones.

The server container gets the host's Docker socket so it can `docker exec` into the sandbox: treat it like root on
this machine. To work on the server outside Docker instead: `docker compose up -d db sandbox`, then `npm install`
and `npm start` (set `DATABASE_URL` to `127.0.0.1:5433` as in `.env.example`).

Then from `app/`: `./dev.sh` (or `./dev.sh apk` + `./dev.sh attach`), and make your account in the app with
`DUOU_OWNER_EMAIL`. Only that email and `DUOU_ALLOWED_EMAILS` can sign up. Passwords are scrypt-hashed; sign-ins
are random tokens stored hashed, kept in the phone's keystore. Five wrong passwords lock an email for 15 minutes.

Each account has its own memory, chats, reminders, feeds and devices; deleting an account (Settings in the app)
removes all of it, including its sandbox home directory once you remove the Linux user (`docker exec duou-sandbox userdel -r u<id>`).

## The sandbox

`sandbox/Dockerfile`: Debian with bash, curl, jq, git, python3 and node, full internet access. The server runs each
command with `docker exec` as that account's own Linux user, in a private home directory that persists between
chats (volume `duou-homes`). The container has its own network, so it can't reach Postgres, the server, or other
ports on this machine, has no host folders mounted, and is limited to 2 CPUs, 2 GB and 512 processes.

When a command is hard to undo or reaches other people, Claude marks it, and it waits for your OK on the phone (a
card in the chat, on Home, or a notification); no answer in 5 minutes means no.

## Brains (Settings → Brain)

- **Claude** (default): the Messages API with `ANTHROPIC_API_KEY`.
- **My Claude** (owner only): your own Claude subscription. Each turn runs the real Claude Code CLI (`claude -p`, via
  `claude-headless`) logged in on this machine: install it and run `claude auth login` as the user the server runs as.
  Duou's tools reach it as an MCP server at `/mcp/<per-turn token>` on this port; Claude Code's own Bash and file
  tools are off, so commands still run in the sandbox. Turns with photos or files use the API key. Other accounts
  never use it: a personal subscription is for its owner.
- **GPT**: set `OPENAI_API_KEY` and `OPENAI_MODEL`.

Email accounts live in `mail_accounts` (app passwords sealed like secrets). The watcher (`src/mail.ts`) checks every
account every 5 minutes: bulk mail (`List-Unsubscribe`, `List-Id`, `Precedence: bulk`) and muted senders are dropped
without a model unless the subject sounds critical; the rest is triaged by the "Email and private content" job in
Settings → Advanced, and important mail is notified and goes into the Home brief. GPT chats only get the email tool
when that job is set to GPT.

No model, Claude or GPT, sees the phone's coordinates: it writes `&location&`, `&location.lat&` or `&location.lon&` in
tool calls, the server fills them in, and scrubs them back out of tool results (`src/vault.ts`; nested secrets like
`&billing.visa.number&` and `&passwords.tamo.password&` work the same way: they come from Settings → Billing and
Passwords, sealed in the `secrets` table with `DUOU_SECRET_KEY` (`src/secrets.ts`). Answers only get the location
filled in, so a secret never lands in a saved answer; the data export lists secret names, never values).

A chat stays on the model family it started with. The small background jobs (picking Sonnet or Opus, the Home brief,
the news filter) run on Haiku unless the owner moves them to GPT in Settings → Advanced (`OPENAI_SMALL_MODEL`, or
`OPENAI_MODEL` if unset). That choice is server-wide: the server's keys pay for everyone's jobs.

A PC app that doubles as a worker for your own files is planned; until then everything runs here.

## Models

New chats run on Sonnet 5.5. A quick Haiku check on the first message moves really complicated ones to Opus 5.5
for the whole chat. Haiku also filters the news feed and writes the Home brief. Each chat's full conversation is
kept in Postgres; past 200k tokens, older context is compacted (summarized by the API) so long chats stay cheap.

## News for you

Say "keep me posted on new AI model releases" and Duou follows that topic. Every 20 minutes the server reads the
feeds in `src/news.ts` (plus any you add in chat), embeds new headlines on this machine (a 25 MB model, downloaded on
first use, no key), shortlists close ones and asks Haiku which really match. Matches show on Home under
"From your feeds".

## Notifications (free, Firebase Cloud Messaging)

1. console.firebase.google.com: create a project, add an Android app with package `dev.duou.duou`, download
   `google-services.json` into `app/android/app/`.
2. Project settings > Service accounts > Generate new private key: save it as `server/firebase-service-account.json`.
3. Restart the server, rebuild the APK. The app asks for notification permission on launch.

You get one when a news topic matches, when Duou needs your OK while the app is closed, and when a task finishes
after you left the chat.

## Away from the USB cable (Cloudflare Tunnel)

`cloudflared tunnel --url http://localhost:8787` (or a named tunnel on your domain), then build the app with
`DUOU_API=https://your-tunnel-url ./dev.sh apk`. The account sign-in is what guards it: keep the allowlist short.
Postgres itself stays on localhost and is never exposed.

## Moving to another machine

`./export.sh` packs the database, every account's sandbox home, `.env` and the Firebase key into a
`duou-backup-<date>` folder. Copy it over privately (it holds your keys), clone the repo there, then
`./import.sh path/to/duou-backup-<date>` in `server/`. Sign My Claude in again afterwards.

## Knobs

- `src/agent.ts`: system prompt, models, tools, the answer format, prices for the spending cap.
- `sandbox/Dockerfile`: what's installed in the sandbox (`docker compose up -d --build` after changing it).
- `DUOU_SESSION_BUDGET_CENTS` (default `200`): spend cap per chat, estimated from token usage.

`npm run check` typechecks, `npm test` runs the tests.
