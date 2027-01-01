"""Evaluate the active checkpoint on original ViHSD splits (not LocCoc-HSD v1.0)."""
import csv
import json
import os
from collections import Counter
from pathlib import Path

from huggingface_hub import get_token, hf_hub_download
from sklearn.metrics import classification_report, confusion_matrix

from app.services.moderation import ModerationModel


THRESHOLDS = (0.50, 0.70, 0.80, 0.90, 0.95, 0.975, 0.99, 0.995, 0.999)
DATASET_REVISION = "88e81b36ca376867640dad9df295e0f7d499ab80"


def checkpoint_dir() -> Path:
    directory = os.getenv("MODERATION_MODEL_DIR")
    if not directory:
        raise SystemExit("Set MODERATION_MODEL_DIR to the verified checkpoint directory.")
    return Path(directory)


def read_split(split: str, token: str) -> list[tuple[str, str]]:
    path = hf_hub_download(
        "uitnlp/vihsd", f"{split}.csv", repo_type="dataset", revision=DATASET_REVISION, token=token
    )
    labels = dict(zip(("0", "1", "2"), ModerationModel.labels, strict=True))
    with open(path, encoding="utf-8-sig", newline="") as data:
        reader = csv.DictReader(data)
        columns = {name.strip().lower(): name for name in (reader.fieldnames or [])}
        text_column = next((columns[k] for k in ("free_text", "text", "comment", "sentence") if k in columns), None)
        label_column = next((columns[k] for k in ("label_id", "label", "labels") if k in columns), None)
        if text_column is None or label_column is None:
            raise ValueError(f"Unknown CSV schema in {split}: {list(columns)}")
        rows = []
        for row in reader:
            text = row[text_column]
            value = (row[label_column] or "").strip().upper()
            label = labels.get(value, value)
            if text is None or (split != "train" and not text.strip()) or label not in ModerationModel.labels:
                raise ValueError(f"Invalid text or label in {split}, CSV line {reader.line_num}")
            rows.append((text, label))
    if set(label for _, label in rows) != set(ModerationModel.labels):
        raise ValueError(f"Missing classes in {split}")
    return rows


def main():
    token = get_token()
    if token is None:
        raise SystemExit("Run hf auth login with a token authorized to read uitnlp/vihsd.")
    splits = {split: read_split(split, token) for split in ("train", "dev", "test")}
    for split, rows in splits.items():
        print(split, len(rows), dict(Counter(label for _, label in rows)),
              "blank", sum(not text.strip() for text, _ in rows), flush=True)

    model = ModerationModel(checkpoint_dir())
    print("Model revision:", model.revision, "| Dataset revision:", DATASET_REVISION, flush=True)
    for split in ("dev", "test"):
        expected, predicted = [], []
        truncated = 0
        accepted = {threshold: Counter() for threshold in THRESHOLDS}
        missed_dev = {label: Counter() for label in model.labels[1:]}
        rows = sorted(splits[split], key=lambda row: len(row[0]))
        for offset in range(0, len(rows), 32):
            texts, labels = zip(*rows[offset:offset + 32], strict=True)
            results = model.predict_batch(list(texts))
            if split == "dev":
                for label, result in zip(labels, results, strict=True):
                    winner = result["label"]
                    confidence = result["probabilities"][winner]
                    if not result["truncated"]:
                        for threshold in THRESHOLDS:
                            if confidence >= threshold:
                                accepted[threshold][winner, label] += 1
                    if label != "CLEAN" and winner == "CLEAN":
                        score = result["probabilities"]["CLEAN"]
                        band = next(name for upper, name in (
                            (0.50, "<0.50"), (0.80, "0.50-0.80"), (0.95, "0.80-0.95"), (1.01, ">=0.95")
                        ) if score < upper)
                        missed_dev[label][band] += 1
                        missed_dev[label]["truncated"] += int(result["truncated"])
            expected.extend(labels)
            predicted.extend(result["label"] for result in results)
            truncated += sum(result["truncated"] for result in results)
            if offset % 1024 == 0:
                print(f"{split}: {len(predicted)}/{len(rows)}", flush=True)
        if split == "dev":
            print("Violations predicted CLEAN, grouped by P(CLEAN):", missed_dev)
            print("ViHSD dev threshold sweep (truncated inputs excluded from acceptance):")
            for threshold, counts in accepted.items():
                print(threshold, {
                    winner: {actual: counts[winner, actual] for actual in model.labels}
                    for winner in model.labels
                }, "clean_hidden_by_default", expected.count("CLEAN") - counts["CLEAN", "CLEAN"])
        print(json.dumps({
            "split": split,
            "label_order": model.labels,
            "truncated": truncated,
            "report": classification_report(
                expected, predicted, labels=model.labels, output_dict=True, zero_division=0
            ),
            "confusion_matrix": confusion_matrix(expected, predicted, labels=model.labels).tolist(),
        }, indent=2), flush=True)


if __name__ == "__main__":
    main()
