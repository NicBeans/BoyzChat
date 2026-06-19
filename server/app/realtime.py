import json
from collections import defaultdict
from fastapi import WebSocket


class ConnectionManager:
    def __init__(self) -> None:
        self.active: dict[int, set[WebSocket]] = defaultdict(set)

    async def connect(self, room_id: int, websocket: WebSocket) -> None:
        await websocket.accept()
        self.active[room_id].add(websocket)

    def disconnect(self, room_id: int, websocket: WebSocket) -> None:
        self.active[room_id].discard(websocket)

    async def broadcast(self, room_id: int, payload: dict) -> None:
        dead: list[WebSocket] = []
        message = json.dumps(payload, default=str)
        for websocket in list(self.active[room_id]):
            try:
                await websocket.send_text(message)
            except Exception:
                dead.append(websocket)
        for websocket in dead:
            self.disconnect(room_id, websocket)


manager = ConnectionManager()
