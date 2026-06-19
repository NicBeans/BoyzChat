from __future__ import annotations

from pathlib import Path
from uuid import uuid4

import httpx
from fastapi import HTTPException, UploadFile, status

from ..config import get_settings
from ..schemas import GifResult, UploadResponse

settings = get_settings()
MAX_UPLOAD_BYTES = 50 * 1024 * 1024
UPLOAD_CHUNK_SIZE = 1024 * 1024
SAFE_SUFFIXES: dict[str, set[str]] = {
    "image": {".avif", ".gif", ".jpeg", ".jpg", ".png", ".webp"},
    "video": {".m4v", ".mov", ".mp4", ".webm"},
}
DEFAULT_SUFFIX = {"image": ".jpg", "video": ".mp4"}
MIME_SUFFIXES = {
    "image/avif": ".avif",
    "image/gif": ".gif",
    "image/jpeg": ".jpg",
    "image/png": ".png",
    "image/webp": ".webp",
    "video/mp4": ".mp4",
    "video/quicktime": ".mov",
    "video/webm": ".webm",
}


class MediaService:
    def __init__(self, uploads_dir: str) -> None:
        self.uploads_dir = Path(uploads_dir)

    def normalize_upload_kind(self, kind: str | None, mime_type: str) -> str:
        requested = (kind or "").strip().lower()
        if requested in {"image", "video"}:
            return requested
        if mime_type.startswith("image/"):
            return "image"
        if mime_type.startswith("video/"):
            return "video"
        raise HTTPException(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            detail="Only image and video uploads are supported",
        )

    def safe_media_suffix(self, filename: str | None, kind: str, mime_type: str) -> str:
        allowed = SAFE_SUFFIXES[kind]
        suffix = Path(filename or "").suffix.lower()
        if suffix in allowed:
            return suffix
        mime_suffix = MIME_SUFFIXES.get(mime_type.lower())
        if mime_suffix in allowed:
            return mime_suffix
        return DEFAULT_SUFFIX[kind]

    async def save_upload(self, file: UploadFile, kind: str | None) -> UploadResponse:
        mime_type = file.content_type or "application/octet-stream"
        normalized_kind = self.normalize_upload_kind(kind, mime_type)
        suffix = self.safe_media_suffix(file.filename, normalized_kind, mime_type)
        file_name = f"{uuid4().hex}{suffix}"
        upload_path = self.uploads_dir / file_name
        upload_path.parent.mkdir(parents=True, exist_ok=True)

        size_bytes = 0
        try:
            with upload_path.open("wb") as target:
                while True:
                    chunk = await file.read(UPLOAD_CHUNK_SIZE)
                    if not chunk:
                        break
                    next_size = size_bytes + len(chunk)
                    if next_size > MAX_UPLOAD_BYTES:
                        raise HTTPException(
                            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                            detail="Upload exceeds 50 MB",
                        )
                    target.write(chunk)
                    size_bytes = next_size
            if size_bytes == 0:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Upload is empty")
        except Exception:
            upload_path.unlink(missing_ok=True)
            raise

        return UploadResponse(
            kind=normalized_kind,
            media_url=f"/uploads/{file_name}",
            mime_type=mime_type,
            file_name=file_name,
            size_bytes=size_bytes,
        )


class GiphyService:
    def __init__(self, api_key: str, rating: str) -> None:
        self.api_key = api_key
        self.rating = rating

    def normalize_result(self, item: dict) -> GifResult | None:
        images = item.get("images") or {}
        original = images.get("original") or {}
        preview = (
            images.get("preview_gif")
            or images.get("fixed_width_downsampled")
            or images.get("fixed_height_small")
            or original
        )
        media_url = str(original.get("url") or "")
        preview_url = str(preview.get("url") or media_url)
        if not media_url or not preview_url:
            return None
        return GifResult(
            id=str(item.get("id", "")),
            title=str(item.get("title") or item.get("slug") or "GIF"),
            media_url=media_url,
            preview_url=preview_url,
        )

    async def _fetch(self, endpoint: str, params: dict[str, str | int]) -> list[dict]:
        async with httpx.AsyncClient(timeout=10) as client:
            response = await client.get(endpoint, params=params)
        if response.status_code >= 300:
            raise HTTPException(status_code=status.HTTP_502_BAD_GATEWAY, detail="GIPHY request failed")
        payload = response.json()
        return list(payload.get("data") or [])

    async def trending(self, limit: int) -> list[GifResult]:
        if not self.api_key:
            raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail="GIPHY API key is not configured")
        params = {"api_key": self.api_key, "limit": limit, "rating": self.rating}
        return [
            result
            for result in (self.normalize_result(item) for item in await self._fetch("https://api.giphy.com/v1/gifs/trending", params))
            if result is not None
        ]

    async def search(self, q: str, limit: int) -> list[GifResult]:
        if not self.api_key:
            raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail="GIPHY API key is not configured")
        params = {"api_key": self.api_key, "q": q, "limit": limit, "rating": self.rating}
        return [
            result
            for result in (self.normalize_result(item) for item in await self._fetch("https://api.giphy.com/v1/gifs/search", params))
            if result is not None
        ]


media_service = MediaService(settings.uploads_dir)
giphy_service = GiphyService(settings.giphy_api_key, settings.giphy_rating)
