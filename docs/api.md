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
| `CONFLICT` | 409 | Clashed with existing data; retry |
| `RATE_LIMITED` | 429 | Too many attempts; the `Retry-After` header gives the wait in seconds |
| `OTP_DELIVERY_FAILED` | 503 | The SMS or email provider is down |

Each response carries an `X-Request-Id` header (echoed if the client sent a well-formed one). The same id appears in the server logs.

## Auth

Seekers sign in with a one-time code. Recruiters and admins sign in with email and password; there is no sign-up for them.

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

### `POST /auth/login` (public, staff only)
```json
{ "email": "recruiter@company.com", "password": "…" }
```
→ `200` session. Limits: 10 per account and 30 per IP per 15 min.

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
→ `200` the `user` object above.

## Route guards

| Prefix | Role |
|---|---|
| `/admin/**` | ADMIN |
| `/recruiter/**` | RECRUITER |
| `/seeker/**` | SEEKER |
| anything else under `/api/v1` | any signed-in user, except `/auth/**` (public) |
