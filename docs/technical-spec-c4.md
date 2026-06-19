# BoyzChat Technical Specification (C4 + Sequence Diagrams)

Date: 2026-06-19  
Status: Draft, documents current implementation  
Scope: FastAPI server, Flutter mobile client, Android background realtime service, persistence, media/GIF, push notifications, theming, and deployment.

## 1. Executive summary

BoyzChat is a small self-hosted group chat system. The current architecture is intentionally simple: a single FastAPI server container backed by SQLite and a persistent uploads directory, plus a Flutter mobile app for Android now and iOS later. Realtime chat uses WebSockets. Media uploads are stored on the server filesystem. GIF search/trending is proxied through GIPHY. Push notifications use Firebase Cloud Messaging (FCM) when configured, while Android also runs a native background WebSocket service for local message notifications when the app is not visible.

## 2. Goals and non-goals

### Goals

- Invite-code based registration and password login.
- Bearer-session authenticated HTTP API.
- Default private room membership for new users.
- Message history and realtime WebSocket delivery.
- Text, image, video, camera photo, and GIF messages.
- Editable group name and group profile picture URL/upload path.
- Android notification support via FCM and background realtime service.
- Local theme presets plus user-customizable core theme colors.
- Simple Docker deployment on a small Linux VM.

### Current non-goals / gaps

- End-to-end encryption.
- Multi-room management UI or invite administration endpoints.
- Horizontal scaling of WebSocket fanout across multiple server instances.
- Production-grade rate limiting/moderation/auditing.
- Full iOS native background realtime implementation.
- External object storage for uploads.
- Formal database migrations beyond the current SQLite metadata migration.

## 3. C4 model

The diagrams below use Mermaid's C4 notation where possible. If a renderer lacks C4 support, the same content can be translated directly into Structurizr DSL or PlantUML C4-PlantUML.

### 3.1 Level 1: System context

```mermaid
C4Context
    title BoyzChat - System Context

    Person(user, "BoyzChat user", "Registers, logs in, chats, sends media, edits group info, customizes theme")
    System(boyzchat, "BoyzChat", "Self-hosted private group chat")
    System_Ext(giphy, "GIPHY API", "Trending/search GIF provider")
    System_Ext(fcm, "Firebase Cloud Messaging", "Remote push notification delivery")
    System_Ext(reverseProxy, "TLS reverse proxy", "Optional Caddy/Nginx/Load Balancer in production")

    Rel(user, boyzchat, "Uses mobile app over HTTPS/WSS or HTTP/WS in development")
    Rel(boyzchat, giphy, "Fetches GIF metadata", "HTTPS")
    Rel(boyzchat, fcm, "Sends push notifications", "Firebase Admin SDK")
    Rel(reverseProxy, boyzchat, "Forwards HTTP and WebSocket traffic", "HTTP/WS")
```

### 3.2 Level 2: Container view

```mermaid
C4Container
    title BoyzChat - Containers

    Person(user, "User")

    Container_Boundary(mobileDevice, "Mobile device") {
        Container(flutterApp, "Flutter mobile app", "Dart/Flutter", "Auth, chat UI, media picker, GIF picker, themes, foreground WebSocket")
        Container(androidSvc, "Android realtime service", "Kotlin/OkHttp", "Background WebSocket listener and local notifications")
        ContainerDb(sharedPrefs, "SharedPreferences", "Device storage", "Server URL, handle, bearer token, theme choice/custom colors")
    }

    Container_Boundary(serverHost, "Server host / Docker") {
        Container(api, "BoyzChat API", "FastAPI/Python", "REST API, WebSocket endpoint, static uploads, business services")
        ContainerDb(sqlite, "SQLite DB", "SQLModel/SQLite", "Users, sessions, rooms, memberships, messages, invites, device tokens")
        ContainerDb(uploads, "Uploads volume", "Filesystem", "Images/videos served under /uploads")
    }

    System_Ext(giphy, "GIPHY API", "GIF provider")
    System_Ext(fcm, "Firebase Cloud Messaging", "Push delivery")

    Rel(user, flutterApp, "Interacts with")
    Rel(flutterApp, sharedPrefs, "Reads/writes local settings")
    Rel(flutterApp, api, "REST + WebSocket", "HTTP(S), WS(S)")
    Rel(flutterApp, androidSvc, "Starts/stops service, app visibility", "MethodChannel")
    Rel(androidSvc, api, "Background room WebSocket", "WS(S)")
    Rel(api, sqlite, "Reads/writes", "SQLModel")
    Rel(api, uploads, "Stores and serves files")
    Rel(api, giphy, "Search/trending proxy", "HTTPS")
    Rel(api, fcm, "Sends push notifications", "Firebase Admin SDK")
```

### 3.3 Level 3: Server component view

```mermaid
C4Component
    title BoyzChat API - Component View

    Container_Boundary(api, "FastAPI application") {
        Component(routes, "Route handlers", "FastAPI", "HTTP endpoints and /ws/rooms/{room_id}")
        Component(auth, "Auth module", "Python", "PBKDF2 password hashing, bearer session lookup")
        Component(chatSvc, "ChatService", "Python", "Register/login, rooms, membership checks, messages, group metadata")
        Component(mediaSvc, "MediaService", "Python", "Upload validation, storage, GIPHY proxy")
        Component(pushSvc, "PushService", "Python", "Device token registration and FCM fanout")
        Component(rtMgr, "ConnectionManager", "Python in-memory", "Room WebSocket connection sets and broadcast")
        Component(dbMod, "DB module", "SQLModel", "Engine/session, init, SQLite metadata migration")
        Component(schemas, "Pydantic schemas", "Pydantic", "Request/response validation")
    }

    ContainerDb(sqlite, "SQLite DB", "SQLite")
    ContainerDb(uploads, "Uploads dir", "Filesystem")
    System_Ext(giphy, "GIPHY API")
    System_Ext(fcm, "Firebase Cloud Messaging")

    Rel(routes, auth, "Depends on current_user")
    Rel(routes, chatSvc, "Delegates business operations")
    Rel(routes, mediaSvc, "Delegates upload/GIF work")
    Rel(routes, pushSvc, "Registers/unregisters device tokens")
    Rel(routes, rtMgr, "Broadcasts messages and room updates")
    Rel(chatSvc, dbMod, "Uses sessions")
    Rel(chatSvc, pushSvc, "Notifies room message after persistence")
    Rel(mediaSvc, uploads, "Writes uploaded media")
    Rel(mediaSvc, giphy, "Fetches GIFs")
    Rel(pushSvc, fcm, "Sends multicast push")
    Rel(dbMod, sqlite, "Persists entities")
```

### 3.4 Level 3: Mobile component view

```mermaid
C4Component
    title Flutter App - Component View

    Container_Boundary(app, "Flutter app") {
        Component(appState, "BoyzChatApp state", "Dart", "Restores and applies theme palette")
        Component(chatState, "ChatScreen state", "Dart", "Auth/session restore, room load, WebSocket, send flows")
        Component(ui, "UI widgets", "Flutter", "Auth form, chat screen, composer, banners, media embeds, theme editor")
        Component(models, "Client models", "Dart", "ChatMessage/GifResult parsing, rich-message JSON decoding")
        Component(httpClient, "HTTP client", "package:http", "REST, multipart uploads")
        Component(wsClient, "WebSocket client", "web_socket_channel", "Foreground realtime")
        Component(fcmClient, "Firebase Messaging", "firebase_messaging", "FCM token and notification-open handling")
        Component(methodChannel, "Realtime MethodChannel", "Flutter platform channel", "Starts/stops Android service and app visibility")
    }

    ContainerDb(sharedPrefs, "SharedPreferences", "Device storage")
    Container(androidSvc, "Android realtime service", "Kotlin")
    Container(api, "BoyzChat API", "FastAPI")

    Rel(appState, sharedPrefs, "Reads theme choice/custom colors")
    Rel(chatState, sharedPrefs, "Reads/writes server URL, handle, token")
    Rel(chatState, httpClient, "Uses")
    Rel(chatState, wsClient, "Uses")
    Rel(chatState, fcmClient, "Uses")
    Rel(chatState, methodChannel, "Uses")
    Rel(ui, chatState, "Invokes actions and observes state")
    Rel(models, ui, "Provides parsed message/GIF data")
    Rel(httpClient, api, "REST")
    Rel(wsClient, api, "WebSocket")
    Rel(methodChannel, androidSvc, "Native bridge")
```

### 3.5 Level 4: Deployment view

```mermaid
C4Deployment
    title BoyzChat - Deployment View

    Deployment_Node(phone, "Android phone/emulator", "Android") {
        Container(flutterApp, "BoyzChat Flutter APK", "Flutter")
        Container(androidSvc, "BoyzChatRealtimeService", "Kotlin service")
        ContainerDb(localPrefs, "SharedPreferences", "Local storage")
    }

    Deployment_Node(vm, "Linux VM / OCI instance", "Docker host") {
        Deployment_Node(docker, "Docker Compose") {
            Container(server, "boyzchat-server", "FastAPI/Uvicorn container")
            ContainerDb(dataVol, "boyzchat_data volume", "SQLite DB + /data/uploads")
        }
        Container(proxy, "Reverse proxy", "Caddy/Nginx/Load balancer", "Recommended TLS termination")
    }

    System_Ext(giphy, "GIPHY API")
    System_Ext(fcm, "Firebase Cloud Messaging")

    Rel(flutterApp, proxy, "HTTPS/WSS in production")
    Rel(proxy, server, "Forwards HTTP + WebSocket upgrade")
    Rel(androidSvc, proxy, "Background WSS")
    Rel(server, dataVol, "Persists DB/uploads")
    Rel(server, giphy, "HTTPS")
    Rel(server, fcm, "HTTPS via Firebase Admin SDK")
```

## 4. Data model

```mermaid
erDiagram
    USER ||--o{ SESSION : owns
    USER ||--o{ MEMBERSHIP : joins
    ROOM ||--o{ MEMBERSHIP : has
    ROOM ||--o{ MESSAGE : contains
    USER ||--o{ MESSAGE : sends
    USER ||--o{ DEVICE_TOKEN : registers
    %% Invite codes are validated during registration; no invite_id is stored on USER.

    USER {
        int id PK
        string handle UK
        string password_hash
        datetime created_at
    }
    SESSION {
        string token PK
        int user_id FK
        datetime created_at
    }
    ROOM {
        int id PK
        string name UK
        string profile_picture_url
        datetime created_at
        datetime updated_at
    }
    MEMBERSHIP {
        int user_id PK,FK
        int room_id PK,FK
        datetime created_at
    }
    MESSAGE {
        int id PK
        int room_id FK
        int user_id FK
        string content
        datetime created_at
    }
    INVITE {
        string code PK
        bool is_active
        datetime created_at
    }
    DEVICE_TOKEN {
        string token PK
        int user_id FK
        string platform
        datetime created_at
        datetime updated_at
    }
```

### Message content format

- Plain text messages store the user text directly in `Message.content`.
- Rich media messages store JSON text in `Message.content`:

```json
{"kind":"image","media_url":"/uploads/example.jpg","mime_type":"image/jpeg","caption":"optional"}
```

Supported current client kinds: `text`, `image`, `video`, `gif`.

## 5. API surface

| Area | Method/path | Auth | Purpose |
| --- | --- | --- | --- |
| Health | `GET /health` | No | Container/app health check |
| Auth | `POST /auth/register` | No | Create user with invite code, join default room, return token |
| Auth | `POST /auth/login` | No | Verify password, create session, return token |
| Rooms | `GET /rooms` | Bearer | List rooms for current user |
| Rooms | `PATCH /rooms/{room_id}` | Bearer | Edit room name/profile picture URL |
| Messages | `GET /rooms/{room_id}/messages?limit=&before_id=` | Bearer | Load message history |
| Messages | `POST /rooms/{room_id}/messages` | Bearer | Create message over HTTP and broadcast |
| Realtime | `WS /ws/rooms/{room_id}?token=` | Token query | Foreground/background realtime messaging |
| Media | `POST /uploads?kind=image\|video` | Bearer | Upload image/video up to 50 MB; `kind` is optional and can be MIME-derived |
| Media | `GET /uploads/{file_name}` | No | Serve uploaded media file |
| GIFs | `GET /gifs/trending?limit=` | Bearer | Fetch trending GIF results via GIPHY |
| GIFs | `GET /gifs/search?q=&limit=` | Bearer | Search GIF results via GIPHY |
| Push | `POST /devices/fcm` | Bearer | Register/update FCM token |
| Push | `POST /devices/fcm/unregister` | Bearer | Remove current FCM token |

## 6. Major feature specifications and sequence diagrams

### 6.1 Registration

Preconditions:
- Server has been initialized and seeded with `INITIAL_INVITE_CODE`.
- User supplies valid handle, password, and invite code.

Postconditions:
- `User`, `Session`, and default `Membership` exist.
- Mobile stores server URL, handle, and bearer token.
- Mobile loads rooms/history and opens realtime connection.

```mermaid
sequenceDiagram
    actor U as User
    participant App as Flutter app
    participant API as FastAPI /auth/register
    participant Chat as ChatService
    participant DB as SQLite

    U->>App: Enter server URL, handle, password, invite
    U->>App: Tap Create account
    App->>API: POST /auth/register
    API->>Chat: register_user(payload)
    Chat->>DB: Validate Invite(code, active)
    Chat->>DB: Check handle uniqueness
    Chat->>DB: Insert User(password_hash)
    Chat->>DB: Add Membership(default room)
    Chat->>DB: Insert Session(token)
    DB-->>Chat: Commit OK
    Chat-->>API: AuthResponse(token, user_id, handle)
    API-->>App: 200 AuthResponse
    App->>App: Save server URL, handle, token
    App->>API: GET /rooms + GET /messages
    App->>API: WS /ws/rooms/{room_id}?token=...
```

### 6.2 Login and saved-session restore

Preconditions:
- User exists.
- For restore, mobile has saved token and server URL in SharedPreferences.

```mermaid
sequenceDiagram
    actor U as User
    participant App as Flutter app
    participant Prefs as SharedPreferences
    participant API as FastAPI
    participant Auth as Auth module
    participant DB as SQLite

    alt Manual login
        U->>App: Enter handle/password
        App->>API: POST /auth/login
        API->>DB: Load User by handle
        API->>Auth: verify_password(password, password_hash)
        API->>DB: Insert Session(token)
        API-->>App: AuthResponse
        App->>Prefs: Save server URL, handle, token
    else App startup restore
        App->>Prefs: Read server URL, handle, token
        App->>API: GET /rooms with Bearer token
        API->>Auth: current_user(Authorization)
        Auth->>DB: Load Session and User
        API-->>App: Rooms or 401
    end

    App->>API: GET /rooms/{room_id}/messages
    App->>API: Open WebSocket
```

### 6.3 Room load, history, and foreground realtime connect

```mermaid
sequenceDiagram
    participant App as Flutter app
    participant API as FastAPI routes
    participant Auth as current_user
    participant Chat as ChatService
    participant RT as ConnectionManager
    participant DB as SQLite
    participant MainActivity as MainActivity
    participant Android as Android realtime service

    App->>API: GET /rooms (Bearer)
    API->>Auth: Validate bearer token
    API->>Chat: list_rooms(user_id)
    Chat->>DB: Query Room join Membership
    API-->>App: Room list

    App->>API: GET /rooms/{room_id}/messages (server default limit=50)
    API->>Chat: list_messages(user_id, room_id)
    Chat->>DB: Check membership + query messages
    API-->>App: Message history

    App->>API: WS /ws/rooms/{room_id}?token=...
    API->>DB: Validate session, user, membership
    API->>RT: connect(room_id, websocket)
    API-->>App: WebSocket accepted

    App->>MainActivity: MethodChannel start(serverUrl, token, roomId, roomName, handle)
    MainActivity->>Android: startService(intent extras)
    Android->>API: Background WS /ws/rooms/{room_id}?token=...
```

### 6.4 Send text message over WebSocket

Preconditions:
- User is authenticated and connected to room WebSocket.
- User is a member of the room.

Postconditions:
- Message is persisted.
- All active room WebSockets receive a `type=message` event.
- FCM push may be sent to other users' registered device tokens.

```mermaid
sequenceDiagram
    actor U as Sender
    participant A1 as Sender Flutter app
    participant WS as FastAPI WebSocket route
    participant Chat as ChatService
    participant DB as SQLite
    participant Push as PushService
    participant FCM as Firebase Cloud Messaging
    participant RT as ConnectionManager
    participant A2 as Other client(s)

    U->>A1: Type text and tap send
    A1->>WS: {content:"hello"}
    WS->>Chat: create_message(user_id, room_id, content, handle)
    Chat->>DB: Check Membership
    Chat->>DB: Insert Message
    Chat->>Push: notify_room_message(message, sender_user_id)
    Push->>DB: Query DeviceToken for other room members
    opt FCM configured and tokens exist
        Push->>FCM: send multicast notification/data
    end
    Chat-->>WS: MessageResponse
    WS->>RT: broadcast(room_id, {type:"message", message})
    RT-->>A1: message event
    RT-->>A2: message event
    A1->>A1: Parse ChatMessage and render bubble
    A2->>A2: Parse ChatMessage and render/notify
```

### 6.5 Send image/video/photo message

Preconditions:
- User is connected and authenticated.
- Client selects an image/video/photo; server classifies it by requested `kind` or MIME type, assigns a safe extension, and enforces <= 50 MB. The server does not inspect media bytes.

```mermaid
sequenceDiagram
    actor U as User
    participant App as Flutter app
    participant API as FastAPI
    participant Media as MediaService
    participant Uploads as /data/uploads
    participant WS as Room WebSocket
    participant Chat as ChatService
    participant RT as ConnectionManager

    U->>App: Pick gallery image/video or take photo
    App->>API: POST /uploads?kind=image|video multipart(file)
    API->>Media: save_upload(file, kind)
    Media->>Media: Classify kind, choose safe suffix, enforce size <= 50 MB
    Media->>Uploads: Write UUID-named file
    Media-->>API: UploadResponse(media_url, mime_type)
    API-->>App: UploadResponse
    App->>WS: {content: JSON.stringify({kind, media_url, mime_type})}
    WS->>Chat: create_message(... rich JSON content ...)
    Chat-->>WS: MessageResponse
    WS->>RT: broadcast message
    RT-->>App: Message event
    App->>App: Render image embed or inline video player
```

### 6.6 GIF search/trending and send GIF

Preconditions:
- `GIPHY_API_KEY` is configured for successful GIF API responses.
- User is authenticated.

```mermaid
sequenceDiagram
    actor U as User
    participant App as Flutter GIF picker
    participant API as FastAPI GIF route
    participant GiphySvc as GiphyService
    participant GIPHY as GIPHY API
    participant WS as Room WebSocket
    participant ChatService as ChatService
    participant RT as ConnectionManager

    U->>App: Open GIF picker
    App->>API: GET /gifs/trending?limit=30
    API->>GiphySvc: trending(limit)
    GiphySvc->>GIPHY: HTTPS /v1/gifs/trending
    GIPHY-->>GiphySvc: GIF data
    GiphySvc-->>API: Normalized GifResult[]
    API-->>App: GifResult[]

    U->>App: Search term
    App->>API: GET /gifs/search?q=term&limit=30
    API->>GiphySvc: search(q, limit)
    GiphySvc->>GIPHY: HTTPS /v1/gifs/search
    GIPHY-->>GiphySvc: GIF data
    GiphySvc-->>API: Normalized GifResult[]
    API-->>App: GifResult[]

    U->>App: Select GIF
    App->>WS: {content: JSON.stringify({kind:"gif", media_url})}
    WS->>ChatService: create_message(... rich JSON content ...)
    ChatService-->>WS: MessageResponse
    WS->>RT: broadcast message
```

### 6.7 Edit group name/profile picture

Preconditions:
- User is authenticated and member of the room.
- `profile_picture_url` is either empty/null, `/uploads/<safe-file>`, or full `http://`/`https://` URL.

```mermaid
sequenceDiagram
    actor U as User
    participant App as Flutter app
    participant API as PATCH /rooms/{room_id}
    participant Chat as ChatService
    participant DB as SQLite
    participant RT as ConnectionManager
    participant Clients as Connected clients

    U->>App: Open Edit group info
    opt New local avatar selected
        App->>API: POST /uploads?kind=image
        API-->>App: UploadResponse(/uploads/file.jpg)
    end
    U->>App: Save name/profile picture
    App->>API: PATCH /rooms/{room_id} {name, profile_picture_url}
    API->>Chat: update_room(user_id, room_id, payload)
    Chat->>DB: Check membership
    Chat->>DB: Validate name uniqueness and profile URL
    Chat->>DB: Update Room(updated_at)
    Chat-->>API: RoomResponse
    API->>RT: broadcast {type:"room.updated", room, updated_by}
    RT-->>Clients: room.updated event
    Clients->>Clients: Update app bar/avatar metadata
    API-->>App: RoomResponse
```

### 6.8 FCM push token lifecycle and server push

Preconditions:
- Firebase is configured on mobile and server.
- User is authenticated.
- OS notification permission is granted where required.

```mermaid
sequenceDiagram
    participant App as Flutter app
    participant Firebase as Firebase Messaging SDK
    participant API as FastAPI /devices/fcm
    participant Push as PushService
    participant DB as SQLite
    participant FCM as Firebase Cloud Messaging
    participant Other as Other user's device

    App->>Firebase: requestPermission + getToken
    Firebase-->>App: FCM registration token
    App->>API: POST /devices/fcm {token, platform:"android"}
    API->>Push: register_token(user_id, token, platform)
    Push->>DB: Insert/update DeviceToken
    API-->>App: {push_enabled:true|false}

    Note over Push,FCM: Later, when another user sends a message
    Push->>DB: Query DeviceToken for room members except sender
    Push->>FCM: send multicast notification/data
    FCM-->>Other: Remote push notification

    App->>API: POST /devices/fcm/unregister on logout
    API->>DB: Delete matching DeviceToken
```

### 6.9 Android background realtime notifications

This is separate from FCM. It keeps an Android service connected to the same room WebSocket and emits a local notification when the app is not visible and the sender is someone else.

```mermaid
sequenceDiagram
    participant App as Flutter app
    participant Channel as MethodChannel
    participant Main as MainActivity
    participant Service as BoyzChatRealtimeService
    participant API as FastAPI WebSocket
    participant OS as Android NotificationManager

    App->>Channel: start(serverUrl, token, roomId, roomName, handle)
    Channel->>Main: Method call start
    Main->>Main: Request POST_NOTIFICATIONS if needed
    Main->>Service: startService(intent extras)
    Service->>API: Open WS /ws/rooms/{room_id}?token=...

    App->>Channel: setAppVisible(false) on pause
    Channel->>Service: appVisible=false

    API-->>Service: {type:"message", message}
    Service->>Service: Ignore if sender == current handle or appVisible
    Service->>OS: show notification(channel boyzchat_messages)

    alt Socket closes/fails
        Service->>Service: schedule reconnect after 3 seconds
        Service->>API: Reopen WebSocket
    end
```

### 6.10 Theme preset and custom theme lifecycle

Theming is local-only and does not touch the server.

```mermaid
sequenceDiagram
    actor U as User
    participant App as BoyzChatApp / ChatScreen
    participant Prefs as SharedPreferences
    participant Theme as Palette functions
    participant UI as Flutter widgets

    App->>Prefs: Restore theme_choice and custom_theme_colors
    Prefs-->>App: Saved values or defaults
    App->>Theme: paletteFor(choice, customColors)
    Theme-->>App: BoyzChatPalette
    App->>UI: Provide palette via inherited _BoyzChatTheme

    U->>UI: Open Theme menu
    alt Preset selected
        UI->>App: applyThemeChoice(classic/ocean/midnight/sunset/blood)
        App->>Prefs: Save theme_choice
    else Custom selected
        U->>UI: Pick core colors / hex values
        UI->>Theme: customPaletteFor(colors) preview
        U->>UI: Save
        UI->>App: applyThemeChoice(custom, colors)
        App->>Prefs: Save theme_choice and custom_theme_colors
    end
    App->>UI: Rebuild MaterialApp and chat surfaces with new palette
```

### 6.11 Logout

```mermaid
sequenceDiagram
    actor U as User
    participant App as Flutter app
    participant API as FastAPI
    participant DB as SQLite
    participant WS as WebSocket
    participant Android as Android service
    participant Prefs as SharedPreferences

    U->>App: Select Logout
    App->>API: POST /devices/fcm/unregister if token registered
    API->>DB: Delete matching DeviceToken
    App->>WS: Close foreground WebSocket
    App->>Android: MethodChannel stop
    App->>Prefs: Remove saved bearer token
    App->>App: Clear in-memory token/messages and show auth screen
```

## 7. Security and privacy design

### Implemented controls

- Passwords hashed with PBKDF2-SHA256 using per-password salt and 210,000 iterations.
- Authenticated REST endpoints use `Authorization: Bearer <token>`.
- WebSocket access validates session token and room membership before accepting.
- Room/message operations enforce membership.
- Registration requires an active invite code.
- Uploads are constrained to image/video classification and 50 MB max size; server assigns safe file suffixes but does not perform deep content inspection.
- Profile picture URL normalization blocks arbitrary relative paths except safe `/uploads/<file>`.
- FCM stale tokens are cleaned up for known invalid-token errors.

### Key risks / recommended improvements

- Bearer tokens currently have no expiry/rotation policy; add expiration and logout/session revocation.
- WebSocket token is passed in the URL query string; prefer short-lived WS token or secure logging configuration in production.
- SQLite and uploads are not encrypted at rest by the app.
- No rate limiting on auth, upload, GIF, or message endpoints.
- No malware scanning or image/video transcoding on uploads.
- No E2E encryption; server can read message content.
- CORS should not be `*` in production.
- HTTP cleartext is only acceptable for local development; production should use HTTPS/WSS.

## 8. Runtime and configuration

Important environment variables:

| Variable | Purpose | Default/example |
| --- | --- | --- |
| `APP_NAME` | App name in health response | `BoyzChat` |
| `DATABASE_URL` | SQLModel database URL | `sqlite:////data/boyzchat.db` |
| `INITIAL_INVITE_CODE` | Seed invite code | Must be changed |
| `DEFAULT_ROOM_NAME` | Auto-created default room | `the boys` |
| `CORS_ORIGINS` | Allowed CORS origins | Set explicit origins in prod |
| `UPLOADS_DIR` | Upload storage path | `/data/uploads` |
| `GIPHY_API_KEY` | Enables GIF proxy endpoints | Empty disables success responses |
| `GIPHY_RATING` | GIPHY rating filter | `pg-13` |
| `PUSH_NOTIFICATIONS_ENABLED` | Server-side FCM switch | `true` |
| `FIREBASE_SERVICE_ACCOUNT_PATH` | Firebase Admin credentials path | `/data/firebase-service-account.json` |
| `FIREBASE_SERVICE_ACCOUNT_JSON` | Firebase Admin credentials JSON | Empty |
| `FIREBASE_PROJECT_ID` | Optional Firebase project override | Empty |

## 9. Operational model

### Local development

- Run server with Docker Compose from repo root.
- Android emulator uses `http://10.0.2.2:8000` to reach host server.
- Flutter commands run from `mobile_flutter/`:
  - `flutter pub get`
  - `flutter analyze`
  - `flutter test`
  - `flutter build apk --debug`

### Production deployment

- Run the server container using `docker compose up -d --build`.
- Keep `/data` persistent through the `boyzchat_data` Docker volume.
- Put Caddy/Nginx/Traefik/load balancer in front for TLS.
- Ensure proxy supports WebSocket upgrade for `/ws/...`.
- Expose 80/443 publicly; keep port 8000 private if using a proxy.
- Back up both SQLite DB and `/data/uploads`.

## 10. Scalability and reliability notes

- Current server is single-instance friendly.
- WebSocket connections are held in process memory (`ConnectionManager.active`), so broadcasts only reach clients connected to the same process.
- For horizontal scale, introduce shared pub/sub such as Redis, Postgres LISTEN/NOTIFY, or a message broker.
- SQLite is acceptable for small deployments; use Postgres for higher concurrency or multi-instance deployments.
- Uploads on local volume are simple; use object storage/CDN for larger deployments.
- Android background service reconnects after 3 seconds on socket close/failure.
- Server FCM sends in chunks of 500 tokens and removes stale tokens for known invalid-token errors.

## 11. Testing strategy

### Existing validation commands

```bash
cd mobile_flutter
flutter analyze
flutter test
flutter build apk --debug
```

### Recommended tests to add

- Server unit tests for auth, invite validation, membership enforcement, upload validation, profile URL normalization.
- Server integration tests for REST + WebSocket message broadcast.
- Mobile widget tests for auth validation, theme selection/custom editor, message rendering.
- Emulator smoke tests for login, send text, upload image, GIF send, theme customization, logout.
- Deployment smoke test: `/health`, `/docs`, WebSocket via reverse proxy, upload retrieval via `/uploads`.

## 12. Traceability: feature-to-code map

| Feature | Server files | Mobile/native files |
| --- | --- | --- |
| Registration/login/session | `server/app/main.py`, `auth.py`, `services/chat_service.py`, `models.py` | `mobile_flutter/lib/main.dart` |
| Room list/history | `main.py`, `services/chat_service.py`, `models.py` | `main.dart`, `chat/models.dart` |
| WebSocket realtime | `main.py`, `realtime.py`, `services/chat_service.py` | `main.dart`, `BoyzChatRealtimeService.kt` |
| Text messages | `services/chat_service.py`, `realtime.py`, `services/push_service.py` | `main.dart`, `chat/models.dart` |
| Upload image/video/photo | `main.py`, `services/media_service.py` | `main.dart`, image/video picker widgets |
| GIF proxy/send | `services/media_service.py`, `schemas.py` | `main.dart`, `chat/models.dart` |
| Group info edit | `main.py`, `services/chat_service.py` | `main.dart`, `_RoomAvatar` |
| Push/notifications | `services/push_service.py`, `models.py` | `main.dart`, `MainActivity.kt`, `BoyzChatRealtimeService.kt` |
| Theme presets/custom colors | N/A local-only | `main.dart`, SharedPreferences |
| Deployment | `docker-compose.yml`, `server/Dockerfile`, `.env.example` | APK build in `mobile_flutter/` |

## 13. Open decisions

1. Should server-side sessions expire automatically? Recommended: yes, add expiry timestamp and refresh/re-login path.
2. Should uploads require authenticated access? Current `/uploads` is public static serving. For private chat, signed URLs or authenticated media routes would improve privacy.
3. Should Android background realtime remain alongside FCM? Current design has both. Decide whether to prefer FCM-only in production to reduce battery/network usage.
4. Should messages move from rich JSON-in-text to typed columns? Current implementation is simple, but typed columns improve validation/querying.
5. Should the app add multi-room creation/invite management? Data model supports rooms/memberships but UI/API are default-room oriented today.
