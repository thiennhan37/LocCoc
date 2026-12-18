"""Collect independent predictions on the project's 20 public Unsplash fixtures."""

import asyncio
import hashlib
import json
import sys
import time
from pathlib import Path
from urllib.parse import urlsplit

from redis.asyncio import Redis

AI = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(AI))
from app.core.config import Settings
from app.services.gemini_service import GeminiService
from app.services.image_description import DESCRIPTION_MODEL, describe_image
from app.services.quota import Quota


async def main():
    folder = AI.parent / "logs/moment-dimensions"
    manifest = json.loads((folder / "manifest.json").read_text("utf-8"))
    settings = Settings(_env_file=AI / ".env")
    redis = Redis.from_url(settings.REDIS_URL, socket_connect_timeout=3, socket_timeout=3)
    quota = Quota(settings, redis)
    provider = GeminiService(settings, quota)
    embeddings = "--embeddings" in sys.argv
    output = folder / ("native-images-768.json" if embeddings else "description-pilot-v1.json")
    rows = json.loads(output.read_text("utf-8")) if output.exists() else {}
    try:
        for item in manifest["items"][:20]:
            path = (folder / item["file"]).resolve()
            if path.parent != folder / "photos" or urlsplit(item["source"]).hostname != "images.unsplash.com":
                raise ValueError("Expected public evaluation fixture")
            data = path.read_bytes()
            digest = hashlib.sha256(data).hexdigest()
            if digest != item["sha256"]:
                raise ValueError("Image checksum mismatch")
            if digest in rows:
                continue
            start = time.perf_counter()
            if embeddings:
                if settings.EMBEDDING_DIM != 768:
                    raise ValueError("Expected native 768 profile")
                rows[digest] = dict(vector=await provider.embed_image(data), model=settings.EMBEDDING_PROFILE_ID)
            else:
                description = await describe_image(provider.client, quota, DESCRIPTION_MODEL, data)
                rows[digest] = dict(description=description.model_dump(), model=DESCRIPTION_MODEL)
            rows[digest]["latencyMs"] = round(1000 * (time.perf_counter() - start))
            temp = output.with_suffix(".tmp")
            temp.write_text(json.dumps(rows, ensure_ascii=False, indent=2), "utf-8")
            temp.replace(output)
            print(f"Indexed {len(rows)}/20", flush=True)
            await asyncio.sleep(60 / max(1, settings.GEMINI_INGEST_RPM))
    finally:
        await provider.close()
        await redis.aclose()


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except Exception as err:
        sys.exit(f"Pilot stopped: {type(err).__name__} ({getattr(err, 'code', 'no status')})")
