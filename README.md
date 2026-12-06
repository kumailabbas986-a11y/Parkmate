# smartparkingtry

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

# Smart Parking Finder

The Smart Parking Finder MAD project: a Flutter app plus a Node.js/TypeScript API backed by Supabase PostgreSQL.

## Current state

- Flutter app: real registration/login with stored JWT, live parking spots from the API, search and filters, reservations, payment checkout, payment status polling and cancellation/refunds.
- Backend: authentication, parking spots, reservations, payment holds, Safepay checkout/refunds and webhook processing.
- Database: Supabase PostgreSQL schema and seed data in `backend/src/store/schema.sql`.
- Tests: 14 backend integration tests plus a Postman collection in `backend/postman/`.

The Flutter app is integrated with the API. Maps, live location, production Safepay credentials and the final Play Store release steps remain.

## Backend

See [backend/README.md](backend/README.md) for Supabase, DBeaver, local development, Postman, Vercel and Safepay setup. Quick start:

    cd backend
    cp .env.example .env
    npm install
    npm run db:setup
    npm run dev

Without a `DATABASE_URL`, the API runs against an in-memory store with demo spots and a mock payment gateway.

## Flutter app

Start the backend first, then open this folder in Android Studio or VS Code with Flutter installed and run:

    flutter pub get
    flutter run

API addresses:

- Android emulator: defaults to `http://10.0.2.2:4000`.
- Chrome/desktop: defaults to `http://localhost:4000`.
- Physical phone or deployed backend: pass the URL explicitly.

    flutter run --dart-define=API_BASE_URL=https://your-project.vercel.app

To create an Android release build:

    flutter build apk --release --dart-define=API_BASE_URL=https://your-project.vercel.app

Do not put database or payment secrets in the Flutter app. Debug Android builds allow HTTP for local development; release builds should always use HTTPS.
