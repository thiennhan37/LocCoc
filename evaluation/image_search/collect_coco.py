"""Collect Gemini signals only for public COCO128 fixtures, respecting app quotas."""

import asyncio
import hashlib
import json
import sys
import time

from redis.asyncio import Redis

from coco_data import CACHE, PILOT, ROOT, gallery

AI = ROOT / "ai-service"
sys.path.insert(0, str(AI))
from app.core.config import Settings
from app.services.gemini_service import GeminiService
from app.services.image_description import DESCRIPTION_MODEL
from app.services.quota import Quota


def save(path, data):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, allow_nan=False), "utf-8")
    tmp.replace(path)


async def collect(filename, inputs, invoke, rpm):
    path = CACHE / filename
    rows = json.loads(path.read_text("utf-8")) if path.exists() else {}
    for key, value in inputs.items():
        if key in rows:
            continue
        start = time.perf_counter()
        try:
            row = await invoke(value)
        except Exception as exc:
            print(filename, type(exc).__name__, getattr(exc, "code", ""), flush=True)
            return False
        row["latencyMs"] = round(1000 * (time.perf_counter() - start))
        rows[key] = row
        save(path, rows)
        print(filename, len(rows), "/", len(inputs), flush=True)
        if len(rows) < len(inputs):
            await asyncio.sleep(max(0, 62 / rpm - (time.perf_counter() - start)))
    return True


async def main():
    photos, _ = gallery()
    CACHE.mkdir(exist_ok=True)
    items, images = [], {}
    for i, key in enumerate(sorted(photos)[:20]):
        digest = hashlib.sha256(photos[key]).hexdigest()
        images[digest] = photos[key]
        items.append(dict(sha256=digest, label=str(key), caption="",
                          capturedAt=f"2026-12-01T00:00:{i:02d}Z"))
    save(CACHE / "manifest.json", dict(items=items))
    settings = Settings(_env_file=AI / ".env")
    if settings.EMBEDDING_PROFILE_ID != "gemini2-d768-imgv1-queryv1" or not settings.QUERY_TRANSLATION_ENABLED:
        raise ValueError("Expected Gemini 768 with translation enabled")
    redis = Redis.from_url(settings.REDIS_URL, socket_connect_timeout=3, socket_timeout=3)
    quota = Quota(settings, redis)
    provider = GeminiService(settings, quota)
    original = GeminiService(settings.model_copy(update={"QUERY_TRANSLATION_ENABLED": False}), quota)

    async def embed(data):
        return dict(vector=await provider.embed_image(data), model=settings.EMBEDDING_PROFILE_ID)

    async def describe(data):
        return dict(description=(await provider.describe(data)).model_dump(), model=DESCRIPTION_MODEL)

    async def query(text):
        vector, fallback = await provider._query_vector("public-coco", text)
        return dict(translated=dict(vector=vector, fallback=fallback))

    async def raw(text):
        return dict(vector=await original.embed_query("public-coco", text))

    async def queries():
        inputs = {text: text for text in PILOT}
        if not await collect("query-pilot-v1.json", inputs, query, settings.GEMINI_QUERY_RPM // 2):
            return False
        await asyncio.sleep(124 / settings.GEMINI_QUERY_RPM)
        return await collect("original.json", inputs, raw, settings.GEMINI_QUERY_RPM)

    try:
        results = await asyncio.gather(
            collect("native-images-768.json", images, embed, settings.GEMINI_INGEST_RPM),
            collect("description-pilot-v1.json", images, describe,
                    min(settings.GEMINI_INGEST_RPM, settings.GEMINI_DESCRIPTION_RPM)),
            queries(),
        )
        if not all(results):
            sys.exit("Collection incomplete. Successful requests are cached.")
    finally:
        await provider.close()
        await original.close()
        await redis.aclose()


if __name__ == "__main__":
    asyncio.run(main())
