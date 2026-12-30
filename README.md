# JobDrives

**Jobs and walk-in drives, one place.** A product of [BhaskyITSolutions](https://mybitsolutions.com/).

Companies post walk-in recruitment drives with a hard seat limit. Candidates see the drives they qualify for and how well they match. They book a seat and get an interview time slot and a token number, then see their result. Recruiters run the whole day from one screen: enrolment, slots, announcements, check-in, grading, shortlisting and results.

Companies can also post ordinary job openings: candidates apply with their CV and chat with the recruiter, who moves them forward or declines. Every applicant's CV is kept in the company's searchable CV bank, whichever way they applied.

- **Website:** https://jobdrives-sqj9.onrender.com
- **About the product, with a QR code:** https://adhrit15.github.io/jobdrives/
- **How it works, in plain English (PDF):** [docs/JobDrives-explained.pdf](docs/JobDrives-explained.pdf)
- **Android app (seekers, beta):** [JobDrives-arm64.apk](https://github.com/Adhrit15/jobdrives/releases/latest/download/JobDrives-arm64.apk)

## Who does what

| Who | How they join | What they can do |
|---|---|---|
| **Job seeker** | *Create account → Find a job*, with email and password or Google | Profile and CV, profile match per role, enrol or join the waitlist, interview slot, token, announcements, questions to the recruiter, result |
| **Recruiter** | *Create account → Hire for my company*, then **join** an approved company or **register** a new one | Job openings with applicants and chat; drives with roles, eligibility and FAQs; live roster; approve, shortlist and adjust scores; slots; announcements; check-in desk; rating, notes and outcome; publish results; CSV export; CV bank; share kit (flyer, QR code, link) |
| **Company admin** | The person who registered the company, or a recruiter made admin | Approve or decline colleagues who ask to join; manage the team; connect the company's Google Drive for a copy of every applicant's CV |
| **Platform admin** | Created at first start from the server's settings | Approve new companies; pause companies and recruiters; read the audit log |

Nobody can recruit for a company without that company's approval, and no company can post drives until the JobDrives team approves it.

## What's in the repository

| Folder | What |
|---|---|
| `backend/` | Spring Boot 4.2, Java 21, PostgreSQL, Flyway |
| `mobile/` | Flutter app: web for everyone, Android for seekers |
| `infra/` | Docker Compose for local Postgres, S3 storage (SeaweedFS) and Mailpit; `.env.example` |
| `docs/` | API, decisions (`assumptions.md`), scoring, deployment, hosting, the explainer PDF and the product page |

## Run it on your PC

You need JDK 21, Docker Desktop and Flutter stable (3.50 or later).

1. **Start the services.** Docker Desktop must be running.
   ```powershell
   copy infra\.env.example infra\.env
   ```
   Open `infra\.env` and fill in `JWT_SECRET`, `OTP_PEPPER`, `CONNECTOR_KEY` and `BOOTSTRAP_ADMIN_PASSWORD` with long random strings, for example from `openssl rand -base64 48`. Then:
   ```powershell
   docker compose -f infra/docker-compose.yml --env-file infra/.env up -d
   ```
2. **Start the backend** from Git Bash, so the `.env` values are exported:
   ```bash
   cd backend && set -a && . ../infra/.env && set +a && ./gradlew bootRun
   ```
   http://localhost:8080/actuator/health should answer `{"status":"UP"}`.
3. **Start the app** in Chrome:
   ```powershell
   cd mobile; flutter run -d chrome --web-port 5000 --dart-define=API_BASE_URL=http://localhost:8080
   ```
4. **Try it.** Sign in as the platform admin with `BOOTSTRAP_ADMIN_EMAIL` and `BOOTSTRAP_ADMIN_PASSWORD`. In a private window, create a recruiter account and ask to join the admin's company; approve it from **Company and team**. In a third window, create a job-seeker account. Codes sent by email arrive in Mailpit at http://localhost:8025.

To stop: Ctrl+C in the backend and Flutter windows, then `docker compose -f infra/docker-compose.yml down` (add `-v` to delete the data).

## Put it online

[docs/deploy-render.md](docs/deploy-render.md) is the step-by-step guide. It covers Render plus Neon (both free), Google sign-in and Google Drive, email codes, and a custom domain. [docs/hosting.md](docs/hosting.md) covers how much traffic the free plan takes and the cheapest upgrades.

## Where secrets live

None are in this repository. Locally they live in `infra/.env` (git-ignored); online, in the Render dashboard. The platform admin's email and password, the Google client secret and the database address are typed there by the owner and never committed.

## Tests

```powershell
cd backend; .\gradlew.bat test     # needs Docker running (Testcontainers)
```
```powershell
cd mobile; flutter test
```

## Documentation

- API: [docs/api.md](docs/api.md)
- Profile match formula: [docs/scoring.md](docs/scoring.md)
- Every design decision and assumption: [docs/assumptions.md](docs/assumptions.md)
- Plans for later: [docs/phase3.md](docs/phase3.md)

---
Built by [BhaskyITSolutions](https://mybitsolutions.com/).
