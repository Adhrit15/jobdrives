# Job Drive Portal

Mobile-first portal where recruiters post walk-in job drives with a hard enrollment cap and candidates pre-enroll, so the recruiter knows exactly who is coming.

| Folder | What |
|---|---|
| `backend/` | Spring Boot 4.2, Java 21, PostgreSQL, Flyway |
| `mobile/` | Flutter app: Android for seekers, web for recruiters and admins |
| `infra/` | Docker Compose for Postgres, S3 storage (SeaweedFS) and Mailpit; `.env.example` |
| `docs/` | Architecture, scoring formula, API, decisions (`assumptions.md`) |

## Prerequisites
JDK 21, Docker Desktop, Flutter stable (3.50 or later).

## Run it on your PC (about 10 minutes)

1. **Start the services.** Postgres, S3 storage and the mail catcher run in Docker. Docker Desktop must be running.

   ```powershell
   copy infra\.env.example infra\.env
   ```
   Open `infra\.env` and fill in `JWT_SECRET`, `OTP_PEPPER` and `BOOTSTRAP_ADMIN_PASSWORD`. Use long random strings, for example from `openssl rand -base64 48`. Then start the containers:
   ```powershell
   docker compose -f infra/docker-compose.yml --env-file infra/.env up -d
   ```

2. **Start the backend.** Run this from Git Bash, so the `.env` values are exported:
   ```bash
   cd backend && set -a && . ../infra/.env && set +a && ./gradlew bootRun
   ```
   Check it at http://localhost:8080/actuator/health, which should answer `{"status":"UP"}`.

3. **Start the app.** Run it in Chrome; this is the recruiter and admin web app, and it also works for seekers:
   ```powershell
   cd mobile; flutter run -d chrome --web-port 5000 --dart-define=API_BASE_URL=http://localhost:8080
   ```
   For the Android app on an emulator, use `--dart-define=API_BASE_URL=http://10.0.2.2:8080` instead.

4. **Try the whole flow.**
   - **Admin.** Sign in under *Staff sign-in* with `BOOTSTRAP_ADMIN_EMAIL` and `BOOTSTRAP_ADMIN_PASSWORD`. Add a company, then a recruiter. The recruiter's temporary password is shown once.
   - **Recruiter.** Sign in in a second browser profile or an incognito window, and change the password. Then use **New drive**: two roles, a cap, eligibility and FAQs, then **Save and publish**.
   - **Seeker.** Sign in in a third window with any email address. The code arrives in Mailpit at http://localhost:8025; SMS codes are printed in the backend log. Fill in the profile, upload a PDF CV, open the drive, see your match, and enroll.
   - **Watch it live.** The recruiter's roster shows the new enrollment within a second, with no refresh. From there the recruiter can try Approve (for a drive set to "I approve each"), Announce, and Message.

**Quick demo data.** To skip the admin steps, load the demo company, the demo recruiter and two open drives. The backend must have started at least once. In PowerShell:
```powershell
Get-Content infra\demo-seed.sql | docker compose -f infra/docker-compose.yml exec -T postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
```
Then sign in under *Staff sign-in* as `recruiter@demo.example` with the password `Demo-Recruiter-2026`. This is a local demo password only. Screenshots of the running app are in `docs/screenshots/`.

Local consoles: Mailpit http://localhost:8025 · S3 http://localhost:8333

To stop everything: Ctrl+C in the backend and Flutter windows, then:
```powershell
docker compose -f infra/docker-compose.yml down
```
Add `-v` to that command to also delete the data.

## Tests

```powershell
cd backend; .\gradlew.bat test     # needs Docker running (Testcontainers)
```

```powershell
cd mobile; flutter test
```

## Status

All Phase 1 and Phase 2 steps are built and tested. Phase 3 is designed in `docs/phase3.md`.

**Built**
- **1.1 to 1.3:** sign-in, admin, and seeker profile.
- **1.4:** CV upload and skill tags.
- **1.5 and 1.6:** drives, eligibility and the profile match.
- **1.7:** enrollment with the hard cap, proven by a test of 150 concurrent enrollments against a cap of 100.
- **1.8:** the live recruiter view, under 2 seconds.
- **Phase 2:**
  - manual approval and the waitlist;
  - reconfirmation;
  - recruiter score override and shortlist;
  - announcements and per-enrollment threads;
  - in-app and push notifications.

**More documentation**
- API: `docs/api.md`.
- Scoring: `docs/scoring.md`.
- Decisions: `docs/assumptions.md`.

Push notifications are printed to the backend log by default (`PUSH_SENDER=LOG`). Set `PUSH_SENDER=FCM` and `FCM_SERVICE_ACCOUNT_FILE` to send real ones through Firebase.
