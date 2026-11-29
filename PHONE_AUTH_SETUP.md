# PaySaathi phone OTP authentication

This implementation keeps email/password + email OTP login intact and adds a separate phone identity to the existing Supabase Auth user. The profile contact field is not proof of phone ownership. A phone becomes a login identity only after Supabase Auth confirms it.

## Architecture

1. Existing account signs in with its current email and password.
2. In Dashboard → My Profile, user enters an E.164 phone number and chooses **Verify mobile number**.
3. The browser calls `supabase.auth.updateUser({ phone })`. Supabase Auth sends a phone-change OTP through the configured SMS provider, or accepts the configured fixed test OTP for a test number.
4. The user enters the six-digit OTP. The browser calls `supabase.auth.verifyOtp({ phone, token, type: 'phone_change' })`.
5. Only after Auth returns a confirmed phone identity does PaySaathi sync that number to the user's profile using the existing `paysaathi_sync_my_profile` RPC.
6. The login page checks the phone + password in a temporary non-persistent Supabase client, requests an SMS OTP, and verifies it with `type: 'sms'`. The normal persistent app session is created only after successful OTP verification. Email login remains available.

The app never stores or verifies OTPs itself and never exposes provider credentials in browser code.

## Free development / test OTP setup

Supabase Auth supports fixed OTPs for explicitly configured test phone numbers. It skips SMS delivery for those numbers and accepts the configured code. Test numbers also work for phone number changes. The Supabase project still requires Phone Auth and an SMS provider configuration to be enabled.

1. Open the PaySaathi Supabase project: https://supabase.com/dashboard/project/hhqcycwfvxoxjizlbivv/auth/providers
2. Open **Authentication → Sign In / Providers → Phone** and enable the Phone provider.
3. Configure the SMS provider section as required by the dashboard. For a test-only setup, do not add live provider credentials to source code. If the dashboard requires provider credentials to save, use a provider account/test configuration; test numbers themselves do not trigger SMS delivery.
4. Under **Test Phone Numbers and OTPs**, add the exact number you will use, without the plus sign or spaces, followed by a fixed six-digit code. Example format: `919999999999=123456`.
5. Set **Test OTPs Valid Until** to a short development window and save.
6. In PaySaathi, sign into an existing account by email, open **My Profile**, enter the same configured test number in international format (for example `+919999999999`), and press **Verify mobile number**.
7. Enter the configured fixed code. The profile should show **Mobile login verified**.
8. Sign out and test the Mobile login tab with that phone number, the account's existing password, and the same fixed test code.

Important:
- The example number above is only a format example. Replace it with a number reserved for your own test account; do not claim it belongs to a real person.
- A fixed test OTP is not sent to a phone and does not prove that a real user controls that phone. Never use it for public customer verification.
- Test OTPs should be short-lived and removed before public launch. Never publish the code in the app UI or repository for customers.
- Supabase test OTP mappings are configured in the Supabase Auth dashboard; the GitHub repository cannot set this hosted Auth setting.

## Production SMS provider setup

1. Complete provider onboarding and obtain the credentials required by Supabase (for example, Twilio, Vonage, MessageBird/Bird-compatible account, or another supported regional integration).
2. In **Supabase Dashboard → Authentication → Sign In / Providers → Phone**, keep Phone Auth enabled and configure the provider credentials in the dashboard. Secrets belong only in Supabase's protected Auth configuration, never in GitHub, HTML, JavaScript, or chat.
3. Customize the SMS template to include Supabase's OTP variable `{{ .Code }}`.
4. Configure the OTP expiry, send frequency, and global SMS rate limits. Keep the resend cooldown and add CAPTCHA / abuse controls before opening phone login to the public.
5. For India, complete the SMS provider's applicable TRAI DLT registration, sender/header and approved template requirements before sending production authentication traffic. Confirm delivery and pricing with the provider; SMS is not guaranteed to be free.
6. Remove every test-number mapping before public launch. Verify with a real consenting test SIM, then test resend cooldown, invalid code, expired code, duplicate phone number, phone change, account role routing, and email login regression.

Supabase phone authentication guide: https://supabase.com/docs/guides/auth/phone-login
Supabase test auth flows: https://supabase.com/docs/guides/auth/testing-auth-flows

## Operational safeguards

- Test OTPs are development-only and must have an expiry.
- Keep provider credentials server-side in Supabase Auth configuration.
- Never log OTP values or passwords.
- Keep OTP rate limits and CAPTCHA enabled before production.
- A phone profile field alone is not a verified login identity; use `auth.users.phone` and `phone_confirmed_at` as the Auth source of truth.
- Phone numbers can be recycled by carriers. Protect sensitive actions with re-authentication / MFA and offer a secure account recovery process.
- SMS provider charges, delivery limits, sender registration and India DLT compliance are separate from Supabase project pricing.
