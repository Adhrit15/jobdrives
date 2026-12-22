# Hosting: can the free plan go public, and what to buy when it can't

Short answer: **yes, the free set-up handles about 100 people an hour.** The site will feel slow only to the first visitor after a quiet spell, and the database fills up after about 2,000 CVs. When either starts to matter, the next step costs about **$7 a month**.

Prices and limits change. Check them on each provider's pricing page before you buy. The figures below are from December 2026.

## What runs where

| Piece | Service | Plan | What it does |
|---|---|---|---|
| Web app + API | Render web service, Docker | Free | One server sends the website and answers the app (Spring Boot plus the Flutter web build) |
| Database | Neon PostgreSQL | Free | Accounts, drives, enrolments, notifications, audit log, and the CV files (D-68) |
| CV copies | Each company's own Google Drive | Free (the company's own storage) | A copy of every applicant's CV (D-76) |
| Email codes | Any SMTP service (e.g. Brevo) | Free tier | Confirming email addresses and password resets |
| Product page | GitHub Pages | Free | https://adhrit15.github.io/jobdrives/ |

## Is 100 people an hour fine?

100 people an hour is less than two a minute. Even if each person clicks around for ten minutes, there are rarely more than about 20 at once. Most requests are small database reads that take a few milliseconds. The live roster uses one WebSocket per open recruiter screen. Enrolment is safe under heavy load: a test enrols 150 people at the same moment against 100 seats, and exactly 100 get in.

| Limit on the free plan | What you'll notice | When it matters |
|---|---|---|
| **The server sleeps** after 15 minutes with no visitors | The first visitor after a quiet spell waits about a minute while it wakes up | From day one, if traffic is patchy. A drive morning with steady traffic is fine |
| **Small server** (512 MB memory, a fraction of one CPU) | A busy minute is slower; reading a large CV takes a few seconds | Hundreds of people at the same minute, e.g. right after a big WhatsApp blast |
| **Free hours:** Render gives each account a monthly allowance of free running hours | One always-awake free service fits in it; a second one doesn't | Turn off or delete the old `jobdrives-demo` service |
| **Database storage:** Neon free has about 0.5 GB | New CV uploads fail when it's full | About 2,000 CVs at a typical 200 KB each |
| **Email:** free SMTP tiers allow about 300 emails a day | Codes stop arriving for the rest of the day | Over about 300 sign-ups or resets a day |

## Upgrades, cheapest first

1. **Stop the sleeping: Render Starter, about $7 a month.** In Render, open the service, go to **Settings → Instance type**, and choose **Starter**. Nothing else changes. This is the most useful upgrade for a public site.
2. **Room for CVs: Google Drive, 15 GB free.** Connect a dedicated Google account under **Admin → Storage** ([deploy-render.md](deploy-render.md), step 4). CV files, including existing ones, move there and only their text stays in the database (D-82). **Or Cloudflare R2, free up to 10 GB**, best chosen before there are any CVs, because existing files don't move to it. The code already supports S3-compatible storage (D-28). Create an R2 bucket and an API token, then set these values in Render: `STORAGE_TYPE=S3`, `S3_ENDPOINT`, `S3_REGION=auto`, `S3_BUCKET`, `S3_ACCESS_KEY`, `S3_SECRET_KEY`. CVs uploaded after that go to R2; R2 doesn't charge for downloads. Alternatively, move the database to Neon's paid plan (usage-based, a few dollars a month at this size).
3. **Your own address: free.** Use something like `jobdrives.mybitsolutions.com`. In Render, go to **Settings → Custom domains** and add it. At the company's domain provider, add the `CNAME` record Render shows you. Render adds HTTPS by itself. Then update `PUBLIC_URL` and `CORS_ALLOWED_ORIGIN_PATTERNS`, and add the new address to the Google OAuth client.
4. **More email: Brevo's paid plan, or the company's own mailbox.** Any provider that gives SMTP details works.
5. **Much more traffic** (thousands of people at once): a bigger Render instance (Standard, about $25 a month) and Neon's paid plan. The app has no single-server state except the live-update broker (D-23), so running two servers needs a shared broker first. That's the first thing to change past that size.

## A cheaper always-on alternative, with more work

A small virtual server can run the same Docker image plus PostgreSQL for about €4–5 a month (Hetzner, or Oracle Cloud's always-free ARM server). It never sleeps and has more storage. The cost is upkeep: someone has to apply security updates, keep backups, set up HTTPS and restart things after a failure. Render and Neon do all of that for you. Keep Render plus Neon until the monthly bill is real money.

## Backups

Neon keeps a short history on the free plan, so you can restore the database to a moment in the last day. Before a big event, or once a week, make a full copy with `pg_dump` and the connection string, and keep it somewhere private. Paid Neon plans keep a longer history.
