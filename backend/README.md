# ParkMate API

Node.js, Express 5 and TypeScript REST API for the ParkMate Flutter app. Data is stored in Supabase PostgreSQL, holds and payments are handled server-side, and the API is designed to run on Vercel.

Production API: https://parkmate-api.vercel.app — deployed from the `Parkmate` GitHub repository with Root Directory `backend`.

## What it does

- Email/password registration and login with bcrypt hashes and JWT access tokens.
- Parking spot listing, search and filters, plus admin-only create/update/delete.
- Reservations with a 15-minute payment hold and atomic availability updates.
- Server-calculated pricing. Client-supplied prices are ignored.
- Real checkout through Safepay (Pakistan, PKR) or a local mock gateway for development.
- Webhook signature verification, idempotent event processing and server-to-server payment confirmation.
- Automatic refunds when a paid reservation is cancelled, expires or is paid too late.
- A local in-memory mode so the API can run before a database exists.

## Requirements

- Node.js 22 or newer (Node 24/26 works).
- A Supabase project.
- Postman (optional, for endpoint testing).
- DBeaver (optional, for browsing the database).
- A Safepay sandbox account for real checkout testing.

## 1. Create the Supabase project

1. Sign in at https://supabase.com and create a project.
2. Wait until the database status is **Healthy**.
3. Open **Project Settings -> Database -> Connection string** and use the **Session pooler** URI for local setup. It looks like:

   ```text
   postgresql://postgres.PROJECT_REF:PASSWORD@aws-0-REGION.pooler.supabase.com:5432/postgres?sslmode=require
   ```

   Use the session pooler unless your network has IPv6 support. Supabase direct connections are IPv6-only on many projects.
4. Add `?sslmode=require` if the copied URI does not include it.

The tables in `public` have row level security enabled with no policies. Only the API's direct database connection can read or write them. Do not expose `DATABASE_URL` to the Flutter app, Postman collection exports or source control.

### Optional: connect DBeaver

1. Create a **PostgreSQL** connection.
2. Host: the pooler host from the connection string.
3. Port: `5432` (session pooler).
4. Database: `postgres`.
5. Username: `postgres.PROJECT_REF`.
6. Password: the database password.
7. SSL: enable it and set the SSL mode to `require`.
8. Test the connection, then open `public` to see `users`, `parking_spots`, `reservations`, `payments` and `webhook_events`.

Use the direct/session connection in DBeaver. Port `6543` is the transaction pooler intended for serverless requests; it is not ideal for long-lived desktop sessions or schema changes.

If DBeaver reports **Invalid JDBC URL**:

- Do not paste the connection string into the URL field with the password still wrapped in `[ ]`.
- A password containing `@` must be encoded as `%40` inside a URL, or entered in the separate Password field.
- Prefer the separate Host, Port, Database, Username and Password fields shown above.

If the backend reports **tenant/user postgres.PROJECT_REF not found**:

- Open the Supabase dashboard, click **Connect**, and copy the **Session pooler** URI again. Do not guess the `aws-0`/`aws-1` host.
- Confirm the project is not paused or deleted. A paused project must be restored from the dashboard.
- The username must include the exact project ref: `postgres.PROJECT_REF`.

## 2. Configure the backend

```bash
cd backend
cp .env.example .env
npm install
```

Fill in `backend/.env`:

```env
DATABASE_URL=postgresql://postgres.PROJECT_REF:PASSWORD@aws-0-REGION.pooler.supabase.com:5432/postgres?sslmode=require
JWT_SECRET=replace-with-a-long-random-value
FRONTEND_ORIGIN=
PUBLIC_APP_URL=http://localhost:4000
HOLD_MINUTES=15
CURRENCY=PKR
PAYMENT_PROVIDER=mock
MOCK_WEBHOOK_SECRET=mock-webhook-secret
SAFEPAY_SECRET_KEY=
SAFEPAY_API_KEY=
SAFEPAY_WEBHOOK_SECRET=
SAFEPAY_ENVIRONMENT=sandbox
```

If `DATABASE_URL` is empty, the API uses an in-memory store with six seed spots. Data disappears when the process stops.

Apply the schema and optionally create an admin user:

```bash
npm run db:setup
ADMIN_EMAIL=admin@parkmate.pk ADMIN_PASSWORD='change-me-123' ADMIN_NAME='ParkMate Admin' npm run seed
```

`db:setup` is safe to run again. It creates missing tables and only inserts the six demo spots when the table is empty.

Start the API:

```bash
npm run dev
```

Check it at http://localhost:4000/api/health. A database-backed response reports:

```json
{ "status": "ok", "paymentProvider": "mock", "database": "supabase-postgres" }
```

## 3. API endpoints

All request and response bodies are JSON. Authenticated routes need:

```http
Authorization: Bearer <token>
```

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| GET | `/api/health` | No | Health and active storage/payment mode |
| POST | `/api/auth/register` | No | Create an account, returns a JWT |
| POST | `/api/auth/login` | No | Log in, returns a JWT |
| GET | `/api/auth/me` | Yes | Current user |
| GET | `/api/spots` | No | List spots; supports `q`, `covered=true/false`, `maxRate` |
| GET | `/api/spots/:id` | No | One spot |
| POST | `/api/spots` | Admin | Add a parking spot |
| PATCH | `/api/spots/:id` | Admin | Update a spot |
| DELETE | `/api/spots/:id` | Admin | Delete a spot |
| POST | `/api/reservations` | Yes | Create a reservation and hold |
| GET | `/api/reservations/me` | Yes | Current user's reservations |
| GET | `/api/reservations/:id` | Yes | One reservation |
| DELETE | `/api/reservations/:id` | Yes | Cancel and start a refund when paid |
| POST | `/api/payments/checkout` | Yes | Create or reuse a checkout URL |
| GET | `/api/payments/:id/status` | Yes | Verify status with the gateway and settle |
| POST | `/api/payments/webhook` | Signature | Safepay webhook receiver |

### Booking and payment flow

1. `POST /api/reservations` with:

   ```json
   { "spotId": "uuid", "startsAt": "2026-12-07T10:00:00.000Z", "hours": 2 }
   ```

   The server locks the spot row, checks availability, calculates `totalPrice`, decrements availability and creates a `pending_payment` reservation. The hold expires after `HOLD_MINUTES`.

2. `POST /api/payments/checkout` with `{ "reservationId": "uuid" }`. The response includes `checkoutUrl`.

3. Open `checkoutUrl` in the app (WebView) and let the user pay.

4. After returning, call `GET /api/payments/:id/status`. The API asks the gateway for the real status, confirms the amount and currency, and only then marks the reservation `confirmed` and the payment `succeeded`.

5. Cancelling a paid reservation calls the gateway refund endpoint. A late payment that arrives after cancellation or expiry is refunded automatically.

### Mock payment mode

With `PAYMENT_PROVIDER=mock`, the checkout URL is a local test page. Completing it marks the mock tracker paid; no money moves. This is the default for development and tests.

Mock webhooks must include a header:

```text
X-SFPY-SIGNATURE: <hex HMAC-SHA512 of the raw JSON body using MOCK_WEBHOOK_SECRET>
```

## 4. Test with Postman

Import `postman/ParkMate.postman_collection.json`.

1. Set `baseUrl` to `http://localhost:4000` or the deployed URL.
2. Run **Auth -> Register** or **Auth -> Login**. The token is saved automatically.
3. Run **Spots -> List spots**. The first spot ID is saved as `spotId`.
4. Run **Reservations -> Create reservation**. The reservation ID is saved.
5. Run **Payments -> Create checkout**. The payment ID and checkout URL are saved.
6. In mock mode, open the checkout URL, complete the test payment, then run **Payments -> Payment status**.

The collection does not expose the payment tracker or gateway payload. Those stay server-side.

## 5. Deploy to Vercel

1. Push the project to GitHub. The backend can live in a `backend` folder.
2. In Vercel, **Add New -> Project**, import the repository and set **Root Directory** to `backend`.
3. Framework preset: **Express**. Vercel runs `src/server.ts` as the function entry.
4. Add environment variables:

   ```text
   DATABASE_URL=postgresql://postgres.PROJECT_REF:PASSWORD@aws-0-REGION.pooler.supabase.com:6543/postgres?sslmode=require
   JWT_SECRET=<long random value>
   PUBLIC_APP_URL=https://<your-project>.vercel.app
   FRONTEND_ORIGIN=
   HOLD_MINUTES=15
   CURRENCY=PKR
   PAYMENT_PROVIDER=mock
   SAFEPAY_SECRET_KEY=
   SAFEPAY_API_KEY=
   SAFEPAY_WEBHOOK_SECRET=
   SAFEPAY_ENVIRONMENT=sandbox
   ```

   Use the **transaction pooler** (`6543`) for `DATABASE_URL` on Vercel. Serverless functions open many short connections and exhaust direct/session limits.

5. Deploy. Vercel's Express preset runs `src/server.ts` as a single function; no output directory is needed.
6. Verify `https://<your-project>.vercel.app/api/health`, then run the Postman collection against that URL.

`PUBLIC_APP_URL` must be the final Vercel URL before testing payments, because Safepay redirects back to `/api/payments/return/success` or `/api/payments/return/cancel` on that host.

## 6. Safepay setup

1. Create a Safepay merchant account and open the sandbox dashboard.
2. Copy the API key, secret key and webhook secret into `SAFEPAY_API_KEY`, `SAFEPAY_SECRET_KEY` and `SAFEPAY_WEBHOOK_SECRET`.
3. Set `PAYMENT_PROVIDER=safepay` and `SAFEPAY_ENVIRONMENT=sandbox`.
4. Set the webhook URL in the Safepay dashboard to:

   ```text
   https://<your-project>.vercel.app/api/payments/webhook
   ```

5. Subscribe to payment succeeded, failed and refunded events.
6. Verify that the `X-SFPY-SIGNATURE` header is present. The API verifies an HMAC-SHA512 hex digest of the raw request body with the webhook secret and rejects invalid signatures with `401`.
7. Run a sandbox payment, then check that the reservation becomes `confirmed`, the payment becomes `succeeded`, and the webhook event is stored once in `webhook_events`.

Switch `SAFEPAY_ENVIRONMENT` to `live` and replace the keys only when you are ready to accept real payments. Safepay's live API host is `https://api.getsafepay.com`.

## 7. Flutter integration contract

The Flutter app calls the API, not the database. The client flow is implemented in `lib/services/api_client.dart`:

1. The JWT is stored in `flutter_secure_storage` and sent as a Bearer token.
2. Spots load from `GET /api/spots`.
3. Reservations are created with `POST /api/reservations`; the app uses the server-returned `totalPrice`, `expiresAt` and `status`.
4. `POST /api/payments/checkout` returns `checkoutUrl`. The app opens it in the device browser, then polls `GET /api/payments/:id/status` (and rechecks when the app resumes) until the payment leaves `pending`.
5. The reservation list loads from `GET /api/reservations/me`; cancellation uses `DELETE /api/reservations/:id`.
6. Never embed `DATABASE_URL`, `JWT_SECRET`, Safepay keys or the webhook secret in the app.

API base URL defaults to `http://10.0.2.2:4000` on the Android emulator and `http://localhost:4000` on Chrome/desktop. Override it for a physical device or the deployed API:

```bash
flutter run --dart-define=API_BASE_URL=https://your-project.vercel.app
```

Status values the UI must handle:

- Reservation: `pending_payment`, `confirmed`, `cancelled`, `expired`, `completed`.
- Payment: `pending`, `succeeded`, `failed`, `refund_pending`, `refunded`.

## 8. Tests and build

```bash
npm test
npm run build
npm start
```

The Vitest/Supertest suite uses the in-memory store and mock gateway. It covers authentication, admin protection, server-side pricing, last-space concurrency, checkout privacy, webhook verification and idempotency, status checks, cancellation, refunds, late-payment refunds, expiry and amount/currency mismatches.

## Security notes

- `DATABASE_URL`, `JWT_SECRET` and all Safepay secrets are server-only environment variables.
- Prices are always recalculated on the server.
- Payment confirmation requires a successful gateway status with a matching amount and currency.
- Webhook events are idempotent through `webhook_events.event_id`.
- Supabase row level security is enabled on all ParkMate tables and no public policies are defined, so the Supabase Data API cannot access them directly.
- All client-visible payment responses omit the tracker and raw gateway payload.
