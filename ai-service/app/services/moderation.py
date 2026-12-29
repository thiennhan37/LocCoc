import hashlib
from pathlib import Path

from pydantic import BaseModel, Field


class ModerationInput(BaseModel):
    text: str = Field(min_length=1, max_length=1000, pattern=r"\S")


class ModerationModel:
    """Offline inference using the verified ViHSD checkpoint."""

    revision = "a11680d4d8d3b423cdcd859c0ff7daeebec8620e"
    labels = ("CLEAN", "OFFENSIVE", "HATE")
    max_tokens = 128
    file_hashes = {
        "model.safetensors": "dea26fb2127f28f61e5a35187d1b88656d7e32e102d90537e4f192a961e2ac98",
        "config.json": "247555746d6eb7968f5301c44822a550400bb6c81f362e7fdbc018c480f4be0e",
        "sentencepiece.bpe.model": "02aaf05cda4db99e86b7c76eba6258867ce4d043da0fed19c87a7d46c8b53a65",
        "special_tokens_map.json": "06e405a36dfe4b9604f484f6a1e619af1a7f7d09e34a8555eb0b77b66318067f",
        "tokenizer_config.json": "a01b61bae21770afdb367d1987659cde76d8dd618e66e532df830b9ab84e0a64",
    }

    def __init__(self, directory: Path):
        from transformers import AutoModelForSequenceClassification, AutoTokenizer

        for filename, expected in self.file_hashes.items():
            with (directory / filename).open("rb") as artifact:
                if hashlib.file_digest(artifact, "sha256").hexdigest() != expected:
                    raise ValueError(f"Unexpected moderation artifact: {filename}")
        self.tokenizer = AutoTokenizer.from_pretrained(directory, local_files_only=True)
        self.model = AutoModelForSequenceClassification.from_pretrained(
            directory, local_files_only=True, use_safetensors=True
        ).eval()
        if self.model.config.id2label != dict(enumerate(self.labels)):
            raise ValueError("Invalid moderation label mapping")

    def predict(self, text: str) -> dict:
        return self.predict_batch([text])[0]

    def predict_batch(self, texts: list[str]) -> list[dict]:
        import torch

        lengths = [len(ids) for ids in self.tokenizer(texts, verbose=False)["input_ids"]]
        inputs = self.tokenizer(
            texts, truncation=True, max_length=self.max_tokens, padding=True, return_tensors="pt"
        )
        with torch.inference_mode():
            scores = self.model(**inputs).logits.softmax(dim=-1)
        if scores.shape != (len(texts), len(self.labels)) or not scores.isfinite().all():
            raise ValueError("Invalid moderation scores")
        return [
            {
                "label": self.labels[index],
                "probabilities": dict(zip(self.labels, probabilities, strict=True)),
                "truncated": length > self.max_tokens,
                "model_version": f"duydotpy/visobert-vihsd-moderation@{self.revision}",
            }
            for index, probabilities, length in zip(
                scores.argmax(dim=-1).tolist(), scores.tolist(), lengths, strict=True
            )
        ]
