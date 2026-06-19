from __future__ import annotations

import json
import logging
from functools import cached_property

from sqlmodel import Session, select

from ..config import get_settings
from ..models import DeviceToken, Membership, Message, Room, User, now_utc
from ..schemas import DeviceTokenResponse, MessageResponse

logger = logging.getLogger(__name__)
settings = get_settings()

INVALID_TOKEN_ERRORS = {
    "UNREGISTERED",
    "INVALID_ARGUMENT",
    "registration-token-not-registered",
    "invalid-registration-token",
}


class PushService:
    @cached_property
    def enabled(self) -> bool:
        return settings.push_notifications_enabled and self._messaging is not None

    @cached_property
    def _messaging(self):
        if not settings.push_notifications_enabled:
            return None
        if not settings.firebase_service_account_path and not settings.firebase_service_account_json:
            logger.info("FCM disabled: no Firebase service account configured")
            return None
        try:
            import firebase_admin
            from firebase_admin import credentials, messaging

            if not firebase_admin._apps:
                if settings.firebase_service_account_json:
                    service_account = json.loads(settings.firebase_service_account_json)
                    cred = credentials.Certificate(service_account)
                else:
                    cred = credentials.Certificate(settings.firebase_service_account_path)
                options = {"projectId": settings.firebase_project_id} if settings.firebase_project_id else None
                firebase_admin.initialize_app(cred, options=options)
            return messaging
        except Exception:
            logger.exception("FCM initialization failed; push notifications disabled")
            return None

    def register_token(self, session: Session, user_id: int, token: str, platform: str) -> DeviceTokenResponse:
        normalized_token = token.strip()
        normalized_platform = platform.strip().lower() or "android"
        existing = session.get(DeviceToken, normalized_token)
        if existing:
            existing.user_id = user_id
            existing.platform = normalized_platform
            existing.updated_at = now_utc()
            session.add(existing)
            device_token = existing
        else:
            device_token = DeviceToken(token=normalized_token, user_id=user_id, platform=normalized_platform)
            session.add(device_token)
        session.commit()
        return DeviceTokenResponse(
            token=device_token.token,
            platform=device_token.platform,
            push_enabled=self.enabled,
        )

    def unregister_token(self, session: Session, user_id: int, token: str) -> DeviceTokenResponse:
        normalized_token = token.strip()
        device_token = session.get(DeviceToken, normalized_token)
        platform = device_token.platform if device_token else "android"
        if device_token and device_token.user_id == user_id:
            session.delete(device_token)
            session.commit()
        return DeviceTokenResponse(token=normalized_token, platform=platform, push_enabled=self.enabled)

    def notify_room_message(self, session: Session, message: MessageResponse, sender_user_id: int) -> None:
        if not self.enabled:
            return
        tokens = self._room_tokens(session, message.room_id, sender_user_id)
        if not tokens:
            return

        room = session.get(Room, message.room_id)
        title = room.name if room else "BoyzChat"
        body = self._notification_body(message.handle, message.content)
        data = {
            "type": "message",
            "room_id": str(message.room_id),
            "message_id": str(message.id),
            "sender_id": str(message.user_id),
            "sender_handle": message.handle,
            "created_at": message.created_at.isoformat(),
        }

        for chunk in self._chunks(tokens, 500):
            self._send_chunk(session, chunk, title, body, data)

    def _room_tokens(self, session: Session, room_id: int, sender_user_id: int) -> list[str]:
        statement = (
            select(DeviceToken.token)
            .join(Membership, DeviceToken.user_id == Membership.user_id)
            .where(Membership.room_id == room_id, DeviceToken.user_id != sender_user_id)
        )
        return list(session.exec(statement))

    def _send_chunk(self, session: Session, tokens: list[str], title: str, body: str, data: dict[str, str]) -> None:
        messaging = self._messaging
        if messaging is None:
            return
        multicast = messaging.MulticastMessage(
            tokens=tokens,
            notification=messaging.Notification(title=title, body=body),
            data=data,
            android=messaging.AndroidConfig(
                priority="high",
                notification=messaging.AndroidNotification(channel_id="boyzchat_messages"),
            ),
        )
        try:
            if hasattr(messaging, "send_each_for_multicast"):
                response = messaging.send_each_for_multicast(multicast)
                responses = response.responses
            else:
                response = messaging.send_multicast(multicast)
                responses = response.responses
        except Exception:
            logger.exception("FCM send failed")
            return

        stale_tokens: list[str] = []
        for token, result in zip(tokens, responses):
            if result.success:
                continue
            error = getattr(result, "exception", None)
            code = getattr(error, "code", "") if error else ""
            logger.warning("FCM send failed for token: %s", code or error)
            if code in INVALID_TOKEN_ERRORS:
                stale_tokens.append(token)
        for token in stale_tokens:
            device_token = session.get(DeviceToken, token)
            if device_token:
                session.delete(device_token)
        if stale_tokens:
            session.commit()

    @staticmethod
    def _notification_body(sender: str, content: str) -> str:
        if not content.strip():
            return f"{sender} sent a message"
        try:
            rich = json.loads(content)
            if isinstance(rich, dict):
                kind = str(rich.get("kind") or "")
                caption = str(rich.get("caption") or "").strip()
                if caption:
                    return f"{sender}: {caption[:160]}"
                if kind == "image":
                    return f"{sender} sent a photo"
                if kind == "video":
                    return f"{sender} sent a video"
                if kind == "gif":
                    return f"{sender} sent a GIF"
        except Exception:
            pass
        return f"{sender}: {content[:160]}"

    @staticmethod
    def _chunks(values: list[str], size: int):
        for index in range(0, len(values), size):
            yield values[index : index + size]


push_service = PushService()
