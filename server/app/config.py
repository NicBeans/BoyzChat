from functools import lru_cache
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    app_name: str = "BoyzChat"
    database_url: str = "sqlite:////data/boyzchat.db"
    initial_invite_code: str = "change-me"
    default_room_name: str = "the boys"
    cors_origins: str = "*"
    uploads_dir: str = "/data/uploads"
    giphy_api_key: str = ""
    giphy_rating: str = "pg-13"
    firebase_service_account_path: str = ""
    firebase_service_account_json: str = ""
    firebase_project_id: str = ""
    push_notifications_enabled: bool = True

    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8")


@lru_cache
def get_settings() -> Settings:
    return Settings()
