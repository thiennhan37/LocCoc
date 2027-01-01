"""Measure a locked moderation policy on one ViHSD split."""
import argparse
import json
from collections import Counter

from huggingface_hub import get_token

from scripts.evaluate_moderation import DATASET_REVISION, ModerationModel, checkpoint_dir, read_split


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("split", choices=("dev", "test"))
    parser.add_argument("--clean", type=float, required=True)
    parser.add_argument("--restricted", type=float, help="Shared OFFENSIVE and HATE threshold")
    parser.add_argument("--offensive", type=float)
    parser.add_argument("--hate", type=float)
    args = parser.parse_args()
    if args.restricted is None:
        if args.offensive is None or args.hate is None:
            parser.error("provide --restricted or both --offensive and --hate")
        offensive, hate = args.offensive, args.hate
    else:
        if args.offensive is not None or args.hate is not None:
            parser.error("use --restricted separately from --offensive and --hate")
        offensive = hate = args.restricted
    thresholds = {"CLEAN": args.clean, "OFFENSIVE": offensive, "HATE": hate}
    if not all(0.5 <= value <= 1 for value in thresholds.values()):
        parser.error("thresholds must be between 0.5 and 1")
    token = get_token()
    if token is None:
        raise SystemExit("Hugging Face login with access to ViHSD is required.")

    rows = sorted(read_split(args.split, token), key=lambda row: len(row[0]))
    model = ModerationModel(checkpoint_dir())
    outcomes = (*model.labels, "UNKNOWN")
    matrix = {label: Counter() for label in model.labels}
    reasons = Counter()
    for offset in range(0, len(rows), 32):
        batch = rows[offset:offset + 32]
        predictions = model.predict_batch([text for text, _ in batch])
        for (_, truth), prediction in zip(batch, predictions, strict=True):
            label = prediction["label"]
            if prediction["truncated"]:
                label = "UNKNOWN"
                reasons["TRUNCATED"] += 1
            elif prediction["probabilities"][label] < thresholds[label]:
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
        "thresholds": thresholds,
        "matrix": {truth: {label: counts[label] for label in outcomes} for truth, counts in matrix.items()},
        "unknown_reasons": reasons,
    }, indent=2), flush=True)


if __name__ == "__main__":
    main()
