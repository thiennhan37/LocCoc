"""Cache Gemini signals for the frozen COCO validation set in a separate directory."""

import asyncio
import hashlib
import json
import time

from redis.asyncio import Redis

from collect_coco import AI, DESCRIPTION_MODEL, GeminiService, Quota, Settings, save
from val2017 import DIRECTORY, annotations, cases


async def collect(filename, inputs, invoke, interval):
    path = DIRECTORY / filename
    rows = json.loads(path.read_text("utf-8")) if path.exists() else {}
    pending = [(key, value) for key, value in inputs.items() if key not in rows]
    for key, value in pending:
        for attempt in range(4):
            start = time.perf_counter()
            try:
                result = await invoke(value)
                break
            except Exception as error:
                code = getattr(error, "code", type(error).__name__)
                print(filename, len(rows), code, flush=True)
                if attempt == 3 or code in ("PROVIDER_CONFIGURATION_ERROR", "PROVIDER_QUOTA_EXHAUSTED"):
                    return False
                limited = code in (429, "PROVIDER_RATE_LIMITED")
                await asyncio.sleep(62 if limited else 5 * (attempt + 1))
        result["latencyMs"] = round(1000 * (time.perf_counter() - start))
        rows[key] = result
        save(path, rows)
        if len(rows) % 10 == 0 or len(rows) == len(inputs):
            print(filename, len(rows), "/", len(inputs), flush=True)
        await asyncio.sleep(max(0, interval - (time.perf_counter() - start)))
    return True


async def main():
    items, images = [], {}
    for i, key in enumerate(annotations()):
        data = (DIRECTORY / f"{key:012}.jpg").read_bytes()
        digest = hashlib.sha256(data).hexdigest()
        images[digest] = data
        items.append(dict(label=str(key), sha256=digest, caption="",
                          capturedAt=f"2026-12-01T00:{i//60:02}:{i%60:02}Z"))
    queries = {c["query"]: c["query"] for c in cases()}
    assert len(images) == 160 and len(queries) == 72
    save(DIRECTORY / "manifest.json", dict(items=items))
    # Only this benchmark process gets the temporary local budget.
    settings = Settings(_env_file=AI / ".env", GEMINI_DAILY_REQUEST_CAP=610,
                        GEMINI_DESCRIPTION_DAILY_CAP=210, GEMINI_DESCRIPTION_RPM=30,
                        GEMINI_INGEST_RPM=30, GEMINI_QUERY_RPM=30)
    if settings.EMBEDDING_PROFILE_ID != "gemini2-d768-imgv1-queryv1" or not settings.QUERY_TRANSLATION_ENABLED:
        raise ValueError("Expected the project translation and Gemini 768 profile")
    redis = Redis.from_url(settings.REDIS_URL, socket_connect_timeout=3, socket_timeout=3)
    provider = GeminiService(settings, Quota(settings, redis))

    async def embed(data):
        return dict(vector=await provider.embed_image(data), model=settings.EMBEDDING_PROFILE_ID)

    async def describe(data):
        return dict(description=(await provider.describe(data)).model_dump(), model=DESCRIPTION_MODEL)

    async def query(text):
        vector, fallback = await provider._query_vector("public-coco-val2017", text)
        return dict(translated=dict(vector=vector, fallback=fallback))

    try:
        completed = await asyncio.gather(
            collect("native-images-768.json", images, embed, 2.2),
            collect("description-pilot-v1.json", images, describe, 2.2),
            collect("query-pilot-v1.json", queries, query, 4.5),
        )
        if not all(completed):
            raise SystemExit("Incomplete collection, successful signals cached")
    finally:
        await provider.close()
        await redis.aclose()


if __name__ == "__main__":
    asyncio.run(main())
