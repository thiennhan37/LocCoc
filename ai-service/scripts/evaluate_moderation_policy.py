"""Measure a locked moderation policy on one ViHSD split."""
import argparse
import json
from collections import Counter
from pathlib import Path

from huggingface_hub import get_token

from scripts.evaluate_moderation import DATASET_REVISION, ModerationModel, read_split


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("split", choices=("dev", "test"))
    parser.add_argument("--clean", type=float, required=True)
    parser.add_argument("--restricted", type=float, required=True)
    args = parser.parse_args()
    if not (0.5 <= args.clean <= 1 and 0.5 <= args.restricted <= 1):
        parser.error("thresholds must be between 0.5 and 1")
    token = get_token()
    if token is None:
        raise SystemExit("Hugging Face login with access to ViHSD is required.")

    rows = sorted(read_split(args.split, token), key=lambda row: len(row[0]))
    directory = Path.home() / ".cache" / "loccoc" / ModerationModel.revision
    model = ModerationModel(directory)
    outcomes = (*model.labels, "UNKNOWN")
    matrix = {label: Counter() for label in model.labels}
    reasons = Counter()
    for offset in range(0, len(rows), 32):
        batch = rows[offset:offset + 32]
        predictions = model.predict_batch([text for text, _ in batch])
        for (_, truth), prediction in zip(batch, predictions, strict=True):
            label = prediction["label"]
            threshold = args.clean if label == "CLEAN" else args.restricted
            if prediction["truncated"]:
                label = "UNKNOWN"
                reasons["TRUNCATED"] += 1
            elif prediction["probabilities"][label] < threshold:
                label = "UNKNOWN"
                reasons["LOW_CONFIDENCE"] += 1
            matrix[truth][label] += 1
        if offset % 1024 == 0:
            print(f"{args.split}: {min(offset + 32, len(rows))}/{len(rows)}", flush=True)
    print(json.dumps({
        "split": args.split,
        "model_revision": model.revision,
        "dataset_revision": DATASET_REVISION,
        "max_tokens": model.max_tokens,
        "thresholds": {"CLEAN": args.clean, "OFFENSIVE": args.restricted, "HATE": args.restricted},
        "matrix": {truth: {label: counts[label] for label in outcomes} for truth, counts in matrix.items()},
        "unknown_reasons": reasons,
    }, indent=2), flush=True)


if __name__ == "__main__":
    main()
