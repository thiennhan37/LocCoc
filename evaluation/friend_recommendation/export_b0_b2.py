"""Verify the registered SNAP replay and export aggregate B0/B2 evidence only."""

import argparse
import csv
import json
import math
from collections import defaultdict
from pathlib import Path

from evaluate import ROOT, digest, edge_digest, split_edges
from evaluate_variants import dump_csv, load_dataset
from export_variants import DISPLAY_METRICS, load, quality_gate

METHODS = ("loccoc_current", "aa_pool_v1")


def check_replay(current, prior, reference):
    for field in ("dataset", "seeds", "ks", "cap", "hidden_fraction"):
        if current[field] != prior[field]:
            raise ValueError(f"Protocol mismatch: {field}")
    for run, previous in zip(current["runs"], prior["splits"], strict=True):
        for field in ("seed", "users", "train_edges", "hidden_edges", "train_sha256", "hidden_sha256"):
            if run[field] != previous[field]:
                raise ValueError(f"Split mismatch: {run['seed']} {field}")

    def key(row):
        return int(row["seed"]), row["group"], row["method"], int(row["k"])

    with reference.open(encoding="utf-8-sig", newline="") as stream:
        expected = {key(row): row for row in csv.DictReader(stream) if row["method"] in METHODS}
    rows = [row for run in current["runs"] for row in run["rows"] if row["method"] in METHODS]
    for row in rows:
        previous = expected.pop(key(row))
        for field, value in row.items():
            if field not in ("method", "group") and not math.isclose(
                float(previous[field]), value, rel_tol=0, abs_tol=1e-12
            ):
                raise ValueError(f"Metric mismatch: {key(row)} {field}")
    if expected:
        raise ValueError("Missing benchmark rows")
    return rows


def summarize(current, rows):
    stats = {(r["group"], r["k"], r["method"], r["metric"]): r for r in current["summary"]}
    metrics = []
    for group, k in sorted({(r["group"], r["k"]) for r in rows}):
        item = {"group": group, "k": k}
        for metric in (*DISPLAY_METRICS, "users"):
            item[metric] = {}
            for label, method, field in (("B0", METHODS[0], metric), ("B2", METHODS[1], metric),
                                         ("delta", METHODS[1], "delta_" + metric)):
                if label == "delta" and metric == "users":
                    continue
                stat = stats[group, k, method, field]
                item[metric][label] = {s: stat[s] for s in ("mean", "sd", "min", "max")}
        metrics.append(item)
    return metrics


def positions(runs):
    for method in METHODS:
        for first, last in ((1, 1), (2, 5), (6, 10), (11, 20)):
            block = [p for run in runs for p in run["positions"]
                     if p["method"] == method and first <= p["position"] <= last]
            yield {"method": method, "first": first, "last": last,
                   **{key: sum(p[key] for p in block)
                      for key in ("hits", "shown", "three_hop_hits", "three_hop_shown")}}


def explain_misses(edges, run, user_file):
    """Count directed labels, independently checking reachability before truncation."""
    train, hidden = split_edges(edges, run["seed"])
    if edge_digest(train) != run["train_sha256"] or edge_digest(hidden) != run["hidden_sha256"]:
        raise ValueError("Unexpected input edges")
    neighbors = defaultdict(set)
    for a, b in train:
        neighbors[a].add(b)
        neighbors[b].add(a)
    unreachable = 2 * sum(
        neighbors[a].isdisjoint(neighbors[b]) and
        all(neighbors[c].isdisjoint(neighbors[b]) for c in neighbors[a])
        for a, b in hidden
    )
    total = len(hidden) * 2
    counts = {method: [0, 0, 0] for method in METHODS}
    with user_file.open(newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            if row["k"] != "10" or row["method"] not in counts:
                continue
            n = int(row["hidden"])
            tally = counts[row["method"]]
            tally[0] += n
            tally[1] += round(n * float(row["candidate_recall"]))
            tally[2] += round(n * float(row["recall"]))
    result = {"seed": run["seed"], "labels": total, "unreachable": unreachable}
    for method, (labels, retrieved, hits) in counts.items():
        expected = sum(p["hits"] for p in run["positions"] if p["method"] == method and p["position"] <= 10)
        if labels != total or hits != expected or not hits <= retrieved <= total - unreachable:
            raise ValueError(f"Inconsistent per-viewer labels for {method}")
        result[method] = {"outside_cap": total - unreachable - retrieved,
                          "below_top10": retrieved - hits, "hits": hits}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run", type=Path)
    parser.add_argument("output", type=Path, help="Output stem for JSON and CSV")
    parser.add_argument("--reference", type=Path,
                        default=ROOT / "evaluation/results/adamic-adar-snap-facebook/per-split.csv")
    args = parser.parse_args()
    prior = load(ROOT / "docs/reports/2026-12-13-adamic-adar.json")["datasets"]["snap-facebook"]
    current = load(args.run / "quality/report.json")
    small = load(args.run / "small/report.json")
    rows = check_replay(current, prior, args.reference)
    _, edges, _ = load_dataset("snap-facebook", False)
    result = {k: v for k, v in current.items() if k not in ("summary", "runs")}
    result.update(
        elapsed_seconds_all_methods=float((args.run / "elapsed.txt").read_text(encoding="utf-8-sig")),
        matched_reference_rows=len(rows),
        reference_sha256=digest(args.reference.read_bytes()),
        quality_gate=quality_gate(current["runs"], METHODS[1]),
        splits=[{k: v for k, v in run.items() if k not in ("rows", "positions")} for run in current["runs"]],
        small_graph={
            **{k: small[k] for k in ("dataset", "created_at", "seeds")},
            "ndcg10": {r["method"]: r["mean"] for r in small["summary"]
                       if r["method"] in METHODS and (r["group"], r["k"], r["metric"]) == ("all", 10, "ndcg")},
        },
        metrics=summarize(current, rows),
        positions=list(positions(current["runs"])),
        directed_labels=[explain_misses(edges, r, args.run / f"quality/users-{r['seed']}.csv")
                         for r in current["runs"]],
    )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    dump_csv(args.output.with_suffix(".csv"), rows)
    args.output.with_suffix(".json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
