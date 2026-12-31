import hashlib
import json
from pathlib import Path

from pydantic import BaseModel, Field


class ModerationInput(BaseModel):
    text: str = Field(min_length=1, max_length=1000, pattern=r"\S")


class ModerationModel:
    """Offline inference using the locked LocCoc-HSD v1.2 export."""

    revision = "loccoc-hsd-v1.2@visobert-v12-colab-10e-01-epoch-02"
    labels = ("CLEAN", "OFFENSIVE", "HATE")
    max_tokens = 128
    file_hashes = {
        "config.json": "abaabe013d4692bb5317f868ec2a4d7b3220d6b52b1c8c875451f5020ab37982",
        "preprocessing.json": "0df2f2aa5dfca1ed8c37bffdc056874abe94d22e51a782384ba1a8b950bcfdec",
        "tokenizer.json": "698fb25e43185d8e6300fec6e8135f0d3d210234deddb36b3b7e55f34b37d1e7",
        "tokenizer_config.json": "f6e59a646920410b0a1de2c534191f90e5bfa80a7149808c0b300996cddbd7d3",
        "model.safetensors": "019b96256e6c10ff87dc33759b5134d09805ede99d86721eaa918c8e285ee82b",
    }

    def __init__(self, directory: Path):
        # Extra adapter or tokenizer files can change what from_pretrained loads.
        if {entry.name for entry in directory.iterdir()} != self.file_hashes.keys():
            raise ValueError("Unexpected moderation checkpoint contents")
        for filename, expected in self.file_hashes.items():
            with (directory / filename).open("rb") as artifact:
                if hashlib.file_digest(artifact, "sha256").hexdigest() != expected:
                    raise ValueError(f"Unexpected moderation artifact: {filename}")
        preprocessing = json.loads((directory / "preprocessing.json").read_text(encoding="utf-8"))
        if (
            preprocessing.get("input") != "raw"
            or preprocessing.get("max_tokens") != self.max_tokens
            or preprocessing.get("labels") != list(self.labels)
            or preprocessing.get("truncated") != "UNKNOWN"
        ):
            raise ValueError("Invalid moderation preprocessing")

        from transformers import AutoModelForSequenceClassification, AutoTokenizer

        self.tokenizer = AutoTokenizer.from_pretrained(directory, local_files_only=True)
        self.model = AutoModelForSequenceClassification.from_pretrained(
            directory, local_files_only=True, use_safetensors=True
        ).eval()
        config = self.model.config
        if (
            config.id2label != dict(enumerate(self.labels))
            or config.label2id != {label: i for i, label in enumerate(self.labels)}
            or config.problem_type != "single_label_classification"
            or max(self.tokenizer.get_vocab().values()) >= config.vocab_size
        ):
            raise ValueError("Invalid moderation model configuration")
        # Materialize the memory-mapped weights before Post's first timed request.
        probe = self.predict("Ảnh đẹp quá")
        if probe["truncated"] or probe["label"] != "CLEAN":
            raise ValueError("Moderation startup prediction failed")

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
                "model_version": self.revision,
            }
            for index, probabilities, length in zip(
                scores.argmax(dim=-1).tolist(), scores.tolist(), lengths, strict=True
            )
        ]
