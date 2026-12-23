# ADR-025: Admin password recovery with email OTP

Status: Accepted — 2026-12-20

## Context

The admin dashboard had no password visibility toggle, password change action, or recovery flow. Auth Service already owns password hashes and sessions, and email registration already uses a rate-limited, single-use OTP delivered by the encrypted outbox → Kafka → notification worker → Brevo pipeline.

## Decision

Use the existing Auth Service and email OTP delivery pipeline for administrator password recovery. Send the same generic, purpose-labelled OTP email to every valid requested address, so delivery behavior does not reveal account eligibility. Require the email, request ID, OTP and a policy-compliant new password to complete recovery, and only accept it for an active admin account with a password credential.

Hash the new password with the existing Argon2id service while holding an account row lock, then revoke all active sessions and refresh tokens. Require the administrator to sign in again. For an authenticated dashboard password change, rotate the HttpOnly refresh cookie and keep refresh tokens out of JSON responses.

## Consequences

- No new email provider, public notification endpoint, database table or password-reset token format is introduced.
- The encrypted OTP payload distinguishes registration from password recovery so the email copy is accurate.
- Recovery depends on the existing OTP/Kafka/Brevo configuration and inherits its five-minute expiry, five-attempt limit, destination/IP throttles and delivery retry behavior. Requests also send recovery email to unknown addresses, with throttles limiting misuse.
- Successful recovery terminates all current sessions; the user must authenticate again.
