"""Capture the native 768 query route and language ablations for the public pilot."""

import asyncio
import json
import sys
import time
from pathlib import Path

from redis.asyncio import Redis

AI = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(AI))
from app.core.config import Settings
from app.services.gemini_service import GeminiService
from app.services.quota import Quota


async def main():
    settings = Settings(_env_file=AI / ".env")
    redis = Redis.from_url(settings.REDIS_URL, socket_connect_timeout=3)
    quota = Quota(settings, redis)
    provider = GeminiService(settings, quota)
    original = GeminiService(settings.model_copy(update={"QUERY_TRANSLATION_ENABLED": False}), quota)
    challenge = "--challenge" in sys.argv
    output = AI.parent / "logs/moment-dimensions" / ("query-challenge-v1.json" if challenge else "query-pilot-v1.json")
    rows = json.loads(output.read_text("utf-8")) if output.exists() else {}
    owner = "public-evaluation"
    try:
        queries = (["ô tô","đồ ăn","phong cảnh","chân dung","tàu ngầm","bàn phím","con voi",
                    "đèn giao thông","trực thăng","đàn violin"] if challenge else
                   ["người", "xe", "xe đạp", "chó", "mèo", "cà phê", "hoa", "tàu vũ trụ",
                    "máy bay", "đàn piano", "phương tiện đường bộ"])
        for query in queries:
            for name, service in ([("translated", provider)] if challenge else [("original", original), ("translated", provider)]):
                row = rows.setdefault(query, {})
                if name in row:
                    continue
                start = time.perf_counter()
                vector, fallback = await service._query_vector(owner, query)
                row[name] = dict(vector=vector, fallback=fallback, latencyMs=round(1000*(time.perf_counter()-start)))
                temp = output.with_suffix(".tmp")
                temp.write_text(json.dumps(rows, ensure_ascii=False), "utf-8")
                temp.replace(output)
                print(query.encode("unicode_escape").decode(), name, fallback, flush=True)
                await asyncio.sleep((1 if name == "original" else 2) * 65 / settings.GEMINI_QUERY_RPM)
    finally:
        await provider.close()
        await original.close()
        await redis.aclose()


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except Exception as err:
        sys.exit(f"Pilot stopped: {type(err).__name__} ({getattr(err, 'code', 'no status')})")
