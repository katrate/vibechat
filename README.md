# vibechat

Flutter chat app (Vibe Space).

A portrait-locked Flutter app with a dark theme, Riverpod state, Supabase backend, and a few security/utility helpers (input sanitization, password validation, nonce handling, draft storage, logging).

## What it does

- Chat-focused mobile experience.
- Router-based navigation.
- Supabase-backed auth/backend integration.
- Dark, immersive UI with a transparent status bar.

## Stack

- Flutter.
- Riverpod for state.
- Supabase Flutter for backend connectivity.
- Custom router, theme, and core services.

## Get started

```bash
flutter pub get
flutter run
```

You'll need a `.env` with the Supabase URL and anon key before running.

## Project layout

- `lib/core/` — router, theme, security helpers, services.
- `lib/shared/` — shared providers.
- `android/` and `ios/` — platform scaffolding.

## Notes

- This is a personal project. Backend setup, env vars, and any real credentials are your responsibility.
- Security helpers here are scaffolding, not a guarantee; review them before trusting them with anything sensitive.