from datetime import datetime
from pydantic import BaseModel, Field


class RegisterRequest(BaseModel):
    handle: str = Field(min_length=2, max_length=32, pattern=r"^[a-zA-Z0-9_\-.]+$")
    password: str = Field(min_length=8, max_length=256)
    invite_code: str = Field(min_length=1, max_length=128)


class LoginRequest(BaseModel):
    handle: str
    password: str


class AuthResponse(BaseModel):
    token: str
    user_id: int
    handle: str


class RoomResponse(BaseModel):
    id: int
    name: str
    profile_picture_url: str | None = None
    updated_at: datetime


class RoomUpdateRequest(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=80)
    profile_picture_url: str | None = Field(default=None, max_length=2048)


class MessageCreate(BaseModel):
    content: str = Field(min_length=1, max_length=4000)


class MessageResponse(BaseModel):
    id: int
    room_id: int
    user_id: int
    handle: str
    content: str
    created_at: datetime


class UploadResponse(BaseModel):
    kind: str
    media_url: str
    mime_type: str
    file_name: str
    size_bytes: int


class GifResult(BaseModel):
    id: str
    title: str
    media_url: str
    preview_url: str


class DeviceTokenRequest(BaseModel):
    token: str = Field(min_length=20, max_length=512)
    platform: str = Field(default="android", min_length=1, max_length=32)


class DeviceTokenResponse(BaseModel):
    token: str
    platform: str
    push_enabled: bool
