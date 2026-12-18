"""Isolated integration fixture: real HTTP/Qdrant/Redis, deterministic provider.
Never import from production. Does not make Gemini calls.
"""

import io
import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from PIL import Image, ImageStat
from app.core.config import Settings
from app.core.errors import SemanticError
from app.main import create_app


class FixtureProvider:
    def __init__(self):
        self.recorded = {}
        if os.environ.get("MOMENT_PILOT_REPLAY") == "1":
            coco = os.environ.get("MOMENT_PILOT_COCO") == "1"
            folder = "coco-gemini" if coco else "moment-dimensions"
            if os.environ.get("MOMENT_PILOT_VAL2017") == "1":
                folder = "coco-val2017"
            path = Path(__file__).resolve().parents[2] / "logs" / folder / "query-pilot-v1.json"
            self.recorded = json.loads(path.read_text("utf-8"))
            if not coco and os.environ.get("MOMENT_PILOT_CHALLENGE") == "1":
                self.recorded.update(json.loads(path.with_name("query-challenge-v1.json").read_text("utf-8")))

    async def close(self):
        pass

    async def embed_query(self, _owner, query):
        if query in self.recorded:
            return self.recorded[query]["translated"]["vector"]
        if "outage" in query:
            raise SemanticError("PROVIDER_UNAVAILABLE")
        return [0.0, 1.0] + [0.0] * 766 if "xanh" in query else [1.0] + [0.0] * 767

    async def embed_image(self, data):
        mean = ImageStat.Stat(Image.open(io.BytesIO(data))).mean
        return [1.0] + [0.0] * 767 if mean[0] > mean[2] else [0.0, 1.0] + [0.0] * 766

    async def describe(self, _data):
        return dict(description="Một chiếc xe đạp", categories=["vehicle"], objects=["bicycle"], subjects=["bicycle"])


class FixtureImageProvider:
    async def close(self):
        pass

    async def enhance(self, data, mime, prompt, sticker):
        output = io.BytesIO()
        image = Image.open(io.BytesIO(data)).convert("RGBA")
        if sticker:
            image.putalpha(128)
        image.save(output, "PNG")
        return output.getvalue()


app = create_app(Settings(), provider=FixtureProvider(), image_provider=FixtureImageProvider())
