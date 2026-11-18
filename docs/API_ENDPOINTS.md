# API endpoints used by the app

The endpoints below are listed in the order a user meets them: sign up, activate, sign in, use the dashboard, stay signed in, sign out, and recover a password.

This page describes what the **app sends and reads**. It was written from the client code (`lib/features/auth/data/auth_repository.dart`, `lib/core/api/api_client.dart`). Fields the app ignores are not listed. The Spring Boot API is the source of truth.

## Basics

| | |
|---|---|
| Base URL | `http://10.0.2.2:8080` (Android emulator), `http://localhost:8080` (everything else). Override with `--dart-define=API_BASE_URL=...` (`lib/core/config/app_config.dart`) |
| Headers | `Content-Type: application/json`, `Accept: application/json` |
| Auth | Endpoints marked **Auth** send `Authorization: Bearer <accessToken>` |
| Timeouts | 10 s to connect, 15 s to receive |

### Errors

Every error body is read as:

```json
{ "code": "VALIDATION_FAILED", "message": "Readable text", "details": { "email": "must be a well-formed email address" } }
```

| Code / status | How the app handles it |
|---|---|
| `VALIDATION_FAILED` | Each `details` entry is shown as `field: message` |
| `ACCOUNT_NOT_ACTIVATED` | The login screen offers to finish activation |
| HTTP `423` + `details.retryAfterSeconds` | The login screen shows a lockout countdown |
| HTTP `401` on an **Auth** endpoint | The app refreshes the session once and retries (see step 8) |
| No response / timeout | The app shows its own `NETWORK_ERROR`: "Cannot reach the server…" |
| Anything else | `message` is shown, or a generic fallback |

---

## 1. Register

`POST /api/v1/auth/register` · Register screen

```json
{ "fullName": "Tariro Chikwanha", "email": "tariro@example.com", "mobile": "+263771234567", "password": "••••••••" }
```

The app ignores the response body. On success it opens the activation screen for that email.

## 2. Verify email

`GET /api/v1/auth/verify-email?token=<token>` · Activation screen

The user pastes the token, or the whole link from the email. The app takes the `token=` query value out of a pasted link. The response body is ignored.

## 3. Verify mobile

`POST /api/v1/auth/verify-mobile` · Activation screen

```json
{ "email": "tariro@example.com", "code": "123456" }
```

`code` is the 6-digit SMS code. The response body is ignored. Activation is complete once both email and mobile are verified.

## 4. Resend activation

`POST /api/v1/auth/resend-activation` · Activation screen, only when asked

```json
{ "email": "tariro@example.com", "channel": "EMAIL" }
```

`channel` is `EMAIL` or `MOBILE`. The response body is ignored.

## 5. Login

`POST /api/v1/auth/login` · Login screen

```json
{ "email": "tariro@example.com", "password": "••••••••" }
```

Response read by the app:

```json
{ "accessToken": "…", "refreshToken": "…" }
```

Both tokens are saved in secure storage (Keychain / Keystore). Expected failures: `ACCOUNT_NOT_ACTIVATED`, and `423` with `retryAfterSeconds` after too many attempts.

## 6. Current user

`GET /api/v1/me` · **Auth** · right after login, and at app start once the session is restored

```json
{
  "id": 1,
  "fullName": "Tariro Chikwanha",
  "email": "tariro@example.com",
  "mobile": "+263771234567",
  "status": "ACTIVE",
  "tier": "…",
  "emailVerified": true,
  "mobileVerified": true
}
```

All fields are required. The profile feeds the dashboard greeting, Settings, and the Airtime tab's mobile number. If this call fails, the user ends up on the login screen.

## 7. Current account

`GET /api/v1/accounts/me` · **Auth** · Home dashboard (right after step 6) and the Send money flow (for "Available …")

```json
{ "accountNumber": "1000234567", "currency": "USD", "status": "ACTIVE", "balance": 500.00 }
```

`balance` is for display only. The app does no money calculations. The dashboard shows the account as active only when `status` is `ACTIVE`.

> Send money is a **preview**. Confirming a transfer calls no endpoint and no money moves.

## 8. Refresh session

`POST /api/v1/auth/refresh` · runs on its own, with no screen

```json
{ "refreshToken": "…" }
```

Response: `{ "accessToken": "…", "refreshToken": "…" }`. Both tokens are replaced, so the API can rotate them.

The app calls it in two situations:

- **App start**: if a refresh token is stored, the splash screen swaps it for new tokens, then calls step 6. This is the silent sign-in.
- **A 401 on any Auth call**: the app refreshes once and retries the original request. If several requests fail together, only one refresh is sent.

The call goes out without the Bearer header and without the retry logic. A `401` here means the session is over: the app deletes its tokens and signs the user out. A network error keeps the tokens so the next launch can try again.

## 9. Logout

`POST /api/v1/auth/logout` · Settings → Sign out

```json
{ "refreshToken": "…" }
```

The app deletes its tokens on this device whatever the response, including when the server can't be reached.

---

## Password recovery

These two are used only from the "Forgot password" link on the login screen.

### 10. Forgot password

`POST /api/v1/auth/forgot-password`

```json
{ "email": "tariro@example.com" }
```

The response body is ignored.

### 11. Reset password

`POST /api/v1/auth/reset-password`

```json
{ "token": "<token from the email>", "newPassword": "••••••••" }
```

As in step 2, the user can paste the token or the whole link. The response body is ignored. The user then signs in again (step 5).
