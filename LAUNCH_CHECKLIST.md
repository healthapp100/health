# Launch checklist — what only you can do

Everything below needs an account, a secret, a dashboard setting or a legal decision that code
cannot make for you. Work top to bottom; items marked **BLOCKER** stop a safe launch.

## 1. Database (Supabase) — BLOCKER

1. Open the Supabase project (region **ap-south-1 / Mumbai**) -> SQL Editor.
2. Confirm migrations `0001`–`0016` are already applied (Table Editor shows `learn_topics`,
   `daily_videos`, `doctor_contact_info`, …). Then run, **in this order**, one file at a time:
   `0017_security_fixes.sql`, `0018_privilege_and_join_link_hardening.sql`,
   `0019_least_privilege_audit_and_dpdp.sql`, `0020_lab_report_storage.sql`,
   `0021_adherence_emergency_bookmarks_chat.sql`.
   (Or `supabase db push` from a machine logged in to the project.)
   - 0018 fixes a live bug where any signed-in user could make themselves `super_admin`.
   - **Deploy the new app build only after these run** — the new app reads tables they create.
3. **Never run `supabase/seed/demo_data.sql` on production.** It is demo data for a throwaway project.
4. Create your first super admin (sign in once with your real email, then run in the SQL editor,
   which is allowed to change roles):
   ```sql
   update public.profiles set role = 'super_admin' where email = 'you@yourcompany.com';
   ```
   From then on, promote/demote people in the app: **Admin -> People**.
5. Paid plan + backups: enable daily backups / Point-in-Time Recovery (Project Settings -> Database ->
   Backups). The free tier has none — losing the database means losing patient data.

## 2. Authentication settings (Supabase dashboard) — BLOCKER

- Authentication -> URL Configuration: **Site URL** = your live web URL. **Redirect URLs** must include
  the web URL and `com.app.healthcare_platform://login-callback/` (used by Google sign-in and the
  password-reset email on phones).
- Authentication -> Providers -> Email: enable **Confirm email**, set minimum password length to **8**,
  enable leaked-password protection if your plan has it.
- Authentication -> Providers -> Google: paste your Google Cloud OAuth client ID/secret (create an OAuth
  client; add the Supabase callback URL it shows you as an authorised redirect URI).
- Authentication -> Providers -> Phone (SMS): needs an Indian **DLT-registered** SMS provider (e.g.
  MSG91) — see BLUEPRINT.md §2.3. Until that is done, patients sign in with email or Google; the phone
  option will show a friendly "try email" message.
- Authentication -> Rate Limits: keep OTP/email send limits low; turn on CAPTCHA (hCaptcha/Turnstile)
  for sign-up if you see abuse.
- Edit the email templates (Magic Link / Reset Password) so they carry your product name.

## 3. Secrets and deployment

- GitHub repo -> Settings -> Secrets: `SUPABASE_URL`, `SUPABASE_ANON_KEY` (the **anon/publishable**
  key only — never the `service_role` key), `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`.
- Web: pushing to `main` deploys to Cloudflare Pages project `healthapp100` (`web-deploy.yml`). Add your
  custom domain there and use it as the Supabase Site URL. Turn on HTTPS-only + HSTS in Cloudflare.
- Local `apps/mobile/.env` must point at the **production** project for store builds.

## 4. App identity — decide before the first store upload (permanent afterwards)

- Android `applicationId` is `com.app.healthcare_platform` (apps/mobile/android/app/build.gradle.kts).
  If you want your own company id, change it **now**, plus: the iOS bundle id, `BUNDLE_ID` in
  `codemagic.yaml`, `AuthService.mobileRedirectUrl`, the Android `<data android:scheme>` and iOS
  `CFBundleURLSchemes`, and the Supabase Redirect URL above.

## 4a. Brand and design — decide before launch

- **App name.** "Healthcare Platform" is a working title. Change `appName` in
  `apps/mobile/lib/core/brand.dart`, then the web `<title>`/`manifest.json`, Android `android:label`,
  iOS `CFBundleDisplayName`, and the store listings. The wordmark uses the first word of the name.
- **Fonts.** Fraunces and Hanken Grotesk load from Google Fonts at runtime (package `google_fonts`).
  This sends each visitor's IP to Google and needs a connection on first launch; the app falls back
  to the system font if blocked. For a stricter privacy/offline posture, download the two OFL font
  families into `apps/mobile/assets/google_fonts/` and declare them in `pubspec.yaml`
  (the package then uses the bundled files automatically).
- **App icon** is a new pine tile with a pulse line (regenerate with the script in the project history
  or replace `assets/icon/icon.png`, then `dart run flutter_launcher_icons`).
- **Visually review every screen yourself** on a phone and a desktop window, in light and dark mode.
  Nothing in this repo has been screenshot-tested; see DESIGN.md for the rules to hold new screens to.

## 5. Android release (Play Store)

1. Create a signing key once and **back it up somewhere safe** (lose it = cannot update the app):
   ```bash
   keytool -genkey -v -keystore ~/healthcare-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. Create `apps/mobile/android/key.properties` (gitignored):
   ```
   storePassword=...
   keyPassword=...
   keyAlias=upload
   storeFile=/absolute/path/to/healthcare-upload.jks
   ```
3. Build: `cd apps/mobile && flutter build appbundle --release` -> upload the `.aab`.
4. Play Console: an **organisation** developer account is required for health apps; complete the
   Health apps declaration, Data safety form (health data, phone/email, account deletion = in-app),
   content rating, a hosted privacy-policy URL, and add a reviewer demo account.
5. This machine could not run Gradle (sandbox loopback restriction) — run the build on your own
   terminal or CI and test the release APK on a real phone before submitting.

## 6. iOS release (App Store)

- Apple Developer Program as an **organisation** (BLOCKER for health apps, Guideline 5.1.1(ix)).
- Codemagic: connect the repo, add the `ios_credentials` group (App Store Connect API key), set the
  real `BUNDLE_ID`. Build runs on push to `main`.
- App Privacy "nutrition label", demo reviewer account, and the medical-device assessment answer.

## 7. Legal — BLOCKER for real patients

- `docs/privacy-notice-draft.md` / the in-app Privacy Policy screen still show a "draft, pending legal
  review" banner. Fill in: company name & address, Grievance Officer name/contact, retention periods,
  and have an Indian healthcare/tech lawyer review it plus Terms of Service (BLUEPRINT.md §3).
  Then remove the draft banner in `privacy_policy_screen.dart` and bump
  `ConsentService.currentPolicyVersion` so everyone re-consents.
- Doctor Calls ToS (intermediary safe-harbour), Monitoring-calls scope, and any medicine-sale plans
  need counsel — see BLUEPRINT.md §3.2–3.5.
- Health content must carry the disclaimer (already added to articles, topics and Medicines).

## 8. Day-one operations

- **Onboard providers:** Admin -> People -> Provider verification -> *Add provider* (register their
  credentials) -> *Approve*. Only approved providers appear to patients for booking. The provider's
  profile needs a full name and a doctor/nutritionist/lab_staff role (People -> Users).
- **Staff roles:** doctors, nutritionists, lab staff and support sign in with the same login screen and
  land in a console showing only their sections (Care, Labs, content…).
- **Content:** author Learn topics, Blogs, Seminars and the Services directories in the admin panel;
  attach lab reports from Labs -> order -> Add result.
- Monitoring/alerting: create a Sentry project (free tier) and wire its DSN; set an uptime check on
  the web URL; keep a written data-breach response plan (DPDP: report to the Board within 72 hours).

## 9. Smoke test after deploying (15 minutes, one per role)

1. Brand-new patient: sign up -> consent screen appears and cannot be skipped -> Home loads.
2. Patient: log a vital, add a medicine reminder (allow notifications), book a doctor, cancel, register
   for a seminar (Join appears), Profile -> Download my data.
3. Admin: People (change a role), provider verification, schedule an appointment, create a lab order and
   attach a PDF, Audit log shows the entries, Dashboard counts load.
4. Doctor: sees only their patients' appointments; patient sees "Join" once confirmed with a link.
5. Anonymous (signed out): `curl https://<project>.supabase.co/rest/v1/profiles` with only the anon key
   returns no rows.

## 10. Not built yet (honest list)

These each need something outside the codebase, so they are not done:

- **Push notifications (FCM):** needs a Firebase project, `google-services.json` / APNs key. Medicine
  reminders already work on-device without it; push is only needed for server-sent alerts.
- **Payments / UPI:** needs a payment-gateway account (Razorpay/Cashfree), KYC and a server-side webhook.
- **ABHA / ABDM health-ID linking:** needs ABDM sandbox onboarding and approval.
- **Wearables / Health Connect sync:** needs Google Health Connect and Apple HealthKit permission
  declarations and store review. The unused `health` plugin was removed on purpose.
- **In-app video calls:** "Join" opens the meeting link staff attach (Meet, Zoom, etc.). A built-in
  call needs a WebRTC provider account.
- **Full UI translation:** the language preference is stored, but strings are English only.
  Translating needs reviewed Hindi/Tamil/Telugu/etc. copy, then `flutter gen-l10n`.
- **Insurance, prescription OCR, SOS dispatch:** the Emergency sheet only opens the phone dialler
  (112 and saved contacts); it does not contact anyone for the user.

Built in the last pass: dose-by-dose medicine tracking with adherence, emergency contacts and medical
ID, saved articles, and per-visit messages between patient and provider.
