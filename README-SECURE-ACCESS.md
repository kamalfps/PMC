# PMC Report Generator — secure access setup

This branch replaces the email/password screen with one four-digit password screen. Either configured code is verified server-side by the Supabase Edge Function; neither code is embedded in the website source. Existing DPR, WPR, MPR and NCR forms, work register, schedule, manpower, materials/equipment, photographs, PDF output, cloud report history and activity log remain in the existing app.

## 1. Database migration

The migration `supabase/migrations/202612100001_pmc_secure_access.sql` has been applied to the PMC Supabase project. It creates the access-attempt table and restricts report access to the dedicated Auth user with the `pmc_access=true` app_metadata claim. Existing report tables and rows are retained.

## 2. Dedicated Supabase Auth identity

A dedicated, non-admin Auth user is required for the PMC app. Its **app_metadata** (not user_metadata) must include:

```json
{ "pmc_access": "true" }
```

Do not use the personal administrator account for this purpose.

## 3. Supabase Edge Function secrets

In Supabase Dashboard → Edge Functions → Secrets, configure these five secrets:

- `PMC_ACCESS_CODE_1` — first four-digit access code
- `PMC_ACCESS_CODE_2` — second four-digit access code
- `PMC_SESSION_EMAIL` — dedicated Auth user's email
- `PMC_SESSION_PASSWORD` — its long random Auth password
- `PMC_RATE_LIMIT_SALT` — a separate long random secret

Supabase supplies `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` to Edge Functions. Never put the service-role key or dedicated Auth password in the website or repository.

## 4. One-time GitHub Actions setup

This repository includes a manual workflow at `.github/workflows/deploy-pmc-access.yml`. In GitHub, open **Settings → Secrets and variables → Actions → New repository secret** and add:

- `SUPABASE_ACCESS_TOKEN` — create a personal access token in the Supabase account settings.
- `SUPABASE_PROJECT_REF` — the project reference for this PMC Supabase project (the part between `/project/` and `/` in its dashboard URL).

Do not add the service-role key, anon key, access codes, or Auth password to GitHub for this deployment workflow.

## 5. Deploy the function from GitHub

Open the repository's **Actions** tab → **Deploy PMC access function** → **Run workflow**. Select branch `feat/secure-pmc-access` and run it. The workflow deploys:

```sh
supabase functions deploy pmc-access --no-verify-jwt
```

Gateway JWT verification is disabled because the password screen calls this function before a user session exists. The function validates the passcode itself, applies database-backed throttling (9 attempts per 15-minute window, followed by a 30-minute block), and then obtains a normal Supabase Auth session for the dedicated app user.

## 6. Test before publishing

Test both codes, an incorrect code, rate limiting, cloud report save/reload, activity history, report deletion, photo persistence and PDF generation. Only merge and publish after those checks pass.

## Security limitations

The two four-digit codes are shared convenience credentials, not individual staff identities. Everyone who unlocks the app shares the same Supabase Auth identity, so logs cannot attribute actions to an individual engineer or distinguish which code was used. Four-digit codes have limited entropy; rate limiting reduces guessing but is not equivalent to individual accounts and MFA. Keep company-sensitive records in the app only after the PMC administrator approves this access model.


## Draft saving and report photographs

The form auto-saves its current fields and selected Daily report photographs in this browser while you work. This protects an unfinished draft on the same browser/device; it is not a cross-device cloud draft. Press **Save** to sync the report and its resized photographs to the Supabase `reports` table. Open a saved report from History to retrieve its saved photographs. Browser storage can still be cleared by the browser or device, so save important reports to the cloud and export periodic backups.

PDF table handling also treats numeric zero values safely and omits truly empty rows/columns.
