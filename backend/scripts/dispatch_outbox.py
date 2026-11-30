"""Copia idempotente de eventos PostgreSQL -> MongoDB; ejecutar a intervalos."""
import time
from pymongo import MongoClient, UpdateOne
from app.config import ZONES, mongo_uri
from app.db import connect


def once() -> int:
    sent = 0
    client = MongoClient(mongo_uri(), serverSelectionTimeoutMS=5000)
    coll = client["craftcito_analytics"]["eventos"]
    coll.create_index("event_id", unique=True)
    coll.create_index([("zone", 1), ("created_at", 1)])
    for zone in ZONES:
        with connect(zone) as conn, conn.cursor() as cur:
            cur.execute("SELECT id,tipo,payload FROM eventos_outbox WHERE enviado_en IS NULL ORDER BY id LIMIT 100 FOR UPDATE SKIP LOCKED")
            rows = cur.fetchall()
            if not rows:
                continue
            ops = []
            for row in rows:
                event = dict(row["payload"])
                event["type"] = row["tipo"]
                ops.append(UpdateOne({"event_id": event["event_id"]}, {"$setOnInsert": event}, upsert=True))
            coll.bulk_write(ops, ordered=False)
            cur.executemany("UPDATE eventos_outbox SET enviado_en=now() WHERE id=%s", [(r["id"],) for r in rows])
            sent += len(rows)
    client.close()
    return sent

if __name__ == "__main__":
    while True:
        try:
            print(f"Eventos enviados: {once()}", flush=True)
        except Exception as exc:
            print(f"MongoDB no disponible; se reintentará: {exc}", flush=True)
        time.sleep(10)
