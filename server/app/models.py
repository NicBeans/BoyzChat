from datetime import datetime, timezone
from typing import Optional
from sqlmodel import Field, SQLModel


def now_utc() -> datetime:
    return datetime.now(timezone.utc)


class User(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    handle: str = Field(index=True, unique=True, min_length=2, max_length=32)
    password_hash: str
    created_at: datetime = Field(default_factory=now_utc)


class Session(SQLModel, table=True):
    token: str = Field(primary_key=True, max_length=128)
    user_id: int = Field(foreign_key="user.id", index=True)
    created_at: datetime = Field(default_factory=now_utc)


class Room(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    name: str = Field(index=True, unique=True, max_length=80)
    profile_picture_url: Optional[str] = Field(default=None, max_length=2048)
    created_at: datetime = Field(default_factory=now_utc)
    updated_at: datetime = Field(default_factory=now_utc)


class Membership(SQLModel, table=True):
    user_id: int = Field(foreign_key="user.id", primary_key=True)
    room_id: int = Field(foreign_key="room.id", primary_key=True)
    created_at: datetime = Field(default_factory=now_utc)


class Message(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    room_id: int = Field(foreign_key="room.id", index=True)
    user_id: int = Field(foreign_key="user.id", index=True)
    content: str = Field(max_length=4000)
    created_at: datetime = Field(default_factory=now_utc, index=True)


class Invite(SQLModel, table=True):
    code: str = Field(primary_key=True, max_length=128)
    is_active: bool = Field(default=True)
    created_at: datetime = Field(default_factory=now_utc)


class DeviceToken(SQLModel, table=True):
    token: str = Field(primary_key=True, max_length=512)
    user_id: int = Field(foreign_key="user.id", index=True)
    platform: str = Field(default="android", max_length=32)
    created_at: datetime = Field(default_factory=now_utc)
    updated_at: datetime = Field(default_factory=now_utc, index=True)
