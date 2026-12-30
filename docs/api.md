# API reference

Base path `/api/v1`. JSON in and out. Authenticated calls send `Authorization: Bearer <accessToken>`.

## Errors

Every error is RFC 7807 `application/problem+json` with a stable `code` the app switches on. `detail` is plain English and safe to show to users.

```json
{ "status": 400, "code": "OTP_INVALID", "detail": "That code is wrong or has expired. Check it, or ask for a new code." }
```

| code | status | meaning |
|---|---|---|
| `VALIDATION_FAILED` | 400 | Field errors in `errors: {field: message}` |
| `DESTINATION_INVALID` | 400 | Not a valid mobile number or email |
| `OTP_INVALID` | 400 | Wrong, expired, already used, or too many attempts (deliberately not distinguished) |
| `LOGIN_FAILED` | 401 | Wrong staff email or password (same for unknown email) |
| `REFRESH_INVALID` | 401 | Refresh token unknown, expired, revoked or reused: sign in again |
| `STAFF_USE_PASSWORD` | 403 | A staff account tried to sign in by OTP |
| `ACCOUNT_DISABLED` | 403 | Account disabled by an admin |
| `COMPANY_INACTIVE` | 403 / 409 | Recruiter's company is deactivated (sign-in), or adding a recruiter to one (409) |
| `PASSWORD_CHANGE_REQUIRED` | 403 | Signed in with a temporary password; only `/me`, `/me/password` and `/auth/**` work |
| `PASSWORD_TOO_WEAK` | 400 | New password breaks the policy (12+ chars, not repetitive, not the email name) |
| `CURRENT_PASSWORD_WRONG` | 400 | Password change with the wrong current password |
| `NO_PASSWORD` | 403 | A candidate tried to change a password (candidates have none) |
| `COMPANY_EXISTS` | 409 | A company with the same or near-identical name exists |
| `EMAIL_IN_USE` | 409 | An account with that email exists |
| `NAME_INVALID` / `EMAIL_INVALID` | 400 | Name with no letters or digits; malformed email |
| `NOT_FOUND` | 404 | The company or recruiter doesn't exist |
| `PROFILE_NOT_FOUND` | 404 | The seeker hasn't saved a profile yet |
| `MALFORMED_REQUEST` | 400 | The body isn't valid JSON or a value has the wrong type |
| `CONFLICT` | 409 | Clashed with existing data; retry |
| `RATE_LIMITED` | 429 | Too many attempts; the `Retry-After` header gives the wait in seconds |
| `OTP_DELIVERY_FAILED` | 503 | The SMS or email provider is down |

Each response carries an `X-Request-Id` header (echoed if the client sent a well-formed one). The same id appears in the server logs.

## Auth

Everyone signs up and signs in with an email and password, or with Google (D-71). Phone and email one-time codes (`/auth/otp/*`) still work, but the app doesn't offer them.

### `GET /public/config` (public)
→ `{ "googleClientId": "…apps.googleusercontent.com" | null, "emailCodes": true, "googleDrive": true }`. The app shows the Google button only when `googleClientId` is set.

### `POST /auth/signup` (public)
```json
{ "accountType": "SEEKER" | "RECRUITER", "name": "Tanuja", "email": "tanuja@company.com", "password": "at least 10 chars" }
```
- With email codes off, the answer is `201` session (below).
- With email codes on, the answer is `202` `{ "verificationRequired": true, "challengeId": "uuid", "email": "…" }`, and the code is emailed.
- An email that is already registered gets `409 EMAIL_TAKEN`. Limit: 10 per IP per hour.

### `POST /auth/email/verify` · `POST /auth/email/resend` (public)
- Verify: `{ "challengeId", "code" }` → `200` session.
- Resend: `{ "email" }` → `202 { "challengeId" }`.

### `POST /auth/password/forgot` · `POST /auth/password/reset` (public)
- Forgot: `{ "email" }` → `202 { "challengeId" }`. The answer is the same whether or not the account exists. When email isn't set up, the answer is `CODES_UNAVAILABLE`.
- Reset: `{ "challengeId", "code", "newPassword" }` → `200` session. All other sessions are signed out.

### `POST /auth/google` (public)
```json
{ "idToken": "Google ID token", "accountType": "SEEKER" | "RECRUITER" }
```
→ `200` session. `accountType` is needed only the first time: without it, a new person gets `409 ACCOUNT_TYPE_REQUIRED` with `email` and `name`. A Google account with the same email as an existing account is linked to it.

### `POST /auth/otp/request` (public)
```json
{ "destination": "98765 43210" }        // or "ravi@college.edu"
```
→ `202` `{ "challengeId": "uuid", "channel": "SMS" | "EMAIL", "expiresInSeconds": 300 }`

- Indian numbers can be typed as `9876543210`, `09876543210`, `919876543210` or `+91 98765 43210`; other countries need full `+` E.164 form. Emails are lower-cased.
- Limits: 3 per destination per 15 min, 20 per IP per hour.
- Staff and disabled accounts get the same `202`, but no code is sent, so this endpoint can't be used to find out which accounts exist.

### `POST /auth/otp/verify` (public)
```json
{ "challengeId": "uuid", "code": "123456" }
```
→ `200` session (below). The first successful sign-in creates the seeker account. Each challenge allows 5 attempts and expires after 5 minutes.

### `POST /auth/login` (public)
```json
{ "email": "someone@company.com", "password": "…" }
```
→ `200` session, for any role. Returns `403 EMAIL_NOT_VERIFIED` when email codes are on and the address isn't confirmed yet. Limits: 10 per account and 30 per IP per 15 min.

### `POST /auth/refresh` (public)
```json
{ "refreshToken": "…" }
```
→ `200` new session. The old refresh token stops working. If an already-used refresh token is presented again, every token from that sign-in is revoked.

### `POST /auth/logout` (public)
```json
{ "refreshToken": "…" }
```
→ `204`. Revokes every token from that sign-in. Unknown tokens are ignored.

### Session response
```json
{
  "accessToken": "jwt",            // HS256, 15 min; claims: sub = user id, role
  "expiresIn": 900,
  "refreshToken": "opaque",        // 30 days, single use
  "user": { "id": "uuid", "role": "SEEKER" | "RECRUITER" | "ADMIN", "phone": "+919876543210", "email": null }
}
```

### `GET /me` (any signed-in user)
→ `200` the `user` object above, with `displayName`, `hasPassword`, `googleLinked` and `mustChangePassword`. Seekers also have `profileComplete` (false until onboarding is saved). Recruiters and admins also have `companyId`, `companyName` and `membership`: `{status: NONE|PENDING|ACTIVE|REJECTED|REMOVED, companyId, companyName, companyApproval: PENDING|APPROVED|REJECTED, companyActive, companyAdmin, jobTitle}`. Sessions carry the same object.

### `POST /me/password` (any signed-in user)
```json
{ "currentPassword": "…", "newPassword": "…" }
```
`currentPassword` is needed only if the account has a password. Accounts made with Google can add one.
→ `200` new session with `mustChangePassword: false`. Every other session of this user is signed out. Rate-limited like login.

While a staff member still has an admin-issued temporary password, their access token carries `pwd_change: true`, and every other endpoint returns `403 PASSWORD_CHANGE_REQUIRED`.

## Seeker profile

### `GET /reference/profile-options` (any signed-in user)
→ `200` `{degrees: [{code, name, group}], branches: [...], cities: [...], batchYears: {min, max}}`. `group` is a degree's level (`SCHOOL`, `DIPLOMA`, `UG`, `PG`) or a city's state. Only active codes are listed; every list ends with `OTHER`. Cached privately for an hour.

### `GET /seeker/profile` (seeker)
→ `200` profile, or `404 PROFILE_NOT_FOUND` before onboarding.

### `PUT /seeker/profile` (seeker)
```json
{
  "fullName": "Ravi Kumar",
  "degreeCode": "BTECH", "degreeOther": null,
  "branchCode": "CSE",   "branchOther": null,
  "batchYear": 2025,
  "aggregatePct": 72.5,
  "cityCode": "OTHER",   "cityOther": "Hosur",
  "experienceMonths": 18,
  "experienceSummary": "Voice support at a BPO"
}
```
→ `200` the saved profile, with `degreeName`, `branchName`, `cityName` and `updatedAt` added. Creates the profile on first save and replaces it after that.

Rules (failures return `400 VALIDATION_FAILED` with `errors: {field: message}`):
- `fullName` 1–80 characters with at least one letter; spaces are tidied.
- Codes must be active entries of their list. With `OTHER`, the matching `*Other` text (up to 60 characters) is required; otherwise it is ignored.
- `batchYear` within `batchYears` from the options; `aggregatePct` 0–100 with at most 2 decimals.
- `experienceMonths` 0–600 (default 0); `experienceSummary` up to 500 characters, optional.

### `DELETE /seeker/account` (seeker)
→ `204`. Erases the profile, clears the phone and email, marks the account deleted and signs out every device. Later calls with the old tokens get `401 REFRESH_INVALID`. Signing in again with the same number starts a new account.

## CV and skills (seeker)

### `POST /seeker/cv` (multipart: `file`, `consent=true`)
Returns the CV view: `fileName, mime, sizeBytes, uploadedAt, retentionUntil, textExtracted, tags[]`. Errors: `CONSENT_REQUIRED` 400, `CV_EMPTY` 400, `CV_TOO_LARGE` 413, `CV_TYPE_INVALID` 415, `CV_UNREADABLE` 400.

### `GET /seeker/cv` · `DELETE /seeker/cv`
404 `CV_NOT_FOUND` when none; delete returns 204.

### `GET /seeker/cv/url`
`{ "url": "<pre-signed S3 URL>", "expiresInSeconds": 300 }`.

### `GET /seeker/skills` · `PUT /seeker/skills` `{ "codes": ["JAVA", "SQL"] }`
Each tag: `code, name, category, source` (`AUTO` from the CV, `MANUAL` added by the seeker). PUT sets the full visible list.

### `GET /reference/skills`
The whole taxonomy: `code, name, category`.

## Drives (recruiter)

All under `/recruiter/drives`, for recruiters of the drive's company (another company's drive answers 404).

| Method and path | What |
|---|---|
| `GET /recruiter/drives` | The company's drives, newest first |
| `POST /recruiter/drives` | Create a draft (201). Body below |
| `GET /recruiter/drives/{id}` | One drive |
| `PUT /recruiter/drives/{id}` | Edit (same body). Roles lock once published: `ROLES_LOCKED` 409 |
| `POST /recruiter/drives/{id}/publish` | DRAFT → OPEN (`DRIVE_NOT_DRAFT`, `DRIVE_IN_PAST`) |
| `POST /recruiter/drives/{id}/close` | OPEN → CLOSED, reason `MANUAL` |
| `POST /recruiter/drives/{id}/reopen` | Manually or cap-closed → OPEN, before the reporting time |
| `DELETE /recruiter/drives/{id}` | Drafts only (204) |

Body:

```json
{ "title": "Wipro walk-in drive", "description": "…", "venueName": "Wipro EC Campus", "venueAddress": "…",
  "venueCity": "BENGALURU", "date": "2026-12-14", "startTime": "10:00", "reportingTime": "09:00",
  "endTime": "17:00", "enrollmentCap": 100, "approvalMode": "AUTO", "slotSize": 10,
  "roles": [ { "name": "Java Developer", "description": "…", "openings": 5, "minExperienceMonths": 0, "minPct": 60,
               "degrees": ["BTECH", "BE"], "branches": [], "batchYears": [2025, 2026],
               "requiredSkills": ["JAVA", "SQL"], "preferredSkills": ["SPRING"] } ],
  "faqs": [ { "question": "What should I bring?", "answer": "Two copies of your CV." } ] }
```

The response adds `id, companyName, status (DRAFT|OPEN|CLOSED), closeReason (CAP_REACHED|CUTOFF|MANUAL), activeCount, slotsLeft, startsAt, reportingAt, endsAt`, and per role `id` with code lists resolved to `{code, name}`.

`endTime` defaults to 8 hours after the start; `slotSize` (1–100) defaults to 10. The day is split into `ceil(enrollmentCap / slotSize)` equal interview slots (D-70). Errors: `errors.endTime` when it isn't after the start, `errors.slotSize` when slots would be shorter than 5 minutes. Changing the hours, cap or slot size re-plans every slot.

## Job openings (recruiter, D-84)

A job is a drive with `kind: "JOB"`, so every other drive endpoint (publish, close, reopen, delete, applicants, approve, reject, announcements, messages, CV link) works on it by the same id. Only creating and editing differ.

| Method and path | What |
|---|---|
| `POST /recruiter/jobs` | Create a draft (201). Body below |
| `PUT /recruiter/jobs/{id}` | Edit (same body). Skills and eligibility lock once published: `ROLES_LOCKED` 409. A later `closesOn` reopens a job that closed on its date |

```json
{ "title": "Backend Developer", "description": "…", "employmentType": "FULL_TIME", "workMode": "HYBRID",
  "city": "BENGALURU", "salary": "6 to 9 LPA", "closesOn": "2027-01-30", "openings": 2,
  "minExperienceMonths": 0, "minPct": null, "degrees": [], "branches": [], "batchYears": [],
  "requiredSkills": ["JAVA", "SQL"], "preferredSkills": ["SPRING"] }
```

`employmentType`: `FULL_TIME`, `PART_TIME`, `INTERNSHIP`, `CONTRACT`. `workMode`: `ONSITE`, `HYBRID`, `REMOTE`; `city` is optional for `REMOTE` only. All drive responses carry `kind`, `employmentType`, `workMode` and `salary`. For a job, `date` is the last day to apply and `venueCityName` is `Remote` when there is no city.

Applying uses `POST /seeker/drives/{id}/enroll`. The application starts as `PENDING`; the recruiter approves it (`CONFIRMED`, "moving forward") or rejects it from either state. Slots, waitlist, check-in, assessment and results answer 409 or are empty for a job.

## Browsing and enrolling (seeker)

| Method and path | What |
|---|---|
| `GET /seeker/drives?role=&city=&from=&to=&eligibleOnly=&sort=match\|date&kind=DRIVE\|JOB\|ALL` | `kind` defaults to `DRIVE` for older apps. `{ hasCv, drives: [ { drive, fits[], bestScore, eligibleForAny, myEnrollment } ] }`; `myEnrollment.slot` is the interview slot |
| `GET /seeker/drives/{id}` | One drive with fits and `myEnrollment` |
| `POST /seeker/drives/{id}/enroll` `{ "roleId": "…" }` | Enroll; returns the drive view. Errors: `PROFILE_REQUIRED`, `CV_REQUIRED`, `ROLE_NOT_FOUND`, `NOT_ELIGIBLE` 422 with `reasons[]`, `ALREADY_ENROLLED`, `DRIVE_FULL`, `DRIVE_CLOSED` |
| `POST /seeker/drives/{id}/waitlist` `{ "roleId": "…" }` | Join the waitlist of a full drive (`SLOTS_AVAILABLE` if it isn't full) |
| `GET /seeker/enrollments` | My enrollments with their drives, `waitlistPosition`, `reconfirmationDue`, `slot` |
| `POST /seeker/enrollments/{id}/withdraw` | Frees the place; the waitlist moves up (204) |
| `POST /seeker/enrollments/{id}/reconfirm` | Answers the 24-hour reconfirmation request (204) |
| `GET /seeker/drives/{id}/announcements` | Once enrolled |
| `GET`, `POST /seeker/enrollments/{id}/messages` `{ "body": "…" }` | The query thread with the recruiter |

Each fit: `{ roleId, eligible, reasons[], match: { score, requiredPct, preferredPct, experiencePct, keywordPct, matchedSkills[], missingRequired[], missingPreferred[] } }` (`match` is null without a CV; a component that didn't apply is `-1`). See `scoring.md`.

## Enrollees (recruiter)

| Method and path | What |
|---|---|
| `GET /recruiter/drives/{id}/enrollments` | `{ drive, counts, enrollees[] }`; each enrollee has status, role, match score, override, shortlist, reconfirmation, unread messages and the seeker's name, degree, branch, batch, percentage, city, experience, skills |
| `POST /recruiter/enrollments/{id}/approve` · `/reject` | PENDING only (`NOT_PENDING`) |
| `PATCH /recruiter/enrollments/{id}` `{ "scoreOverride": 90, "reason": "…", "shortlisted": true, "clearOverride": false }` | Audited |
| `GET /recruiter/enrollments/{id}/cv-url` | 5-minute signed link; audited as `CV_VIEWED` |
| `GET`, `POST /recruiter/drives/{id}/announcements` | Notifies every active enrollee |
| `GET`, `POST /recruiter/enrollments/{id}/messages` | The query thread |

Each enrollee also has `slot: { id, number, startTime, endTime, startsAt, endsAt }` (null when waitlisted, withdrawn or rejected); the roster is ordered by slot.

## Interview slots (recruiter)

| Method and path | What |
|---|---|
| `GET /recruiter/drives/{id}/slots` | `[ { id, number, startTime, endTime, startsAt, endsAt, capacity, filled } ]` |
| `PUT /recruiter/drives/{id}/slots/{slotId}` `{ "startTime": "11:30", "endTime": "12:15" }` | Changes one slot's times on the drive's date and notifies everyone in it (`SLOT_CHANGED`). Returns the slot list |
| `PUT /recruiter/enrollments/{id}/slot` `{ "slotId": "…" }` | Moves one candidate to another slot of the same drive (may exceed its size) and notifies them. Returns the slot list |

Unknown slots answer `SLOT_NOT_FOUND` 404; after the drive has taken place both changes answer `DRIVE_FINISHED` 409.

## Live updates (STOMP over WebSocket)

Connect to `ws://<host>/ws` with the header `Authorization: Bearer <access token>` in the STOMP `CONNECT` frame, then subscribe to `/topic/drives/{driveId}/enrollments` (recruiters of that drive's company only). Each message:

```json
{ "type": "ENROLLMENT", "driveId": "…", "enrollee": { …same shape as the roster row… },
  "driveStatus": "OPEN", "closeReason": null, "activeCount": 41, "slotsLeft": 59 }
```

`type` is `DRIVE` (with `enrollee: null`) for status-only changes.

## Notifications (any signed-in user)

| Method and path | What |
|---|---|
| `GET /notifications?limit=50` | `{ items: [ { id, kind, title, body, driveId, enrollmentId, createdAt, read } ], unread }` |
| `POST /notifications/read` | Marks all read (204) |
| `PUT /devices` `{ "token": "<FCM token>", "platform": "ANDROID" }` · `DELETE /devices?token=` | Push registration |

Kinds: `RESULT_SELECTED`, `RESULT_ON_HOLD`, `RESULT_NOT_SELECTED`, `COMPANY_REQUEST`, `JOIN_REQUEST`, `MEMBERSHIP_APPROVED`, `MEMBERSHIP_REJECTED`, `COMPANY_APPROVED`, `COMPANY_REJECTED`, `ENROLLMENT_CONFIRMED`, `ENROLLMENT_PENDING`, `ENROLLMENT_APPROVED`, `ENROLLMENT_REJECTED`, `WAITLISTED`, `WAITLIST_PROMOTED`, `DRIVE_FULL`, `RECONFIRM_REQUEST`, `PLACE_RELEASED`, `ANNOUNCEMENT`, `THREAD_MESSAGE`, `SLOT_ASSIGNED`, `SLOT_CHANGED`.

## Admin

All under `/api/v1/admin`, ADMIN only. Every change is written to the audit log in the same transaction.

| Method & path | Body | Result |
|---|---|---|
| `GET /companies` | | `[{id, name, slug, active, recruiterCount, createdAt}]` by name |
| `POST /companies` | `{name}` | `201` company. Names that differ only in case or punctuation are refused (`COMPANY_EXISTS`) |
| `PATCH /companies/{id}` | `{name?, active?}` | company. Deactivating signs out its recruiters and blocks their sign-in |
| `GET /recruiters?companyId=` | | `[{id, email, displayName, companyId, companyName, companyActive, status, mustChangePassword, lastLoginAt, createdAt}]` |
| `POST /recruiters` | `{companyId, displayName, email}` | `201 {recruiter, temporaryPassword}`. The password is shown **once** and never stored in plain text or audited |
| `PATCH /recruiters/{id}` | `{status: "ACTIVE" \| "DISABLED"}` | recruiter. Disabling signs them out everywhere |
| `POST /recruiters/{id}/reset-password` | | `{recruiter, temporaryPassword}`. The old password stops working and they are signed out |
| `POST /companies/{id}/approve` · `/reject` | | The company list. Self-registered companies start `PENDING` (D-72); list entries also carry `approval` and `website` |
| `POST /recruiters/{id}/membership` | `{decision: APPROVE\|REJECT\|REMOVE\|MAKE_ADMIN\|REVOKE_ADMIN}` | The recruiter. For companies that have no admin |
| `GET /audit?entityType=&entityId=&actorId=&before=&limit=` | | `{items: [...], nextBefore}`, newest first. Pass `nextBefore` as `before` for the next page; `limit` is 1–200 (default 50) |

Audit entry: `{id, at, actorId, actorRole, action, entityType, entityId, before, after, requestId}`. Actions so far: `ADMIN_BOOTSTRAPPED`, `COMPANY_CREATED`, `COMPANY_UPDATED`, `RECRUITER_CREATED`, `RECRUITER_DISABLED`, `RECRUITER_ENABLED`, `RECRUITER_PASSWORD_RESET`, `PASSWORD_CHANGED`, `SEEKER_ACCOUNT_DELETED`. The table is append-only: a database trigger rejects `UPDATE` and `DELETE`.

### CV storage (D-82)

| Endpoint | Result |
|---|---|
| `GET /admin/cv-storage` | `{available, connected, account, folderUrl, connectedAt, inDrive, waiting, lastError, databaseBytes}`. `waiting` counts CV files still in the database |
| `POST /admin/cv-storage/connect` | `{url}`: Google's consent page. Google returns to the shared Drive callback, which redirects to `/#/admin?storage=connected\|wrong-account\|denied\|failed` |

A CV link answers `503 CV_TEMPORARILY_UNAVAILABLE` when the file is in Drive and Google can't be reached.

## Companies and team (D-72)

All under `/api/v1/company`, for RECRUITER and ADMIN.

| Method & path | Body | Result |
|---|---|---|
| `GET /directory?q=` | | Approved, active companies to ask to join: `[{id, name, website}]` |
| `POST /register` | `{name, website, jobTitle?}` | `membership`. The company is `PENDING` until the platform admin approves; the caller is its company admin |
| `POST /join` | `{companyId, jobTitle?}` | `membership` with `status: PENDING`. Company admins are notified |
| `DELETE /request` | | Withdraws an unanswered request |
| `GET /team` | | Company admins only: `{companyName, website, members: [{userId, name, email, jobTitle, status, companyAdmin, requestedAt, lastLoginAt}]}` |
| `PATCH /` | `{website}` | The team |
| `POST /team/{userId}` | `{decision: APPROVE\|REJECT\|REMOVE\|MAKE_ADMIN\|REVOKE_ADMIN}` | The member. The last admin can't be removed or demoted |

### Google Drive copy (D-76)

| Method & path | Result |
|---|---|
| `GET /company/google-drive` | `{available, connected, account, folderUrl, connectedAt, copied, waiting, failed, lastError}` |
| `POST /company/google-drive/connect` | `{url}`: Google's consent page. Company admins only |
| `GET /integrations/google-drive/callback` (public) | Google returns here; redirects to `/#/recruiter/company?drive=connected\|cancelled\|expired\|denied\|failed` |
| `POST /company/google-drive/disconnect` · `/copy-earlier` | The status. Copy-earlier queues every CV from before the connection |

## Drive day and results (recruiter, D-73)

| Method & path | Body | Result |
|---|---|---|
| `PUT /recruiter/enrollments/{id}/check-in` | `{arrived: true\|false}` | The enrollee. Confirmed candidates only |
| `GET /recruiter/drives/{id}/tokens/{n}` | | The enrollee with token `n`, or `404 TOKEN_NOT_FOUND` |
| `PATCH /recruiter/enrollments/{id}/assessment` | `{rating 1-5?, panelNote?, outcome: SELECTED\|ON_HOLD\|NOT_SELECTED?, outcomeNote?, clearRating?, clearOutcome?}` | The enrollee. After results are published, a changed outcome notifies the candidate |
| `GET /recruiter/drives/{id}/results` | | `{publishedAt, pendingDecisions, roles: [{roleName, openings, confirmed, checkedIn, selected, onHold, notSelected}], selected: [{tokenNo, name, roleName, rating, note}]}` |
| `POST /recruiter/drives/{id}/results/publish` | | The results; everyone with an outcome is notified |
| `GET /recruiter/drives/{id}/export.csv` | | Every enrolment as CSV (Excel-ready). Contact details only for selected candidates |

Enrollees now carry `day: {tokenNo, checkedInAt, rating, panelNote, outcome, outcomeNote}`. A seeker's enrolment carries `tokenNo`, `checkedIn`, and `result` and `resultNote` once results are published. Drives have `whatToBring`, `selectionProcess`, `contactNote`, `mapUrl` (all optional) and `resultsPublishedAt`.

## CV bank (recruiter, D-75)

`GET /recruiter/cv-bank?q=java "spring boot" -intern&selectedOnly=false&limit=50` → `{query, total, candidates: [{seekerId, enrollmentId, name, degree, branch, batchYear, aggregatePct, city, experienceMonths, skills, snippet, driveId, driveTitle, driveStartsAt, lastStatus, lastOutcome, drivesApplied}]}`. In `snippet`, matched words are wrapped in `« »`. Open a CV with the existing `GET /recruiter/enrollments/{enrollmentId}/cv-url`.

## Public pages (D-78)

- `GET /api/v1/public/drives?q=&city=&kind=DRIVE|JOB|ALL` lists open drives and jobs (drives only when `kind` is left out) for anyone, signed in or not (D-81). `q` matches the drive's title, company or a role; `city` is a city code. Soonest first.
- `GET /api/v1/public/drives/{id}` returns a published drive (same shape as for recruiters, without private data). Drafts, unknown ids and postings of a paused company (D-85) get `404`.
- `GET /d/{id}` returns the share page: HTML with Open Graph tags for link previews. It forwards the browser to `/#/drive/{id}`.

## Route guards

| Prefix | Role |
|---|---|
| `/admin/**` | ADMIN |
| `/recruiter/**`, `/company/**` | RECRUITER or ADMIN; recruiting also needs an active membership in an approved company |
| `/public/**`, `/auth/**` | anyone |
| `/seeker/**` | SEEKER |
| anything else under `/api/v1` | any signed-in user, except `/auth/**` (public) |
