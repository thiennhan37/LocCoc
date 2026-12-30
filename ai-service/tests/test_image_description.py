from types import SimpleNamespace
from unittest.mock import AsyncMock

import pytest
from pydantic import ValidationError

from app.services.image_description import Description, describe_image


async def test_description_reserves_ingestion_and_validates_response():
    raw = '{"description":"Xe","subjects":["bicycle"],"objects":[],"categories":["vehicle"]}'
    client = SimpleNamespace(models=SimpleNamespace(generate_content=AsyncMock(return_value=SimpleNamespace(text=raw))))
    quota = SimpleNamespace(reserve=AsyncMock())
    result = await describe_image(client, quota, "fixture", b"fixture-image")
    assert result.subjects == ["bicycle"]
    quota.reserve.assert_awaited_once_with("description")
    client.models.generate_content.assert_awaited_once()


@pytest.mark.parametrize("override", [{"categories": ["unknown"]}, {"subjects": [""]}, {"objects": ["x"]*13}])
def test_invalid_description_rejected(override):
    body = dict(description="Ảnh", subjects=[], categories=[], objects=[])
    with pytest.raises(ValidationError):
        Description.model_validate({**body, **override})
