# Duou server

The app talks to this; this talks to Claude through Managed Agents. Each chat is one agent session that runs on
**your PC** when the PC worker is connected, otherwise in **Anthropic's cloud sandbox**.

```
phone ──HTTP/SSE──▶ server (this) ──▶ Managed Agents session ──▶ tools run on your PC (worker) or in the cloud sandbox
```

## Run it

```sh
npm install
cp .env.example .env      # then fill it in: API key, a database password, your email
docker compose up -d      # Postgres 17, only on 127.0.0.1:5433; tables are created on server start
npm run setup             # creates the agent + both environments, writes .duou.json (re-run after editing src/agent.ts)
npm start                 # http://127.0.0.1:8787
```

Then from `app/`: `./dev.sh` (or `./dev.sh apk` + `./dev.sh attach`), and make your account in the app with
`DUOU_OWNER_EMAIL`. Only that email and `DUOU_ALLOWED_EMAILS` can sign up. Passwords are scrypt-hashed; sign-ins
are random tokens stored hashed, kept in the phone's keystore. Five wrong passwords lock an email for 15 minutes.

Each account has its own memory, chats, reminders, feeds and devices; deleting an account (Settings in the app)
removes all of it. Managed Agents sessions stay in the Claude Console until you delete them there.

## Let Duou use your PC

In the Console, open the `duou-pc` environment (Managed Agents > Environments), click **Generate environment key**, then:

```sh
ANTHROPIC_ENVIRONMENT_KEY=sk-ant-oat01-... npm run pc
```

New chats start on the PC while this runs. File tools stay inside `~/Duou`; **bash runs as you, anywhere**.
Risky calls pause and show a "Needs your OK" card on the phone; no answer in 5 minutes means no.

## Models

New chats run on Sonnet 5.5. A quick Haiku check on the first message moves really complicated ones to Opus 5.5
for the whole chat. Haiku also filters the news feed.

## News for you

Say "keep me posted on new AI model releases" and Duou follows that topic. Every 20 minutes the server reads the
feeds in `src/news.ts` (plus any you add in chat), embeds new headlines on this machine (a 25 MB model, downloaded on
first use, no key), shortlists close ones and asks Haiku which really match. Matches show on Home under
"From your feeds". State lives in `.duou-news.json`.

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

## Knobs

- `src/agent.ts`: system prompt, model and effort, tools, the answer format, the cloud sandbox's allowed sites.
- `DUOU_CLOUD_NETWORK=unrestricted npm run setup`: gives the cloud sandbox the whole internet instead of the allow-list.
- `DUOU_WEB_TOOLS=1 npm run setup`: turns on the web search and page-reading tools (off by default).
- `DUOU_SESSION_BUDGET_CENTS` (default `200`): hard spend cap per chat.

`npm run check` typechecks, `npm test` runs the tests.
