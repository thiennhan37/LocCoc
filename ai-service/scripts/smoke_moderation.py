"""Run from ai-service with python -m scripts.smoke_moderation LOCAL_MODEL_DIR."""
import gc
import json
import math
import secrets
import sys
import time
from pathlib import Path
from uuid import uuid4

import jwt
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app

EXPECTED_VERSION = "loccoc-hsd-v1.2@visobert-v12-colab-10e-01-epoch-02"
SAMPLES = (
    ("S1", "Ảnh đẹp quá", "CLEAN"),
    ("S2", "Ảnh xấu vãi", "OFFENSIVE"),
    ("S3", "Đồ ngu!", "HATE"),
    ("S4", "Ảnh xấu quá", "CLEAN"),
    ("S5", "Chán chết", "CLEAN"),
    ("S6", "Mày là đồ ngu", "HATE"),
    ("S7", ("hay " * 200).strip(), "CLEAN"),
)


def main(directory: Path):
    token, secret = secrets.token_urlsafe(32), secrets.token_urlsafe(32)
    settings = Settings(
        _env_file=None, MODERATION_MODEL_DIR=directory, AI_SERVICE_TOKEN=token, AI_ACTOR_SECRET=secret,
        SEMANTIC_SEARCH_ENABLED=False, IMAGE_ENHANCEMENT_ENABLED=False,
    )
    path = "/api/v1/moderation/predict"
    baseline = {}
    for load in (1, 2):
        with TestClient(create_app(settings)) as client:
            assert client.post(path, json={"text": "test"}).status_code == 401
            for case, text, label in SAMPLES:
                now = int(time.time())
                claims = dict(sub=str(uuid4()), iss="post-service", aud="loccoc-ai", iat=now,
                              exp=now + 60, jti=str(uuid4()), op="moderation")
                headers = {
                    "x-service-token": token, "x-ai-actor": jwt.encode(claims, secret, algorithm="HS256")
                }
                response = client.post(path, headers=headers, json={"text": text})
                response.raise_for_status()
                result = response.json()
                scores = result["probabilities"]
                assert set(scores) == {"CLEAN", "OFFENSIVE", "HATE"}
                assert all(math.isfinite(p) and 0 <= p <= 1 for p in scores.values())
                assert math.isclose(sum(scores.values()), 1, abs_tol=1e-6)
                assert result["model_version"] == EXPECTED_VERSION
                assert result["label"] == max(scores, key=scores.get) == label
                assert result["truncated"] is (case == "S7")
                if load == 1:
                    baseline[case] = result
                else:
                    assert result == baseline[case], f"{case} changed after reload"
                row = {"load": load, "case_id": case, "text": text, **result}
                if case in {"S3", "S5"}:
                    tokenizer = client.app.state.moderation.tokenizer
                    row["token_ids"] = tokenizer(text)["input_ids"]
                    row["tokens"] = tokenizer.convert_ids_to_tokens(row["token_ids"])
                print(json.dumps(row, ensure_ascii=False), flush=True)
        del client, response
        gc.collect()


if __name__ == "__main__":
    main(Path(sys.argv[1]))
