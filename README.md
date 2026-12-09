<p align="center">
  <img src="docs/header.png" alt="Duou: notices things, so you don't have to.">
</p>

<p align="center"><b>A personal assistant that gets real things done.</b></p>

<p align="center"><i>Duou</i>, said <code>ˈdjuːəʊ uː</code></p>

---

Most assistants talk; Duou does the task. It works in its own Linux sandbox with internet access, and answers
with just what you need: a timeline, a table, a reminder, a button for the next step.

You run it yourself: one `docker compose up` on your own machine, and an Android app that connects to it.

## What it does

- **Real tasks.** Bash in a sandbox (curl, Python, Node, jq and more), web search and page reading. Each account
  gets its own Linux user and a home folder that persists between chats.
- **Answers you can act on.** Not a wall of text: a headline, then cards for steps, places, tables, numbers,
  reminders, sources, and one-tap follow-ups.
- **Asks before it acts.** Anything hard to undo or that reaches other people (sending, paying, booking,
  posting, deleting) follows your rules in Settings. When the rule is "ask first", you approve on your phone, in
  the chat, on Home or from a notification. No answer in 5 minutes counts as no.
- **Your phone, too.** On Android it can open apps, set, turn off and show alarms and timers, and text your contacts
  ("tell Mom I'll do the dishes"), with your OK first.
- **Your email.** Connect several accounts (Gmail, iCloud, Yahoo or any IMAP server) with app passwords. Duou
  checks for new mail every 5 minutes, skips newsletters and senders you muted unless the subject sounds critical,
  and tells you only about what needs you. In chat it searches, reads, drafts and, with your OK, sends.
- **A Home screen that thinks.** Instead of a list of chats, a few sentences about what actually needs you: replies
  you owe, deadlines, upcoming reminders, news you asked for. Each one comes with a button for the next step.
- **Memory, in three kinds.** Facts about you it keeps for good, recent topics so it can pick up where you left
  off, and **know-how**: its own notes on how it got things done (a site's login, an API's quirks), so the second
  time is quick. You can see, keep and delete what it remembers about you in Settings.
- **News you follow.** "Keep me posted on new AI model releases" and it watches feeds every 20 minutes. Headlines
  are shortlisted with a small embedding model on your own machine, and a model confirms the real matches.
- **Reminders and notifications** through Firebase Cloud Messaging (free).

## Pick your model

In Settings → Brain, each account picks what runs its chats:

| Brain | What it uses | Notes |
|---|---|---|
| **Claude** (default) | The Anthropic API with the server's key | Sonnet for most chats, Opus for really complicated ones, chosen per chat |
| **My Claude** | The owner's own Claude subscription, through the official Claude Code CLI | Owner only. Shows your session and weekly usage in Settings |
| **GPT** | The OpenAI API | |

No model sees your location: it writes placeholders like `&location&`, and the server fills them in and scrubs them
back out of what it reads.

The small background jobs (picking the model for a new chat, writing the Home brief, filtering news) can each run
on Claude or GPT, chosen by the owner in Settings → Advanced.

## How it works

```
 Android app ──HTTPS / SSE──▶ Duou server ──▶ Claude (API or Claude Code) or GPT
 (Flutter)                       │   ▲
                                 │   └── tool calls: bash, phone, reminders, news, memory, know-how
                                 ├──▶ sandbox container: one Linux user per account, own network
                                 └──▶ Postgres: accounts, chats, memory, reminders, news
```

The server runs its own tool loop: the model asks for a tool, the server runs it (in the sandbox, on your phone,
or in the database) and sends back the result, until the model calls `show_answer`. A task keeps running if you
close the app: when it finishes, you get a notification.

## Quick start

You need Docker, the Flutter SDK, an Android phone, and an [Anthropic API key](https://console.anthropic.com/).

```sh
git clone <this repo> duou && cd duou/server
cp .env.example .env              # your API key, a database password, your email
docker compose up -d --build      # the server, Postgres and the sandbox
```

Then, with the phone plugged in over USB:

```sh
cd ../app
./dev.sh apk                      # builds a release APK and copies it to the phone's Download folder
```

Install it on the phone, open Duou and create your account with the email you put in `DUOU_OWNER_EMAIL`.

- **Away from home:** put the server behind a [Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/)
  pointing at `localhost:8787`, and build with `DUOU_API=https://duou.yourdomain.com ./dev.sh apk`.
- **My Claude:** log in once inside the server container with `docker compose exec server bin/claude-login auth login`.
- **Notifications:** see [server/README.md](server/README.md#notifications-free-firebase-cloud-messaging).

## Configuration

Everything lives in `server/.env`:

| Variable | Required | What it does |
|---|---|---|
| `ANTHROPIC_API_KEY` | yes | Claude for chats and background jobs |
| `POSTGRES_PASSWORD` | yes | The database password (also inside `DATABASE_URL`) |
| `DUOU_OWNER_EMAIL` | yes | Your account: the only one that can use My Claude and Settings → Advanced |
| `DUOU_SECRET_KEY` | yes | Encrypts saved cards and passwords. Make one with `openssl rand -base64 32`; lose it and they can't be read |
| `DUOU_ALLOWED_EMAILS` | no | Others who may sign up, comma-separated. Empty means just you |
| `OPENAI_API_KEY`, `OPENAI_MODEL` | no | Turns on GPT |
| `OPENAI_SMALL_MODEL` | no | A cheaper GPT model for the background jobs |
| `OPENAI_PRICES` | no | GPT prices for the spending cap, as `input,output,cached` US cents per million tokens |
| `DUOU_SESSION_BUDGET_CENTS` | no | Spending cap per chat, default 200 (2 USD) |
| `TZ` | no | Time zone for the times the server shows, like `Europe/Vilnius` |

## Privacy and security

- **It's your server.** Your chats, memory and accounts live in your own Postgres. Nothing goes anywhere else
  except the model calls themselves.
- **The sandbox is walled off.** It has internet access but its own network: it can't reach the server, the
  database or anything else on your machine, and no host folders are mounted into it. It's capped at 2 CPUs, 2 GB
  of memory and 512 processes.
- **Accounts:** sign-up is limited to an email allowlist. Passwords are hashed with scrypt, sign-ins are random
  tokens stored only as hashes, and five wrong passwords lock an email for 15 minutes.
- **Cards and passwords** are saved in Settings → Billing and Passwords, encrypted in the database (AES-256-GCM).
  No model ever sees them: it writes placeholders like `&passwords.tamo.password&`, and the server fills them in
  only inside the tool that uses them, then scrubs them out of what comes back and out of the steps shown in chat.
- **Your data is yours:** export everything or delete your account (and all its data) in Settings.
- **One thing to know:** the server container gets the host's Docker socket so it can run commands in the sandbox,
  which makes it as powerful as root on that machine. The sandbox itself gets no such access.

## Project layout

```
app/        Flutter app (Android; iOS is untested, and phone actions are Android only)
  lib/        screens, the mascot, answer blocks, the API client
  dev.sh      run, hot reload, or build an APK
server/     Node.js + TypeScript, no framework
  src/        tool loop (chat.ts), tools and prompt (agent.ts), brains (cli.ts, openai.ts),
              placeholders (vault.ts), news, Home brief, reminders, push
  sandbox/    the sandbox image
  schema.sql  tables, created on start
docs/       images for this README
```

More about running and tuning the server: [server/README.md](server/README.md).

## Development

```sh
cd server && npm install && npm run check && npm test
cd app && flutter analyze && flutter test
./dev.sh              # flutter run with hot reload on every save
./dev.sh apk debug    # for phones that block USB installs: install by hand, then ./dev.sh attach
```

## Roadmap

- A PC app that signs in to the same account and works with files on your computer
- Photos and files in My Claude chats
- Phone actions on iOS

## Status

Early, and built for one person and a few friends. Expect rough edges.

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md). Use it, run it, change it and share it for any noncommercial purpose:
yourself, friends, family, research, schools and nonprofits. You can't sell it or use it for a business without
permission, and copies and changed versions have to keep the `Required Notice:` line naming the author. Want to use
it commercially? Open an issue and ask.
