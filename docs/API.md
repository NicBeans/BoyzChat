# BoyzChat API Draft

Base URL: `http://your-host:8000`

## Auth

- `POST /auth/register`
  - body: `{ "handle": "nick", "password": "at-least-8", "invite_code": "..." }`
- `POST /auth/login`
  - body: `{ "handle": "nick", "password": "..." }`

Both return `{ "token": "...", "user_id": 1, "handle": "nick" }`.
Use `Authorization: Bearer <token>` for HTTP requests.

## Rooms and messages

- `GET /rooms`
  - returns rooms like `{ "id": 1, "name": "the boys", "profile_picture_url": null, "updated_at": "..." }`
- `PATCH /rooms/{room_id}`
  - member-only group info edit
  - body: `{ "name": "new group name", "profile_picture_url": "https://example.com/avatar.jpg" }`
  - send `profile_picture_url: null` or an empty string to clear the group profile picture
- `GET /rooms/{room_id}/messages?limit=50`
- `POST /rooms/{room_id}/messages`
  - text body: `{ "content": "hello" }`
  - rich media body stores JSON in `content`, e.g. `{ "content": "{\"kind\":\"image\",\"media_url\":\"/uploads/file.jpg\"}" }`

## Media and GIFs

- `POST /uploads?kind=image|video`
  - authenticated `multipart/form-data` with field `file`
  - supports images and videos up to 50 MB
  - returns `{ "kind": "image", "media_url": "/uploads/...", "mime_type": "image/jpeg", "file_name": "...", "size_bytes": 123 }`
- `GET /uploads/{file_name}`
  - static uploaded media file URL
- `GET /gifs/trending?limit=24`
- `GET /gifs/search?q=laugh&limit=24`
  - authenticated GIPHY proxy endpoints
  - require `GIPHY_API_KEY` in server environment
  - return `[{ "id": "...", "title": "...", "media_url": "https://...gif", "preview_url": "https://...tinygif" }]`

## Realtime

WebSocket:

```text
/ws/rooms/{room_id}?token=<token>
```

Send text:

```json
{ "content": "hello" }
```

Send rich media after upload/GIPHY selection:

```json
{ "content": "{\"kind\":\"gif\",\"media_url\":\"https://media.giphy.com/.../giphy.gif\"}" }
```

Receive chat messages:

```json
{ "type": "message", "message": { "id": 1, "room_id": 1, "user_id": 1, "handle": "nick", "content": "hello", "created_at": "..." } }
```

Receive group info updates:

```json
{ "type": "room.updated", "room": { "id": 1, "name": "new group name", "profile_picture_url": "https://example.com/avatar.jpg", "updated_at": "..." }, "updated_by": "nick" }
```
