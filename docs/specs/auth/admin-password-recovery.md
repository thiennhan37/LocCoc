# Admin password change and recovery

## Scope

The admin dashboard supports showing the login password, changing a signed-in administrator's password, and recovering access through a one-time email code. Recovery is available only to active admin accounts with a password credential.

## Flows

- **Show password:** the login form toggles the password field between masked and visible without submitting or persisting it.
- **Change password:** the avatar menu opens a dialog requesting the current password, a new password and confirmation. Auth verifies the current password, enforces the password policy, updates the Argon2id hash, revokes all old sessions, and creates a replacement dashboard session. Auth rotates the HttpOnly refresh cookie and returns no refresh token in JSON.
- **Request recovery:** `POST /auth/forgot-password` accepts an email and sends the same generic recovery email regardless of account eligibility, avoiding account enumeration. It returns a random `requestId` and five-minute expiry. Requests are rate-limited per destination and source IP.
- **Complete recovery:** `POST /auth/reset-password` accepts email, `requestId`, six-digit OTP and a new password. The code is single-use, expires after five minutes, and allows at most five attempts. A successful reset updates the password under an account lock and revokes every active session and refresh token; the admin must sign in again.

## Email delivery and security

Recovery email uses the existing encrypted auth outbox, Kafka OTP topic, notification job store and Brevo sender. The encrypted OTP payload carries a `password_reset` purpose so the email identifies a password-reset request rather than account registration. The code only changes the password if the email belongs to an active administrator with a password credential. Recovery codes and passwords are never placed in logs or browser storage.

Both public recovery endpoints are forwarded by the existing `/auth/*` Gateway route and explicitly allowed through its account-access guard. Auth Service independently validates DTOs and applies rate limits. Responses use `Cache-Control: no-store`.

## Verification

- Unknown and eligible email requests return the same public message shape; only eligible admins enqueue a code.
- A reset code cannot be used with another request ID, replayed, or used after expiration / too many failed attempts.
- Invalid password policy or OTP leaves the stored password unchanged.
- Successful recovery updates the password and revokes all existing sessions and refresh tokens.
- Changing a password from the dashboard rotates the HttpOnly refresh cookie without exposing it in the response body.
