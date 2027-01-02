# LocCoc Admin Dashboard

## Run locally

Start the Auth Service and API Gateway with their configured PostgreSQL/Redis dependencies. The local Gateway listens on port `8080`; its `CORS_ORIGINS` must include `http://localhost:3001`, and Auth Service `ADMIN_DASHBOARD_ORIGINS` must include the same dashboard origin.

Run the dashboard on port `3001`:

```powershell
pnpm --dir admin-dashboard dev -- -p 3001
```

`NEXT_PUBLIC_API_URL` defaults to `http://localhost:8080`. Override it only when the Gateway is listening elsewhere. The command above opens [http://localhost:3001/login](http://localhost:3001/login). The standalone Next.js command defaults to [localhost:3000](http://localhost:3000); from the repository root, `npm run dev:dashboard` uses [localhost:3005](http://localhost:3005).

## Sign-in and session checks

- Sign in with an existing, active Auth account whose role is `admin`. There are no seeded dashboard credentials; use an administrator account provisioned for your environment. Ordinary users are rejected even with a valid password.
- The dashboard keeps its access token in memory. Auth Service sets the dashboard refresh token in an `HttpOnly`, `SameSite=Lax` cookie; browser refresh/logout requests require the configured dashboard `Origin`.
- The dashboard validates the session through Auth Service in the browser. Its Next.js layout does not check for the cookie, because an API on another domain cannot share that cookie with the dashboard host.
- Mobile and other web clients keep using the existing JSON `refreshToken` request/response contract.
- Use the eye control to reveal or mask the login password. Signed-in administrators can change their password from the avatar menu; the current password is required and other sessions are revoked.
- The login page can send a five-minute, single-use password recovery code to an active admin account's email. Recovery uses the existing Auth email-OTP pipeline; see [the password recovery specification](../docs/specs/auth/admin-password-recovery.md).
- After sign-in, reload the page to verify session restoration. Use the avatar menu to log out, then use Back to verify the dashboard stays protected.
- In DevTools, verify the dashboard login and refresh response bodies do not include `refreshToken`; the cookie should be HttpOnly.
- To check error handling, try a wrong password, sign in with a normal user account, and stop the Gateway before attempting to sign in.

After login, `Live Gateway` is selected by default. Choose `Demo Data` only to explore sample values and local-only edits; the dashboard labels those values as demo data.
