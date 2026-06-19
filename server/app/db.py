from contextlib import contextmanager

from sqlmodel import Session, SQLModel, create_engine, select

from .config import get_settings
from .models import Invite, Membership, Room

settings = get_settings()
connect_args = {"check_same_thread": False} if settings.database_url.startswith("sqlite") else {}
engine = create_engine(settings.database_url, connect_args=connect_args)


@contextmanager
def session_scope():
    with Session(engine) as session:
        yield session


def get_session():
    with session_scope() as session:
        yield session


def migrate_sqlite_room_metadata() -> None:
    if not settings.database_url.startswith("sqlite"):
        return

    with engine.begin() as connection:
        columns = {
            row[1]
            for row in connection.exec_driver_sql("PRAGMA table_info(room)")
        }
        if "profile_picture_url" not in columns:
            connection.exec_driver_sql(
                "ALTER TABLE room ADD COLUMN profile_picture_url VARCHAR(2048)"
            )
        if "updated_at" not in columns:
            connection.exec_driver_sql("ALTER TABLE room ADD COLUMN updated_at DATETIME")
        connection.exec_driver_sql(
            "UPDATE room SET updated_at = COALESCE(updated_at, created_at)"
        )


def init_db() -> None:
    SQLModel.metadata.create_all(engine)
    migrate_sqlite_room_metadata()
    with session_scope() as session:
        room = session.exec(select(Room).where(Room.name == settings.default_room_name)).first()
        if not room:
            room = Room(name=settings.default_room_name)
            session.add(room)
        invite = session.get(Invite, settings.initial_invite_code)
        if not invite:
            session.add(Invite(code=settings.initial_invite_code, is_active=True))
        session.commit()


def add_user_to_default_room(session: Session, user_id: int) -> None:
    room = session.exec(select(Room).where(Room.name == settings.default_room_name)).first()
    if room and not session.get(Membership, (user_id, room.id)):
        session.add(Membership(user_id=user_id, room_id=room.id))
