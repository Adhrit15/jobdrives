# Decisions and assumptions

Status: agreed on 2026-12-04. The product owner accepted the proposed defaults and asked for choices "a company like Wipro would make" where no default was given.
Each entry has an ID (D-nn) so code comments and later docs can point to it. Change an entry only by editing this file in a commit that says why.

## Scope and phases

- **D-01** Phase 1 is accepted on MVP acceptance criteria 1–5. Criteria 6 (manual approval) and 7 (announcements and query threads) are accepted at the end of Phase 2, where those features are built.
- **D-02** Multi-company platform from day one: one platform ADMIN creates companies and recruiter accounts. Company-level admins are Phase 3.
- **D-03** Seekers cannot withdraw in Phase 1. Withdrawal arrives with the waitlist in Phase 2, and a withdrawal from a cap-closed drive reopens it.

## Cap and enrollment

- **D-04** The enrollment cap is per drive. Role `openings` are informational: they help the recruiter and are shown to seekers, but no per-role cap is enforced.
- **D-05** A seeker holds at most one active enrollment (PENDING, CONFIRMED or WAITLISTED) per drive, for one role. This is enforced by a partial unique index.
- **D-06** Editing an OPEN drive:
  - Title, description, venue, date and time, and FAQs can be edited freely.
  - The cap can be raised, or lowered no further than the current `active_count`.
  - Roles and eligibility rules are locked once the first enrollment exists.
  - Every edit is audited.
- **D-07** An OPEN drive closes automatically at its reporting time on the drive date (`close_reason = CUTOFF`), as well as at cap (`CAP_REACHED`) or when a recruiter closes it (`MANUAL`).
- **D-08** All times are stored in UTC (`timestamptz`) and the drive date and time are entered and shown in the drive's time zone, default `Asia/Kolkata`.

## Profile and eligibility

- **D-09** Onboarding adds two optional fields: `experience_months` (default 0) and `experience_summary` (up to 500 characters). Freshers enter 0.
- **D-10** Degrees and branches come from controlled code lists seeded by migration (Indian entry-level hiring: B.E., B.Tech, BCA, B.Sc, B.Com, BBA, BA, MCA, M.Tech, M.Sc, MBA, Diploma × CSE, IT, ECE, EEE, Mech, Civil, …), each with an `OTHER` code. Admins can add codes later.
- **D-11** Aggregate is a percentage from 0 to 100 with 2 decimals. CGPA is not converted; the form hint tells candidates to convert using their university's formula.
- **D-12** Location is a city from a seeded list of Indian cities plus `OTHER`. The browse "location" filter uses the drive's venue city.

## Scoring (see /docs/scoring.md, written in step 1.6)

- **D-13** If a role has no preferred skills, no keywords or a minimum experience of 0, that component's weight is shared out across the others in proportion, so the score always ranges from 0 to 100. A minimum experience of 0 counts as full experience fit rather than being dropped.
- **D-14** Keyword overlap is the fraction of distinct role title and description keywords (lower-cased, stop-words removed, words under 3 characters dropped, no stemming in v1) that appear in the CV text.
- **D-15** The skill taxonomy v1 is drafted by the developer (about 80 entry-level IT, BPO and general skills with aliases) and reviewed by the product owner before step 1.4 is accepted.

## Authentication

- **D-16** Seekers log in with an OTP sent to their phone or email. Recruiters and admins log in with email and password (bcrypt). No public recruiter sign-up exists. The first admin is created from env vars at startup when no admin exists.
- **D-17** OTP delivery uses a pluggable `OtpSender` port. **Free for now:**
  - In local dev, a `LOG` sender prints the code to the backend log.
  - An `EMAIL` sender sends through SMTP. Locally that is Mailpit (a free, self-hosted Docker image) at http://localhost:8025.
  - The production SMS and email providers will be chosen at deployment. Candidates: Firebase Phone Auth, MSG91, AWS SES/SNS.
- **D-18** Any email domain is accepted; it is not limited to college domains, because many walk-in candidates have already graduated.
- **D-19** JWT: access tokens last 15 minutes and are signed HS256 with Spring's built-in Nimbus support. Refresh tokens last 30 days, are rotated on each use, stored hashed, and reuse of an old one revokes the whole token family.
- **D-20** OTPs are 6 digits, stored as an HMAC-SHA256 with a server pepper, expire in 5 minutes, and allow at most 5 verify attempts. Requests are limited to 3 per destination per 15 minutes and 20 per IP per hour.

## Privacy

- **D-21** A CV is retained for 12 months after the later of its upload and the seeker's last enrollment. A nightly job deletes expired CV files and their extracted text.
- **D-22** "Delete my profile":
  - Active enrollments are cancelled (status `WITHDRAWN`, which frees their slots).
  - Past enrollments are anonymised: the seeker's identity is removed, while drive statistics and the audit trail are kept.
  - The CV file and its text are hard-deleted, and the user is soft-deleted with personal data cleared.

## Infrastructure and tooling

- **D-23** One backend instance for now. The in-memory STOMP broker and the in-memory rate limiter are enough at this scale. Before scaling out we switch to a STOMP broker relay (RabbitMQ) and a shared limiter (Postgres- or Redis-backed).
- **D-24** Backend build: Gradle (Kotlin DSL) via the wrapper, **Spring Boot 4.2** (Spring Framework 7), Java 21. This deliberately departs from the brief's "Spring Boot 3": as of 2026-12, Initializr no longer offers 3.x and 3.5 is out of free support. The product owner approved the switch on 2026-12-04.
- **D-25** Clients: seekers on Android (Flutter), recruiters and admins on Flutter web (responsive). Nothing that blocks iOS later.
- **D-26** Git: local commits only until a remote is provided. A GitHub Actions workflow will be added once a remote exists.
- **D-27** Approved non-core dependencies:
  - Backend: AWS SDK v2 S3, Bucket4j, springdoc-openapi, Firebase Admin SDK (Phase 2).
  - Flutter: flutter_riverpod, go_router, dio, flutter_secure_storage, file_picker, stomp_dart_client, intl, firebase_messaging (Phase 2).
  - Models are hand-written (no freezed or json_serializable codegen).
  - Infra: Mailpit (local SMTP sink).
  - `material_ui`: the Flutter team's package that replaces the deprecated `package:flutter/material.dart` from Flutter 3.47 on. It is the official Material library, not a third-party one.
- **D-28** Local S3 storage is **SeaweedFS**, not MinIO. MinIO stopped publishing community Docker images, and no MinIO tag could be pulled on 2026-12-04. SeaweedFS is Apache-2.0, free and S3-compatible. The backend uses only the standard S3 API through AWS SDK v2, so production can use any S3 provider (AWS S3, Cloudflare R2, a self-built MinIO) by changing `S3_ENDPOINT` alone.
- **D-29** Toolchain on the dev machine:
  - Flutter 3.50.1 stable (Dart 3.14) is installed by git clone at `C:\Users\gande\dev\flutter` and added to the user PATH.
  - The Gradle 9.9.3 distribution was placed in the wrapper cache by hand (checksum verified), because Java on this machine can't reach `release-assets.githubusercontent.com`. Maven Central works normally.

## Added in step 1.1 (auth)

- **D-30** Staff passwords must be at least 12 characters. Bcrypt cost is 12.
- **D-31** Rate limits key on the direct client IP. Behind a reverse proxy or load balancer, set `server.forward-headers-strategy=framework` at deployment and trust only the proxy. Otherwise every request appears to come from the proxy, and the IP limits would block everyone together.
- **D-32** On Flutter web (recruiters and admins), the refresh token is kept by `flutter_secure_storage`'s web implementation: encrypted browser storage, readable by scripts on the same origin. That is acceptable for the MVP. Moving to an httpOnly cookie is an option before production. On Android it sits in the Keystore-backed secure storage.
- **D-33** If the backend can't be reached when the app starts, the app shows the sign-in screen but keeps the saved token, so the next launch restores the session. A proper "offline, retry" screen is planned for the step 1.9 hardening pass.
- **D-34** OTP failures (wrong code, expired, used, locked) all return one error code, `OTP_INVALID`, so the responses don't help someone guessing codes.

## Added in step 1.2 (admin)

- **D-35** Admins create recruiter accounts with a system-generated temporary password (16 random characters, shown once). The recruiter must set their own password before any other API works. The admin never chooses or sees the recruiter's real password.
- **D-36** In the MVP an admin can only create **recruiters**. More admins can't be created in the app (only the bootstrap admin exists); company-level admins are Phase 3.
- **D-37** Deactivating a company blocks its recruiters from signing in or refreshing, and signs them out. Their drives (from step 1.5) stay visible to admins. Whether open drives should also close is decided in step 1.5.
- **D-38** A disabled recruiter's current access token keeps working until it expires (at most 15 minutes), because tokens aren't checked against the database on every request. Their refresh tokens are revoked immediately. If that window is too long, a per-request status check can be added at the cost of one lookup per request.
- **D-39** Company names must be unique ignoring case and punctuation ("Wipro Ltd." clashes with "wipro ltd"), because each name maps to a unique slug.
- **D-40** Audit entries never contain passwords, password hashes, OTPs or tokens. They record who, what, when, the request id, and the before and after values of changed fields.

## Added in step 1.3 (seeker profile)

- **D-41** Code lists as seeded in `V4__seeker_profiles.sql`:
  - Degrees include Class 12 (HSC / PUC), because many BPO walk-in drives accept it.
  - Branches include "General / no specialisation" for degrees such as B.Com or B.A.
  - About 50 Indian cities, mostly IT and BPO hubs.
  - Choosing "Other" in any list requires a short description (up to 60 characters). The description is shown to recruiters, but eligibility only compares codes: a role accepts "Other" only if the recruiter includes it (decided in steps 1.5 and 1.6).
- **D-42** Batch year means the year of passing (expected year for current students). Accepted range: from 30 years before the current year to 4 years after, in Indian time.
- **D-43** A seeker must save a profile before using the rest of the app: the app keeps them on onboarding until `profileComplete` is true. The server will also require a profile at enrollment (step 1.7).
- **D-44** Profile edits are not written to the audit log. They hold personal data that "delete my account" must erase, and the audit log is append-only. Account deletion is audited with the user id and status only.
- **D-45** "Delete my account":
  - It is immediate: no grace period and no new OTP, but the app asks the seeker to type DELETE first.
  - The profile is removed and the user row is kept (status `DELETED`, phone and email cleared) so later references stay valid. Every session is revoked, and the deleted account's remaining access token is refused by the profile and `/me` endpoints.
  - Signing in again with the same phone or email creates a new, empty account.
  - Steps 1.4 and 1.7 extend it with CV deletion and enrollment withdrawal or anonymisation (D-22).
- **D-46** Names are 1 to 80 characters, must contain at least one letter (any script), and have runs of spaces collapsed. The phone number or email used to sign in can't be changed from the profile in the MVP.

## Step 1.4: CVs and skill tags
- **D-47** One current CV per seeker, PDF or DOCX only, at most 5 MB. The type is decided by Apache Tika from the file's bytes, not its name or the browser's claim. Uploading again replaces the file and its row; the old object is deleted after the database commit.
- **D-48** CVs are stored privately in S3 (SeaweedFS locally) under `cvs/{seekerId}/{random}.ext`. The app never serves the bytes itself: the owner (and, from step 1.7, a recruiter of a drive the seeker enrolled in) gets a pre-signed GET URL valid for 5 minutes.
- **D-49** Consent is recorded at every upload (time and wording version `cv-consent-v1`). The CV is kept until one year after upload or the seeker's last enrollment, whichever is later; a nightly job (02:30 IST) deletes expired CVs. Deleting the account deletes the CV at once.
- **D-50** Skills come from a fixed taxonomy (`taxonomy/skills.v1.yaml`, 82 skills) matched as whole words, ignoring case ("java" does not match "JavaScript"; "c++" and "c#" keep their symbols). Ambiguous everyday words ("go", "r", "spring") only match through unambiguous phrases. A tag the seeker removes is kept hidden so a re-upload doesn't bring it back; seekers may add up to 60 tags by hand.
- **D-51** Scanned or image-only CVs are accepted (no OCR in the MVP); the app says no text was found and asks for skills by hand.
- **D-52** `url_launcher` (a Flutter team package) was added to open the signed CV link; `file_picker`, `stomp_dart_client` and `intl` were approved earlier.

## Steps 1.5 and 1.6: drives, eligibility, match
- **D-53** Refines D-06: roles and eligibility rules are locked once a drive is **published** (not at the first enrollment), so every seeker is judged against the same rules. Title, description, venue, date and time, cap (not below the active count) and FAQs stay editable; approval mode only while nobody is enrolled. To change roles, close the drive and create a new one.
- **D-54** Any recruiter of the drive's company can manage it (a hiring team shares drives). Another company's drive answers 404, so its existence isn't revealed.
- **D-55** Drive times are entered in Asia/Kolkata (D-08). The cap must be at least the sum of role openings; at most 10 roles, 30 FAQs and 20 required plus 20 preferred skills per role. Every role needs at least one required skill so the score has a base.
- **D-56** Drives are created as drafts and published explicitly. Drafts are invisible to seekers and can be deleted; published drives can only be closed. A recruiter can reopen a manually closed drive before its reporting time; raising the cap reopens a drive that closed because it was full.
- **D-57** The profile match is shown only after a CV is uploaded (brief: "with a CV, sorts and filters by match %"). Seekers without a CV still see eligibility and every drive, sorted by date.
- **D-58** Closed drives drop out of the browse list but stay reachable by link for seekers already enrolled.

## Step 1.7, step 1.8 and Phase 2: enrollment, live view, communication
- **D-59** Enrollment locks the drive row (`SELECT … FOR UPDATE`), checks the count kept on the drive (`active_count` = PENDING + CONFIRMED) and inserts in one transaction. The concurrency test enrolls 150 seekers at once against a cap of 100: exactly 100 succeed and the drive closes with `CAP_REACHED`.
- **D-60** A CV is required to enroll (brief). Enrolling records the match score at that moment; the recruiter sees that snapshot (and any override), so a later CV change doesn't silently reorder the roster.
- **D-61** Waitlist: a seeker can join only when the drive is full. When a place frees (withdrawal, rejection, unreconfirmed place, deleted account), the oldest waitlisted seeker moves up (CONFIRMED in auto mode, PENDING in manual mode). If nobody is waiting, a drive that closed at cap reopens. Withdrawal is allowed until the reporting time.
- **D-62** Reconfirmation: 24 hours before the reporting time every confirmed seeker is asked to reconfirm; places not reconfirmed 12 hours before the reporting time are released to the waitlist. Seekers confirmed inside the 24-hour window count as reconfirmed. Times are configurable (`jobdrive.enrollment.*`).
- **D-63** Push uses a `PushSender` port. `PUSH_SENDER=FCM` with a Firebase service-account file sends through the free FCM HTTP v1 API (OAuth token signed with Nimbus, no Firebase SDK on the server). Without it, pushes are logged and the in-app notification list is the channel. The Flutter app shows in-app notifications; wiring `firebase_messaging` needs a Firebase project and `google-services.json`, which are left for deployment.
- **D-64** Live view: STOMP over WebSocket at `/ws`, access token in the CONNECT frame, subscription only to drives of the recruiter's own company, in-memory broker (D-23). The message carries the whole changed row, sent after the database commit. A failed broadcast is logged, never returned to the user. The live-view test measures the delay from the enrollment request to the recruiter's message: under 2 seconds (acceptance criterion 4).
- **D-65** Query threads are per enrollment and visible to every recruiter of the drive's company (D-54). Announcements go to PENDING, CONFIRMED and WAITLISTED enrollees; seekers see a drive's announcements once they have enrolled in it.
- **D-66** Score overrides need a reason; the original score is kept. Overrides, shortlists, approvals, rejections, promotions, withdrawals, reconfirmation requests and CV views are all written to the audit log.
- **D-67** The Android app accepts plain HTTP only when it is built with `JOBDRIVE_ALLOW_HTTP=true` (a manifest placeholder for `usesCleartextTraffic`). That is for testing on a phone against a PC on the same Wi-Fi. Normal builds are HTTPS-only. The release APK is signed with the debug key for side-loading; a Play Store build needs its own upload key, kept outside the repo.
- **D-68** Public demo. One Render web service (free plan) runs the Docker image, which serves both the API and the Flutter web app from one address. Render's free PostgreSQL is the database. `DEMO_MODE=true` does three things:
  - the OTP response carries the code, so testers can sign in without SMS or email;
  - published demo accounts (`admin@demo.example`, `recruiter@demo.example`, `seeker@demo.example`) and three open drives are recreated at every start, with dates moved forward and passwords reset;
  - startup is refused under the `prod` profile.

  With no object storage on the free plan, `STORAGE_TYPE=DATABASE` keeps CV bytes in a `cv_blobs` table. They are served only through an HMAC-signed link that expires after `signed-url-ttl` (5 minutes), the same rule as S3 presigned URLs. Trade-offs, all acceptable for a sample:
  - the free instance sleeps after 15 minutes idle, so the first visit takes about a minute;
  - Render's free database expires after 30 days unless upgraded;
  - anyone with the demo admin account can change demo data until the next restart.
- **D-69** The demo database is a free Neon PostgreSQL in Singapore, not Render's free database. Render allows only one free database per account, the account already uses it for another project, and Neon's free database doesn't expire after 30 days. The backend accepts a standard `DATABASE_URL` (`postgresql://user:pass@host/db?sslmode=require`) and turns it into the JDBC settings at startup. Neon's pooled `-pooler` endpoint is switched to the direct one, because Flyway's lock needs a real session.
- **D-70** Interview slots. A drive has an end time, which the form sets to 9:00 to 17:00 (reporting 8:30). If the API body leaves it out, the server uses the start time plus 8 hours, capped at 23:59. A drive also has a slot size: 10 people by default, from 1 to 100.
  - **Planning.** The day is cut into `ceil(cap / slotSize)` slots of equal whole minutes, and the last slot ends at the end time. Each slot holds `slotSize` people, so the whole cap always fits. A drive whose slots would be shorter than 5 minutes is refused (`errors.slotSize`), and so is an end time that isn't after the start (`errors.endTime`).
  - **First come, earliest slot.** An enrolment takes the earliest slot with a free place when it becomes active. That happens on enrolling, on approval-pending enrolling (pending candidates hold their place and slot) and on promotion from the waitlist. Withdrawing or being rejected frees the place, and the next person to become active can take it.
  - **Re-planning.** Changing the start, end, cap or slot size re-plans the drive. Active enrolments are seated again in their old order (old slot, then enrolment time), and manual slot changes are lost. The form warns about this on published drives.
  - **Recruiter changes.** A recruiter can change one slot's times (on the drive's own date) or move one candidate to another slot. A manual move may put more people in a slot than its size. Both are refused once the drive has taken place (`DRIVE_FINISHED`).
  - **Notifications.** Anyone whose time changes gets a `SLOT_CHANGED` notice; anyone given a slot for the first time by a re-plan gets `SLOT_ASSIGNED`. Enrolment, approval and promotion notices state the slot. A candidate whose slot number changed but whose time didn't is not notified.
  - **In-app alerts.** The seeker app checks the inbox every 45 seconds while open. When a new slot notice arrives, it shows a banner and refreshes the drive and Enrolled screens. Push (FCM) carries the same notice when configured.
  - **Existing drives.** Drives saved before this change get an end time 8 hours after their start, and their slots are planned at startup.

## Production: public accounts, companies, drive day, sharing
- **D-71** Accounts. Anyone can create an account with an email and password, or with Google. Phone OTP stays in the code but is not offered, because SMS costs money (D-17).
  - **Google** sign-in uses Google Identity Services on the web. The server checks the ID token's signature against Google's public keys (Nimbus, already a dependency), its issuer and its audience (`GOOGLE_CLIENT_ID`). A Google account is linked to an existing account with the same email. If that account's email was never confirmed, its password is removed when Google links it, so nobody can register someone else's address first and keep access. A new Google user is asked once whether they want a job or are hiring (`409 ACCOUNT_TYPE_REQUIRED`). The Android app has no Google button for now.
  - **Email codes** confirm a new address and reset a forgotten password, only when SMTP is configured. With `OTP_EMAIL_SENDER=LOG` under the `prod` profile, codes are treated as unavailable: sign-up signs people in straight away (`201`) and "Forgot password" says reset is not available yet. With SMTP, sign-up answers `202` with a code to confirm and login refuses an unconfirmed address (`EMAIL_NOT_VERIFIED`).
  - **Passwords** need at least 10 characters for every role and are stored as Argon2 hashes. Accounts created with Google or a code may add a password later, with no current password asked.
  - **Rate limits**: 10 sign-ups an hour per IP address, on top of the existing login and code limits.
- **D-72** Companies and recruiters. A recruiter account must belong to a company before it can run drives.
  - **Register a company**: it starts `PENDING`. The platform admin approves or declines it, and its founder becomes its company admin.
  - **Join a company**: the request is `PENDING` until a company admin approves it. The platform admin can also decide, if a company has no admin.
  - A company admin can approve or decline requests, remove a recruiter, and give or take admin rights. The last admin can't be removed.
  - Recruiting needs an `ACTIVE` membership in an `APPROVED`, active company. Otherwise the API answers `403` with `NO_COMPANY`, `MEMBERSHIP_PENDING`, `COMPANY_PENDING`, `COMPANY_INACTIVE` or `NOT_A_MEMBER`, and the app shows the company set-up screen.
  - Every step notifies the person concerned (`COMPANY_REQUEST`, `JOIN_REQUEST`, `MEMBERSHIP_APPROVED` / `_REJECTED`, `COMPANY_APPROVED` / `_REJECTED`) and is written to the audit log.
  - Admin-created recruiters (D-16) still work, and they are active members straight away.
- **D-73** Drive day.
  - **Tokens.** Every enrolment gets the drive's next token number (#1, #2 …), allocated under the drive lock. The candidate shows the token at the desk.
  - **Check-in.** The recruiter checks confirmed candidates in, by token or from their card, and can undo it.
  - **Assessment.** Each candidate can get a rating from 1 to 5, a private panel note, an outcome (`SELECTED`, `ON_HOLD`, `NOT_SELECTED`) and an optional message to the candidate.
  - **Results.** Candidates see their outcome only after the recruiter publishes results, which notifies everyone with an outcome (`RESULT_*`). After publishing, a changed outcome reaches that candidate straight away.
  - **CSV export.** The export has every enrolment (UTF-8 with BOM for Excel). Cells that start with `= + - @` are prefixed so spreadsheets don't run them. Email and phone are included only for selected candidates. Every export is audited.
- **D-74** Before the day, candidates see what to bring, how selection works, whom to ask on the day, and a map link (http or https only). They can also add the drive to Google Calendar with a plain link that needs no sign-in.
- **D-75** CV bank. Recruiters search the CVs of everyone who applied to their company's drives with PostgreSQL full-text search (`simple` dictionary, `websearch_to_tsquery`, so quotes and `-word` work, with a GIN index), plus a skills, name and college match. Results show matching CV text with the words marked. "Only people we selected before" filters on past outcomes. Opening a CV uses the same signed link and audit as the roster. The candidate's consent text says the company may keep their CV.
- **D-76** Google Drive copy of CVs.
  - **Connecting.** A company admin connects the company's Google account through OAuth (`drive.file` scope only, so JobDrives sees only the files it creates). JobDrives makes a "JobDrives CVs - {Company}" folder, and from then on copies each applicant's CV there, named by candidate, role and drive. A service account isn't used, because it has no storage on a personal Drive.
  - **Security.** The refresh token is stored encrypted (AES-GCM, key from `CONNECTOR_KEY`). The consent `state` is HMAC-signed and expires in 15 minutes.
  - **Copying.** Copies go through a `cv_exports` outbox, which a scheduled job works through with backoff and up to 8 tries. A Drive problem never blocks an enrolment. If Google rejects the stored access, the connection is marked broken and the admin is asked to connect again. "Copy earlier CVs too" queues the CVs from before the connection.
- **D-77** First start. `BOOTSTRAP_ADMIN_*` creates the platform admin (Adhrit) and `BOOTSTRAP_COMPANY_*` creates their company (BhaskyITSolutions), approved, with the admin as its company admin. This happens only if no admin exists yet. Other recruiters (e.g. Tanuja) sign up themselves, ask to join, and are approved in the app. The admin can open their company's drives from the admin console.
- **D-78** Sharing.
  - **Share link.** Every published drive has the link `{PUBLIC_URL}/d/{id}`. It is a small server-rendered page with Open Graph tags, so WhatsApp, LinkedIn and others show a preview, and it forwards to `/#/drive/{id}` in the app.
  - **Public view.** `/api/v1/public/drives/{id}` returns published drives to anyone; drafts are `404`. A visitor who is not signed in can read the drive, and after signing in lands back on it.
  - **Share kit.** The app makes a flyer image, a QR code of the share link (never the home page), a ready-to-paste message, and plain share links for WhatsApp, LinkedIn, X, Facebook, Telegram and email. No social SDKs are used.
  - **Home page.** A "Share JobDrives" dialog shows a QR code of the home page.
  - `qr_flutter` was added with the user's approval; PNGs are made on the device.
- **D-79** Branding. "Built by BhaskyITSolutions", linking to https://mybitsolutions.com/, appears on the sign-in page, page footers, the flyer, the share page and the emails. The product name is JobDrives.
- **D-80** Production hosting stays free for now (user's choice): one Render web service (free) and one Neon PostgreSQL (free), with CVs stored in the database (D-68).
  - Demo mode, demo accounts and the local demo seed are removed. Production uses a new, empty Neon database, so no demo data is carried over and the audit log is left untouched.
  - Limits and the cheap upgrade path are in [hosting.md](hosting.md).
  - Privacy notice and terms are plain-language pages in the app (Privacy notice, Terms). They are not legal advice and should be reviewed before large-scale use.
- **D-81** Visitors browse before signing in (user's request). The front page for anyone not signed in is the list of open drives (`/drives`), with search; a drive opens with its full details. Only enrolling needs an account.
  - Every drive page keeps an Enroll button on screen. A visitor who taps it creates an account (or signs in), fills in the profile if new, and comes back to the same drive to upload a CV and pick a role.
  - Staff who open a shared drive see a note that candidates enroll there, and can sign out to try it as a candidate.
- **D-82** CV files can live in one Google Drive owned by the site (user's request; Neon's free 0.5 GB is too small). The platform admin connects it under **Admin → Storage**. It is separate from each company's Drive copy (D-76), because one CV serves many companies.
  - A CV is always saved in the database first. A background job uploads it, reads it back, compares it, and only then clears the database copy. CVs from before the connection move the same way, and uploads don't depend on Google. Nothing moves until an account is connected.
  - The CV's text stays in the database for matching and the CV bank. Recruiters still open files through signed links; the server fetches them from Drive.
  - Deleted CVs are queued and removed from Drive, with retries. Drive files are named by random id, not by candidate.
  - Once CVs are stored, only the same Google account can reconnect. There is no disconnect or automatic move back.
  - Disconnecting a company's Drive doesn't revoke Google's access if the site's CV storage uses the same account, because Google revokes the whole account at once.
- **D-83** Expired sign-in tokens and email codes are deleted a week after they expire. This and the CV retention clean-up (D-21) also run a few minutes after start-up and every 12 hours, because a free server that sleeps would miss a fixed night-time hour.
- **D-84** Job openings (user's request). Besides walk-in drives, a company can post an ordinary job: people apply with their CV, chat with the recruiter, and the recruiter takes it from there.
  - **One model.** A job is stored as a drive with `kind = 'JOB'` and one role, so matching, eligibility, chat, live updates, the CV bank, CV storage and company Google Drive copies work the same way. It has no day, venue, seats, slots, token, waitlist, reconfirmation, check-in or results.
  - **Terms.** Job type (full-time, part-time, internship, contract), on site / hybrid / remote, an optional pay line in free text, and the last day to apply (default 30 days ahead, at most a year). A remote job has no city and shows for every city filter. The job closes by itself at the end of its last day; choosing a later date opens it again.
  - **Applying.** One application per person. The recruiter can move an applicant forward or decline them, and the candidate is told either way. A declined application is final; someone who withdrew may apply again. Whoever posted the job gets an alert for each application.
  - **Editing.** Skills and eligibility lock once published, as for drives; the title, description, terms, openings and closing date can change.
  - **Older apps.** Lists return drives only unless the client asks for `kind=JOB` or `kind=ALL`, so an app from before this change doesn't show jobs as drives. At most 5,000 people can have an active application for one job.
- **D-85** Pausing a company (or withdrawing its approval) hides its open drives and jobs from every list and public link, and stops new enrolments and applications. People already enrolled keep their pages. Switching the company back on brings everything back.
- **D-86** One dark look for everyone, whatever the device's light or dark setting: a slow moving background with translucent panels on top. Lime marks jobs and the main action, aqua marks walk-in drives, coral marks hiring. All movement stops when the device asks for reduced motion.
- **D-87** Visitors who are not signed in land on a front page with three choices (find a job, walk-in drives, hire people) instead of the list of openings. Shared links and QR codes for one job or drive still open that posting directly.
