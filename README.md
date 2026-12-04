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

## Try it now

- **Web, for everyone:** https://jobdrives-demo.onrender.com. It's on a free plan, so the first visit after a quiet spell takes about a minute.
- **Android app:** [JobDrives-arm64.apk](https://github.com/Adhrit15/jobdrives/releases/download/demo-v1/JobDrives-arm64.apk). For older phones, use [JobDrives-armv7.apk](https://github.com/Adhrit15/jobdrives/releases/download/demo-v1/JobDrives-armv7.apk).
- **Accounts:** see the table below. The sign-in screens list them too.

## Put it online for anyone to try (free)

Everything else in this file runs on your PC, so only you can use it. To give other people one public link, deploy the demo to Render's free plan. [docs/deploy-render.md](docs/deploy-render.md) walks through it: push to GitHub, then **New → Blueprint** on Render. The public demo has:
- **A single address.** The web app and the API come from one server.
- **Codes on screen.** Sign-in codes appear on the screen, so testers don't need real SMS or email.
- **Ready-made accounts:**

| Who | Sign in with | Password or code |
|---|---|---|
| Job seeker | `seeker@demo.example`, or any email or mobile number | Shown on screen |
| Recruiter | `recruiter@demo.example` (staff sign-in) | `Demo-Recruiter-2026` |
| Admin | `admin@demo.example` (staff sign-in) | `Demo-Admin-2026` |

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

## Use it on your phone (same Wi-Fi)

Your phone opens the app in its browser, served from your PC.

1. **Find your PC's Wi-Fi address.** Run `ipconfig` and look for the "Wi-Fi" IPv4 address, for example `192.168.1.8`.

2. **Build the web app** so it calls the backend at that address:
   ```powershell
   cd mobile; flutter build web --dart-define=API_BASE_URL=http://192.168.1.8:8080
   ```

3. **Start the backend** (Git Bash). It must allow the phone's origin, and CV links must use the PC's address:
   ```bash
   cd backend && set -a && . ../infra/.env && set +a &&    CORS_ALLOWED_ORIGIN_PATTERNS='http://localhost:[*],http://127.0.0.1:[*],http://192.168.*.*:[*]'    S3_ENDPOINT=http://192.168.1.8:8333 ./gradlew bootRun
   ```

4. **Serve the app:**
   ```powershell
   python -m http.server 5000 --directory mobile/build/web
   ```

5. **Open it on the phone.** Go to `http://192.168.1.8:5000`. If Windows Firewall asks whether to allow Java and Python on private networks, click **Allow**.

**Sign-in codes on the phone**
- **Email:** the code goes to Mailpit. Open `http://192.168.1.8:8025` in another phone tab, or on the PC.
- **Mobile number:** no SMS is sent yet (no SMS provider; see D-17). The code is printed in the backend's window, on a line like `DEV OTP for +91******3210: 123456`.
- Codes expire after 5 minutes.

**Installing the Android app (APK).** Build it on the PC, with your PC's Wi-Fi address in place of 192.168.1.8:

```powershell
cd mobile; $env:JOBDRIVE_ALLOW_HTTP="true"; flutter build apk --release --split-per-abi --dart-define=API_BASE_URL=http://192.168.1.8:8080
```

Copy `mobile/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` to the phone (USB, Google Drive, or email to yourself), open it, and allow "Install unknown apps" for the app you opened it from when Android asks. Almost every phone from the last six years is arm64; for an old phone use `app-armeabi-v7a-release.apk`. The phone must be on the same Wi-Fi as the PC, with the backend running. `JOBDRIVE_ALLOW_HTTP` is only for this local test (D-67).

## Where the credentials are

| Who | How they sign in | Where the details are |
|---|---|---|
| Admin | Staff sign-in, email and password | `BOOTSTRAP_ADMIN_EMAIL` and `BOOTSTRAP_ADMIN_PASSWORD` in `infra/.env` (your file, never committed) |
| Demo recruiter | Staff sign-in | `recruiter@demo.example` / `Demo-Recruiter-2026` (from `infra/demo-seed.sql`, local demo only) |
| New recruiters | Staff sign-in | The admin creates them. The temporary password is shown **once** on screen, and they must change it at first sign-in |
| Candidates | Mobile number or email, then a 6-digit code | No password. Email codes are in Mailpit (port 8025). Phone codes are in the backend log |
| Demo candidates | Email code | `rahul@demo.example`, `sneha@demo.example`, `arjun@demo.example` |
| Database, S3, JWT secrets | — | `infra/.env` |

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
