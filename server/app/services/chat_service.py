from __future__ import annotations

from urllib.parse import urlparse

from fastapi import HTTPException, status
from sqlmodel import Session, select

from ..auth import hash_password, new_token, verify_password
from ..db import add_user_to_default_room
from ..models import Invite, Membership, Message, Room, Session as AuthSession, User, now_utc
from ..schemas import AuthResponse, LoginRequest, MessageResponse, RegisterRequest, RoomResponse, RoomUpdateRequest
from .push_service import push_service


def room_response(room: Room) -> RoomResponse:
    return RoomResponse(
        id=room.id,
        name=room.name,
        profile_picture_url=room.profile_picture_url,
        updated_at=room.updated_at,
    )


def normalize_profile_picture_url(value: str | None) -> str | None:
    if value is None:
        return None
    text = value.strip()
    if not text:
        return None
    if text.startswith("/uploads/"):
        file_name = text[len("/uploads/") :]
        if file_name and "/" not in file_name and "\\" not in file_name and ".." not in file_name:
            return text
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Profile picture upload path is invalid",
        )
    parsed = urlparse(text)
    if parsed.scheme not in {"http", "https"} or not parsed.netloc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Profile picture must be a BoyzChat upload or a full http:// or https:// URL",
        )
    return text


def require_membership(session: Session, user_id: int, room_id: int) -> None:
    if not session.get(Membership, (user_id, room_id)):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not a room member")


def register_user(session: Session, payload: RegisterRequest) -> AuthResponse:
    invite = session.get(Invite, payload.invite_code)
    if not invite or not invite.is_active:
        raise HTTPException(status_code=400, detail="Invalid invite code")
    existing = session.exec(select(User).where(User.handle == payload.handle)).first()
    if existing:
        raise HTTPException(status_code=409, detail="Handle already taken")
    user = User(handle=payload.handle, password_hash=hash_password(payload.password))
    session.add(user)
    session.flush()
    add_user_to_default_room(session, user.id)
    token = new_token()
    session.add(AuthSession(token=token, user_id=user.id))
    session.commit()
    return AuthResponse(token=token, user_id=user.id, handle=user.handle)


def login_user(session: Session, payload: LoginRequest) -> AuthResponse:
    user = session.exec(select(User).where(User.handle == payload.handle)).first()
    if not user or not verify_password(payload.password, user.password_hash):
        raise HTTPException(status_code=401, detail="Bad handle or password")
    token = new_token()
    session.add(AuthSession(token=token, user_id=user.id))
    session.commit()
    return AuthResponse(token=token, user_id=user.id, handle=user.handle)


def list_rooms(session: Session, user_id: int) -> list[RoomResponse]:
    statement = select(Room).join(Membership).where(Membership.user_id == user_id)
    return [room_response(room) for room in session.exec(statement)]


def update_room(session: Session, user_id: int, room_id: int, payload: RoomUpdateRequest) -> RoomResponse:
    require_membership(session, user_id, room_id)
    room = session.get(Room, room_id)
    if not room:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Room not found")
    if not payload.model_fields_set:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="No room updates provided")

    if "name" in payload.model_fields_set:
        name = (payload.name or "").strip()
        if not name:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Room name is required")
        existing = session.exec(select(Room).where(Room.name == name, Room.id != room_id)).first()
        if existing:
            raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Room name already exists")
        room.name = name

    if "profile_picture_url" in payload.model_fields_set:
        room.profile_picture_url = normalize_profile_picture_url(payload.profile_picture_url)

    room.updated_at = now_utc()
    session.add(room)
    session.commit()
    session.refresh(room)
    return room_response(room)


def message_response(message: Message, handle: str) -> MessageResponse:
    return MessageResponse(
        id=message.id,
        room_id=message.room_id,
        user_id=message.user_id,
        handle=handle or "unknown",
        content=message.content,
        created_at=message.created_at,
    )


def list_messages(
    session: Session,
    user_id: int,
    room_id: int,
    limit: int,
    before_id: int | None,
) -> list[MessageResponse]:
    require_membership(session, user_id, room_id)
    statement = select(Message, User.handle).join(User, Message.user_id == User.id, isouter=True).where(Message.room_id == room_id)
    if before_id is not None:
        statement = statement.where(Message.id < before_id)
    rows = list(session.exec(statement.order_by(Message.id.desc()).limit(limit)))
    rows.reverse()
    return [message_response(message, handle or "unknown") for message, handle in rows]


def create_message(session: Session, user_id: int, room_id: int, content: str, handle: str) -> MessageResponse:
    require_membership(session, user_id, room_id)
    message = Message(room_id=room_id, user_id=user_id, content=content)
    session.add(message)
    session.commit()
    session.refresh(message)
    response = message_response(message, handle)
    push_service.notify_room_message(session, response, sender_user_id=user_id)
    return response


class ChatService:
    """Small service facade that keeps route handlers thin and chat rules together."""

    def register_user(self, session: Session, payload: RegisterRequest) -> AuthResponse:
        return register_user(session, payload)

    def login_user(self, session: Session, payload: LoginRequest) -> AuthResponse:
        return login_user(session, payload)

    def list_rooms(self, session: Session, user_id: int) -> list[RoomResponse]:
        return list_rooms(session, user_id)

    def update_room(self, session: Session, user_id: int, room_id: int, payload: RoomUpdateRequest) -> RoomResponse:
        return update_room(session, user_id, room_id, payload)

    def list_messages(
        self,
        session: Session,
        user_id: int,
        room_id: int,
        limit: int,
        before_id: int | None,
    ) -> list[MessageResponse]:
        return list_messages(session, user_id, room_id, limit, before_id)

    def create_message(self, session: Session, user_id: int, room_id: int, content: str, handle: str) -> MessageResponse:
        return create_message(session, user_id, room_id, content, handle)


chat_service = ChatService()
