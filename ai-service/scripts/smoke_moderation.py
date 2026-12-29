"""Run from ai-service with python -m scripts.smoke_moderation LOCAL_MODEL_DIR."""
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


def main(directory: Path):
    token, secret = secrets.token_urlsafe(32), secrets.token_urlsafe(32)
    settings = Settings(
        _env_file=None, MODERATION_MODEL_DIR=directory, AI_SERVICE_TOKEN=token, AI_ACTOR_SECRET=secret
    )
    path = "/api/v1/moderation/predict"
    for _ in range(2):
        with TestClient(create_app(settings)) as client:
            assert client.post(path, json={"text": "test"}).status_code == 401
            now = int(time.time())
            claims = dict(sub=str(uuid4()), iss="post-service", aud="loccoc-ai", iat=now,
                          exp=now + 60, jti=str(uuid4()), op="moderation")
            headers = {"x-service-token": token, "x-ai-actor": jwt.encode(claims, secret, algorithm="HS256")}
            for text, expected_truncated in (
                ("Ảnh đẹp quá", False),
                ("Ảnh hơi tối, mình chưa thích lắm", False),
                ("Mày đúng là đồ vô dụng", False),
                ("hay " * 200, True),
            ):
                response = client.post(path, headers=headers, json={"text": text})
                response.raise_for_status()
                result = response.json()
                scores = result["probabilities"]
                assert set(scores) == {"CLEAN", "OFFENSIVE", "HATE"}
                assert all(0 <= p <= 1 for p in scores.values())
                assert math.isclose(sum(scores.values()), 1, abs_tol=1e-6)
                assert result["label"] == max(scores, key=scores.get)
                assert result["truncated"] is expected_truncated
                print(text[:36], result)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
