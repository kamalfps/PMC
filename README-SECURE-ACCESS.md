# PMC Report Generator — secure access setup

This branch replaces the email/password screen with one four-digit password screen. Either configured code is verified server-side by the Supabase Edge Function; neither code is embedded in the website source. Existing DPR, WPR, MPR and NCR forms, work register, schedule, manpower, materials/equipment, photographs, PDF output, cloud report history and activity log remain in the existing app.

## 1. Back up and apply the database migration

In Supabase Dashboard → SQL Editor, first back up existing report data and inspect the current table definitions. Then run `supabase/migrations/202612100001_pmc_secure_access.sql`.

The migration creates `public.reports` and `public.report_logs` if they do not exist, enables RLS, removes the broad public policies used in the earlier setup, and restricts report access to one dedicated Auth user. CREATE TABLE IF NOT EXISTS preserves existing rows, but it does not alter an existing table whose columns differ from the expected schema. Reconcile any schema differences before applying.

## 2. Create a dedicated Supabase Auth identity

In Supabase Dashboard → Authentication → Users, create one dedicated, non-admin Auth user for this PMC app. Use an administrator-controlled mailbox and a long, randomly generated password. Do not use either four-digit access code as this account password.

Set this user's **app_metadata** (not user_metadata) to include:

```json
{ "pmc_access": "true" }
```

Only this dedicated user should have that claim. The migration's RLS policies require it for report and activity-log access.

## 3. Configure Edge Function secrets

In Supabase Dashboard → Edge Functions → Secrets, set:

- `PMC_ACCESS_CODE_1` — first four-digit access code
- `PMC_ACCESS_CODE_2` — second four-digit access code
- `PMC_SESSION_EMAIL` — dedicated Auth user's email
- `PMC_SESSION_PASSWORD` — its long random Auth password
- `PMC_RATE_LIMIT_SALT` — a separate long random secret

Supabase supplies `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` to Edge Functions. Never put the service-role key or dedicated Auth password in the website or repository.

## 4. Deploy the Edge Function

From the repository root, link the Supabase CLI to the correct project, then deploy:

```sh
supabase functions deploy pmc-access --no-verify-jwt
```

The function is invoked before a user session exists, so gateway JWT verification is disabled for this function. It validates the passcode itself, applies database-backed throttling (9 attempts per 15-minute window, followed by a 30-minute block), and then obtains a normal Supabase Auth session for the dedicated app user.

## 5. Test before publishing

Test both codes, an incorrect code, rate limiting, cloud report save/reload, activity history, report deletion, photo persistence and PDF generation. Only merge and publish after those checks pass.

## Security limitations

The two four-digit codes are shared convenience credentials, not individual staff identities. Everyone who unlocks the app shares the same Supabase Auth identity, so logs cannot attribute actions to an individual engineer or distinguish which code was used. Four-digit codes have limited entropy; rate limiting reduces guessing but is not equivalent to individual accounts and MFA. Keep company-sensitive records in the app only after the PMC administrator approves this access model.
