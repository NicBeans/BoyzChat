from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import Depends, FastAPI, File, Query, UploadFile, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from .auth import current_user
from .config import get_settings
from .db import get_session, init_db, session_scope
from .models import Membership, Session as AuthSession, User
from .realtime import manager
from .schemas import AuthResponse, DeviceTokenRequest, DeviceTokenResponse, GifResult, LoginRequest, MessageCreate, MessageResponse, RegisterRequest, RoomResponse, RoomUpdateRequest, UploadResponse
from .services.chat_service import chat_service
from .services.media_service import giphy_service, media_service
from .services.push_service import push_service

settings = get_settings()
cors_origins = [origin.strip() for origin in settings.cors_origins.split(",") if origin.strip()]


@asynccontextmanager
async def lifespan(app: FastAPI):
    init_db()
    Path(settings.uploads_dir).mkdir(parents=True, exist_ok=True)
    yield


app = FastAPI(title="BoyzChat Server", version="0.1.0", lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origins=cors_origins,
    allow_credentials="*" not in cors_origins,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/health")
def health() -> dict:
    return {"ok": True, "app": settings.app_name}


@app.post("/uploads", response_model=UploadResponse)
async def upload_media(
    kind: str | None = Query(default=None),
    file: UploadFile = File(...),
    user: User = Depends(current_user),
):
    return await media_service.save_upload(file, kind)


@app.get("/gifs/trending", response_model=list[GifResult])
async def gifs_trending(
    limit: int = Query(default=24, ge=1, le=50),
    user: User = Depends(current_user),
):
    return await giphy_service.trending(limit)


@app.get("/gifs/search", response_model=list[GifResult])
async def gifs_search(
    q: str = Query(min_length=1, max_length=80),
    limit: int = Query(default=24, ge=1, le=50),
    user: User = Depends(current_user),
):
    return await giphy_service.search(q, limit)


@app.post("/auth/register", response_model=AuthResponse)
def register(payload: RegisterRequest, session=Depends(get_session)):
    return chat_service.register_user(session, payload)


@app.post("/auth/login", response_model=AuthResponse)
def login(payload: LoginRequest, session=Depends(get_session)):
    return chat_service.login_user(session, payload)


@app.post("/devices/fcm", response_model=DeviceTokenResponse)
def register_fcm_token(
    payload: DeviceTokenRequest,
    user: User = Depends(current_user),
    session=Depends(get_session),
):
    return push_service.register_token(session, user.id, payload.token, payload.platform)


@app.post("/devices/fcm/unregister", response_model=DeviceTokenResponse)
def unregister_fcm_token(
    payload: DeviceTokenRequest,
    user: User = Depends(current_user),
    session=Depends(get_session),
):
    return push_service.unregister_token(session, user.id, payload.token)


@app.get("/rooms", response_model=list[RoomResponse])
def rooms(user: User = Depends(current_user), session=Depends(get_session)):
    return chat_service.list_rooms(session, user.id)


@app.patch("/rooms/{room_id}", response_model=RoomResponse)
async def update_room_route(
    room_id: int,
    payload: RoomUpdateRequest,
    user: User = Depends(current_user),
    session=Depends(get_session),
):
    response = chat_service.update_room(session, user.id, room_id, payload)
    await manager.broadcast(
        room_id,
        {
            "type": "room.updated",
            "room": response.model_dump(mode="json"),
            "updated_by": user.handle,
        },
    )
    return response


@app.get("/rooms/{room_id}/messages", response_model=list[MessageResponse])
def messages(
    room_id: int,
    limit: int = Query(default=50, ge=1, le=200),
    before_id: int | None = None,
    user: User = Depends(current_user),
    session=Depends(get_session),
):
    return chat_service.list_messages(session, user.id, room_id, limit, before_id)


@app.post("/rooms/{room_id}/messages", response_model=MessageResponse)
async def create_message_route(
    room_id: int,
    payload: MessageCreate,
    user: User = Depends(current_user),
    session=Depends(get_session),
):
    response = chat_service.create_message(session, user.id, room_id, payload.content, user.handle)
    await manager.broadcast(room_id, {"type": "message", "message": response.model_dump(mode="json")})
    return response


@app.websocket("/ws/rooms/{room_id}")
async def room_socket(websocket: WebSocket, room_id: int, token: str):
    with session_scope() as session:
        auth_session = session.get(AuthSession, token)
        user = session.get(User, auth_session.user_id) if auth_session else None
        if not auth_session or not user or not session.get(Membership, (auth_session.user_id, room_id)):
            await websocket.close(code=1008)
            return
    await manager.connect(room_id, websocket)
    try:
        while True:
            data = await websocket.receive_json()
            content = str(data.get("content", "")).strip()
            if not content:
                continue
            with session_scope() as session:
                response = chat_service.create_message(session, user.id, room_id, content[:4000], user.handle)
            await manager.broadcast(room_id, {"type": "message", "message": response.model_dump(mode="json")})
    except WebSocketDisconnect:
        manager.disconnect(room_id, websocket)


app.mount("/uploads", StaticFiles(directory=settings.uploads_dir, check_dir=False), name="uploads")
