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

## Run locally

```powershell
copy infra\.env.example infra\.env      # then fill in JWT_SECRET, OTP_PEPPER, passwords
docker compose -f infra/docker-compose.yml --env-file infra/.env up -d
```

Backend (from Git Bash, so the `.env` values are exported):

```bash
cd backend && set -a && . ../infra/.env && set +a && ./gradlew bootRun
# http://localhost:8080/actuator/health  ->  {"status":"UP"}
```

Mobile:

```powershell
cd mobile; flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

Local consoles: Mailpit http://localhost:8025 · S3 http://localhost:8333

## Tests

```powershell
cd backend; .\gradlew.bat test     # needs Docker running (Testcontainers)
```

```powershell
cd mobile; flutter test
```

## Status
Phase 1: steps 1.0 (scaffold), 1.1 (authentication), 1.2 (admin: companies, recruiters, audit log) and 1.3 (seeker onboarding, profile, delete my account) are done. API: `docs/api.md`. Decisions: `docs/assumptions.md`.

Sign in locally: candidates enter any mobile number or email. With `OTP_EMAIL_SENDER=SMTP`, email codes appear in Mailpit (http://localhost:8025); SMS codes are printed in the backend log. Staff sign in with `BOOTSTRAP_ADMIN_EMAIL` / `BOOTSTRAP_ADMIN_PASSWORD` from `infra/.env`.
