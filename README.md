# BoyzChat

Small self-hosted group chat starter. The first server is intentionally lightweight: one FastAPI container with SQLite stored in a Docker volume. That keeps OCI deployment simple and cheap. The mobile draft is Flutter so one codebase can produce Android now and iPhone/iOS later.

## Layout

```text
BoyzChat/
  server/          FastAPI server
  mobile_flutter/  Draft Flutter client source
  docs/            API notes
  docker-compose.yml
  .env.example
```

## Run locally

```bash
cd BoyzChat
cp .env.example .env
# edit INITIAL_INVITE_CODE before exposing this anywhere
docker compose up --build
```

Health check:

```bash
curl http://localhost:8000/health
```

API docs:

```text
http://localhost:8000/docs
```

## Load on a small OCI instance

1. Install Docker Engine + Compose plugin on the OCI VM.
2. Copy this `BoyzChat` directory to the VM.
3. Create config:
   ```bash
   cd BoyzChat
   cp .env.example .env
   nano .env
   ```
4. Start it:
   ```bash
   docker compose up -d --build
   ```
5. Open firewall/security-list port `8000` only if you are not putting it behind Caddy/Nginx/Tailscale.

For production, put TLS in front of it with Caddy/Nginx or an OCI load balancer and change `CORS_ORIGINS` away from `*`.

## Android APK draft

The Flutter Android/iOS project has been generated under `mobile_flutter/`. On this machine Flutter is installed at `~/tools/flutter/bin`, and the Android SDK is configured at `~/tools/android_sdk`.

```bash
cd BoyzChat/mobile_flutter
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

The debug APK is under:

```text
build/app/outputs/flutter-apk/app-debug.apk
```

Android emulator note: use `http://10.0.2.2:8000` to reach a server running on your development machine. On a phone, use the OCI URL or your LAN IP. The draft Android manifest allows cleartext HTTP for early testing; switch to HTTPS/TLS before real use.

## iPhone/iOS build note

The iOS project files exist in `mobile_flutter/ios`, but building an installable `.ipa` requires macOS with Xcode and Apple signing. This Linux host cannot produce an iPhone install file.

On a Mac:

```bash
cd BoyzChat/mobile_flutter
flutter pub get
flutter build ipa --release
```

## MVP features included

- Invite-code registration
- Login with bearer session token
- Mobile form validation and clearer error feedback
- Mobile remembers server URL, handle, and session token for automatic reconnect
- Default private room: `the boys`
- Message history
- WebSocket realtime messages
- Dockerized single-container server

## Not included yet

- Media uploads: photos/videos/GIF/stickers
- Push notifications
- Admin UI/invite management endpoints
- Rate limiting/moderation
- iOS signing/project generation
- End-to-end encryption
