# Put JobDrives online for the public

This guide sets up the production site on **Render** (the server) and **Neon** (the database), both on free plans, in about 30 minutes. Google sign-in, Google Drive copies and email codes are optional extras, each about 10 minutes. You can add them later.

If Render or Neon asks for a payment card at any step, stop: that is a decision to make first (see [hosting.md](hosting.md)).

## 0. Turn off the old demo

The old `jobdrives-demo` service ran demo mode with published passwords, and its database still has those accounts. In Render, open **jobdrives-demo** → **Settings** → **Suspend service**, or **Delete service**. Leave its Neon database alone, or delete that Neon project once you no longer need it. Production gets a new, empty database.

## 1. A new, empty database on Neon

1. At neon.tech, click **New project**:
   - **Name:** `jobdrives-prod`
   - **Region:** **AWS Asia Pacific (Singapore)**
2. Click **Connect** and copy the connection string. It starts with `postgresql://` and ends with `?sslmode=require`.

Treat this string like a password. Paste it only into Render, never into a chat, an email or the repository.

## 2. The service on Render

1. In Render, click **New** → **Blueprint** and pick the `jobdrives` repository. Render reads `render.yaml` and shows one web service, **jobdrives**.
2. Fill in the values it asks for:

| Setting | What to type |
|---|---|
| `DATABASE_URL` | The Neon string from step 1 |
| `PUBLIC_URL` | `https://jobdrives-sqj9.onrender.com` (the address Render gave the service) |
| `BOOTSTRAP_ADMIN_EMAIL` | The email Adhrit will sign in with |
| `BOOTSTRAP_ADMIN_PASSWORD` | A strong password of at least 10 characters. Keep it in a password manager |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | Leave empty for now (step 4) |

3. Click **Apply**. The first build takes 10 to 15 minutes. When the service shows **Live**, open its address.

Render generates `JWT_SECRET`, `OTP_PEPPER` and `CONNECTOR_KEY` itself. The name **Adhrit** and the company **BhaskyITSolutions** (https://mybitsolutions.com) are already in `render.yaml`.

## 3. First sign-in, and adding Tanuja

1. **Adhrit** signs in with the admin email and password. The admin console opens. **BhaskyITSolutions drives** at the top opens the company's own drives, where Adhrit can post drives as a recruiter.
2. **Tanuja** opens the site and chooses **Create account → Hire for my company**, then signs up. On the company screen she picks **Join a company → BhaskyITSolutions → Ask to join**.
3. **Adhrit** gets a "wants to recruit for BhaskyITSolutions" alert under the bell on the company's drives page. He opens **Company and team** (the building icon) and clicks **Approve** next to Tanuja. Her screen updates by itself within half a minute, and she can create drives straight away.

Anyone else who wants to recruit does the same: join an approved company (its admin approves them), or **Register a company**. A new company appears under **Companies** in Adhrit's admin console as *Waiting for review*, with **Approve** and **Decline** buttons.

## 4. Google sign-in and Google Drive (optional, free)

Both use one OAuth client from Google Cloud. Use the company's Google account.

1. Go to console.cloud.google.com and create a project called `JobDrives`.
2. **APIs & Services → Library**: search for **Google Drive API** and click **Enable**.
3. **APIs & Services → OAuth consent screen** (called *Google Auth Platform* in newer consoles):
   - **App name:** JobDrives. **Support email:** the company's.
   - **Audience:** External.
   - **Authorised domain:** `jobdrives-sqj9.onrender.com` (Google refuses plain `onrender.com`, because Render shares it among many sites), plus `mybitsolutions.com` if you use a custom domain. **Privacy policy link:** `https://jobdrives-sqj9.onrender.com/#/privacy`. **Terms:** `https://jobdrives-sqj9.onrender.com/#/terms`.
   - **Data access / scopes:** add `openid`, `email`, `profile` and `.../auth/drive.file`.
   - **Publish** the app (status **In production**). While it is in *Testing*, only the test users you list can sign in.
   - `drive.file` only lets JobDrives see files it creates itself. Google may still ask to verify the app before showing it to everyone without a warning; sign-in itself needs no review.
4. **APIs & Services → Credentials → Create credentials → OAuth client ID**:
   - **Type:** Web application. **Name:** JobDrives web.
   - **Authorised JavaScript origins:** `https://jobdrives-sqj9.onrender.com`
   - **Authorised redirect URIs:** `https://jobdrives-sqj9.onrender.com/api/v1/integrations/google-drive/callback`
   - Click **Create** and copy the **Client ID** and **Client secret**.
5. In Render → **jobdrives** → **Environment**, set `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET`, then click **Save, rebuild and deploy**.

The sign-in page now shows **Continue with Google**. A company admin can connect the company's Drive under **Company and team → Connect Google Drive**: Google asks once, and the "JobDrives CVs - BhaskyITSolutions" folder appears in that Drive. From then on, every applicant's CV is copied there.

### Keep all CV files in Google Drive (optional, recommended on free hosting)

This moves CV files out of the small Neon database (0.5 GB) into a Google account's 15 GB.

1. Create a new Google account used only for this. CVs can't be switched to another account later.
2. Make sure the consent screen's status is **In production** (step 3 above). In *Testing*, Google ends the connection after 7 days.
3. Sign in to JobDrives as Adhrit, open **Storage** in the admin console, click **Connect Google Drive** and choose the new account.
4. Existing CVs move by themselves, about 20 a minute. The page shows how many are left.

Never delete the "JobDrives CV storage" folder or its files: they are the only copies. If the page shows a problem, click **Reconnect** and choose the same account. Neon may take a while to show the freed space.

## 5. Email codes (optional, recommended)

Without email, people sign up and are signed in at once, but **Forgot password** can't work and email addresses aren't confirmed. To turn codes on with Brevo's free plan (about 300 emails a day):

1. Sign up at brevo.com. Add and verify a sender address, ideally one at mybitsolutions.com.
2. Go to **SMTP & API → SMTP** and copy the login and an SMTP key.
3. In Render → **Environment**, set:

| Key | Value |
|---|---|
| `OTP_EMAIL_SENDER` | `SMTP` |
| `OTP_EMAIL_FROM` | The verified sender, e.g. `no-reply@mybitsolutions.com` |
| `SMTP_HOST` | `smtp-relay.brevo.com` |
| `SMTP_PORT` | `587` |
| `SPRING_MAIL_USERNAME` | The Brevo SMTP login |
| `SPRING_MAIL_PASSWORD` | The Brevo SMTP key |
| `SPRING_MAIL_PROPERTIES_MAIL_SMTP_AUTH` | `true` |
| `SPRING_MAIL_PROPERTIES_MAIL_SMTP_STARTTLS_ENABLE` | `true` |

4. Click **Save, rebuild and deploy**. New accounts now get a 6-digit code to confirm their email, and **Forgot password** sends a reset code. The company's own mailbox works too, if its provider gives SMTP details.

## 6. Your own address (optional, free)

To use, say, `jobdrives.mybitsolutions.com`:
1. In Render → **Settings → Custom domains**, add the address.
2. At the company's domain provider, add the `CNAME` record Render shows. HTTPS is added automatically within minutes.
3. Update `PUBLIC_URL` to the new address. In Google Cloud, add the new origin and redirect URI from step 4.

Share links and QR codes made after that point use the new address. Old `onrender.com` links keep working.

## Updating

Every `git push` to `main` makes Render rebuild and redeploy automatically. The free server sleeps after 15 minutes without visitors, so before a drive opens, visit the site once to wake it, or move to the Starter plan ([hosting.md](hosting.md)).

## The Android app

```powershell
cd mobile; flutter build apk --release --split-per-abi --dart-define=API_BASE_URL=https://jobdrives-sqj9.onrender.com --dart-define=PUBLIC_URL=https://jobdrives-sqj9.onrender.com
```
It is signed with a debug key: fine for sharing directly, not for the Play Store. Google sign-in is web-only for now.
