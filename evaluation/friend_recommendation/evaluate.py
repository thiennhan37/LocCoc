"""Offline reconstruction of anonymous SNAP friendships; never reads product secrets."""

from __future__ import annotations

import argparse
import csv
import gzip
import hashlib
import json
import math
import platform
import random
import statistics
import time
import uuid
from datetime import UTC, datetime
from pathlib import Path
from urllib.request import urlopen

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SOURCE = "https://snap.stanford.edu/data/facebook_combined.txt.gz"
PAGE = "https://snap.stanford.edu/data/egonets-Facebook.html"
# Observed from the official HTTPS download on 2026-12-13, not a publisher-signed checksum.
ARCHIVE_SHA256 = "125e84db872eeba443d270c70315c256b0af43a502fcfe51f50621166ad035d7"
NAMESPACE = uuid.UUID("c4d1b3e7-f79f-54e5-8b4a-7de402c7abfa")
METHODS = (
    "loccoc_current",
    "random_global",
    "random_candidates",
    "common_neighbors",
    "jaccard",
    "adamic_adar",
)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def edge_digest(edges: list[tuple[int, int]]) -> str:
    return digest("".join(f"{a} {b}\n" for a, b in sorted(edges)).encode())


def load_edges(path: Path) -> list[tuple[int, int]]:
    opener = gzip.open if path.suffix == ".gz" else open
    found = set()
    with opener(path, "rt", encoding="ascii") as stream:
        for number, line in enumerate(stream, 1):
            if not line.strip() or line.startswith("#"):
                continue
            try:
                a, b = map(int, line.split())
            except ValueError as error:
                raise ValueError(f"Invalid edge on line {number}") from error
            if min(a, b) < 0 or a == b:
                raise ValueError(f"Negative node or self loop on line {number}")
            edge = (min(a, b), max(a, b))
            if edge in found:
                raise ValueError(f"Duplicate undirected edge on line {number}")
            found.add(edge)
    if not found:
        raise ValueError("Empty edge list")
    return sorted(found)


def split_edges(edges, seed, fraction=0.2):
    if not 0 < fraction < 1 or len(edges) < 2:
        raise ValueError("Need at least two edges and a held-out fraction in (0,1)")
    shuffled = sorted(edges)
    random.Random(seed).shuffle(shuffled)
    size = int(len(edges) * fraction)
    if not 0 < size < len(edges):
        raise ValueError("Split would have an empty partition")
    test, train = sorted(shuffled[:size]), sorted(shuffled[size:])
    assert set(train).isdisjoint(test)
    return train, test


class Topology:
    def __init__(self, nodes, edges):
        # UUID string order matches GraphClient's u.id ASC tie breaker.
        self.nodes = sorted(
            nodes, key=lambda node: str(uuid.uuid5(NAMESPACE, f"snap-facebook:{node}"))
        )
        self.index = {node: index for index, node in enumerate(self.nodes)}
        size = len(self.nodes)
        self.matrix = np.zeros((size, size), dtype=np.uint8)
        for a, b in edges:
            x, y = self.index[a], self.index[b]
            self.matrix[x, y] = self.matrix[y, x] = 1
        self.degree = self.matrix.sum(axis=1, dtype=np.int64)
        self.src, self.dst = np.nonzero(self.matrix)
        self.weights = np.zeros(size)
        eligible = self.degree > 1
        self.weights[eligible] = 1 / np.log(self.degree[eligible])

    @staticmethod
    def order(indices, scores):
        return indices[np.lexsort((indices, -scores[indices]))]

    def candidates(self, user, cap=500):
        neighbors = np.flatnonzero(self.matrix[user])
        cn = self.matrix[neighbors].sum(axis=0, dtype=np.int64)
        allowed = self.matrix[user] == 0
        allowed[user] = False
        near = self.order(np.flatnonzero(allowed & (cn > 0)), cn)[:cap]
        if len(near) == cap:
            return near, cn
        # For non-self/nonadjacent endpoints, a length-3 undirected walk cannot
        # repeat a node or edge. A^3 therefore equals Cypher's count(p) here.
        paths3 = np.bincount(self.dst, weights=cn[self.src], minlength=len(self.nodes))
        far = self.order(np.flatnonzero(allowed & (cn == 0) & (paths3 > 0)), paths3)
        return np.concatenate((near, far[: cap - len(near)])), cn

    def rankings(self, user, seed, maximum_k, cap=500):
        candidates, cn = self.candidates(user, cap)
        neighbors = np.flatnonzero(self.matrix[user])
        aa = np.einsum("i,ij->j", self.weights[neighbors], self.matrix[neighbors])
        union = self.degree[user] + self.degree - cn
        jaccard = np.divide(cn, union, out=np.zeros(len(cn)), where=union > 0)
        allowed = np.flatnonzero(
            (self.matrix[user] == 0) & (np.arange(len(cn)) != user)
        )
        # Stable per-node RNG; method output cannot depend on evaluation order.
        rng = random.Random(f"snap:{seed}:{self.nodes[user]}:random-global")
        random_global = rng.sample(allowed.tolist(), min(maximum_k, len(allowed)))
        rng = random.Random(f"snap:{seed}:{self.nodes[user]}:random-candidates")
        random_pool = rng.sample(candidates.tolist(), min(maximum_k, len(candidates)))
        return {
            "loccoc_current": candidates[:maximum_k].tolist(),
            "random_global": random_global,
            "random_candidates": random_pool,
            "common_neighbors": self.order(candidates, cn)[:maximum_k].tolist(),
            "jaccard": self.order(candidates, jaccard)[:maximum_k].tolist(),
            "adamic_adar": self.order(candidates, aa)[:maximum_k].tolist(),
        }, candidates.tolist()


def metrics(ranking, positives, k):
    if not positives or k < 1 or len(ranking) != len(set(ranking)):
        raise ValueError("Need unique predictions, positive ground truth and K >= 1")
    hits = [int(node in positives) for node in ranking[:k]]
    dcg = sum(hit / math.log2(rank + 2) for rank, hit in enumerate(hits))
    ideal = sum(1 / math.log2(rank + 2) for rank in range(min(k, len(positives))))
    return {
        "precision": sum(hits) / k,
        "recall": sum(hits) / len(positives),
        "ndcg": dcg / ideal,
        "hit_rate": float(any(hits)),
        "full_k": float(len(ranking) >= k),
        "nonempty": float(bool(ranking)),
    }


def degree_bucket(degree):
    if degree == 0:
        return "0"
    if degree <= 5:
        return "1-5"
    if degree <= 20:
        return "6-20"
    if degree <= 100:
        return "21-100"
    return "101+"


def average(rows):
    return (
        {key: statistics.fmean(row[key] for row in rows) for key in rows[0]}
        if rows
        else {}
    )


def evaluate_seed(edges, seed, ks, output, cap=500):
    started = time.perf_counter()
    nodes = {node for edge in edges for node in edge}
    train, test = split_edges(edges, seed)
    graph = Topology(nodes, train)
    truth = {}
    for a, b in test:
        x, y = graph.index[a], graph.index[b]
        assert graph.matrix[x, y] == graph.matrix[y, x] == 0
        truth.setdefault(x, set()).add(y)
        truth.setdefault(y, set()).add(x)
    rows = {method: {k: [] for k in ks} for method in METHODS}
    strata = {}
    candidate_recalls, latencies = [], []
    isolated = 0
    examples = []
    fields = [
        "seed",
        "node",
        "train_degree",
        "hidden_neighbors",
        "candidate_count",
        "candidate_recall",
        "method",
        "k",
        "precision",
        "recall",
        "ndcg",
        "hit_rate",
        "full_k",
        "nonempty",
    ]
    with (output / f"users-{seed}.csv").open(
        "w", newline="", encoding="utf-8"
    ) as stream:
        writer = csv.DictWriter(stream, fieldnames=fields)
        writer.writeheader()
        for position, user in enumerate(sorted(truth)):
            tick = time.perf_counter()
            predictions, pool = graph.rankings(user, seed, max(ks), cap)
            latencies.append((time.perf_counter() - tick) * 1000)
            positives = truth[user]
            candidate_recall = len(set(pool) & positives) / len(positives)
            candidate_recalls.append(candidate_recall)
            degree = int(graph.degree[user])
            isolated += int(degree == 0)
            bucket = degree_bucket(degree)
            for method, ranking in predictions.items():
                assert user not in ranking and all(
                    graph.matrix[user, peer] == 0 for peer in ranking
                )
                for k in ks:
                    values = metrics(ranking, positives, k)
                    rows[method][k].append(values)
                    strata.setdefault(bucket, {}).setdefault(method, {}).setdefault(
                        k, []
                    ).append(values)
                    writer.writerow(
                        {
                            "seed": seed,
                            "node": graph.nodes[user],
                            "train_degree": degree,
                            "hidden_neighbors": len(positives),
                            "candidate_count": len(pool),
                            "candidate_recall": candidate_recall,
                            "method": method,
                            "k": k,
                            **values,
                        }
                    )
            if len(examples) < 5:
                examples.append(
                    {
                        "node": graph.nodes[user],
                        "train_degree": degree,
                        "hidden_neighbors": sorted(graph.nodes[x] for x in positives),
                        "recommendations": [
                            {"node": graph.nodes[x], "held_out_match": x in positives}
                            for x in predictions["loccoc_current"][:10]
                        ],
                    }
                )
            if (position + 1) % 500 == 0:
                print(f"Seed {seed}: {position + 1}/{len(truth)} users", flush=True)
    result = {
        "seed": seed,
        "train_edges": len(train),
        "test_edges": len(test),
        "train_sha256": edge_digest(train),
        "test_sha256": edge_digest(test),
        "evaluated_users": len(truth),
        "users_without_test_positives": len(nodes) - len(truth),
        "evaluated_users_with_zero_train_degree": isolated,
        "candidate_recall_macro": statistics.fmean(candidate_recalls),
        "metrics": {
            method: {str(k): average(values) for k, values in items.items()}
            for method, items in rows.items()
        },
        "degree_strata": {
            bucket: {
                "users": len(next(iter(items.values()))[ks[0]]),
                "metrics": {
                    method: {str(k): average(values) for k, values in by_k.items()}
                    for method, by_k in items.items()
                },
            }
            for bucket, items in strata.items()
        },
        "offline_all_rankers_ms": {
            "p50": float(np.percentile(latencies, 50)),
            "p95": float(np.percentile(latencies, 95)),
        },
        "elapsed_seconds": time.perf_counter() - started,
    }
    (output / f"split-{seed}.json").write_text(
        json.dumps({"train": train, "test": test}), encoding="utf-8"
    )
    (output / f"examples-{seed}.json").write_text(
        json.dumps(examples, indent=2), encoding="utf-8"
    )
    return result


def summarize(runs, ks):
    result = {}
    for method in METHODS:
        result[method] = {}
        for k in ks:
            result[method][str(k)] = {}
            for metric in runs[0]["metrics"][method][str(k)]:
                values = [run["metrics"][method][str(k)][metric] for run in runs]
                result[method][str(k)][metric] = {
                    "mean": statistics.fmean(values),
                    "min": min(values),
                    "max": max(values),
                    "stddev": statistics.stdev(values) if len(values) > 1 else 0,
                }
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--download",
        action="store_true",
        help="Download official public edge list if absent",
    )
    parser.add_argument(
        "--data", type=Path, default=ROOT / "evaluation/data/facebook_combined.txt.gz"
    )
    parser.add_argument(
        "--output", type=Path, default=ROOT / "evaluation/results/snap-facebook"
    )
    parser.add_argument("--seeds", type=int, nargs="+", default=[42, 2026, 2027])
    parser.add_argument("--ks", type=int, nargs="+", default=[5, 10, 20])
    args = parser.parse_args()
    if (
        len(set(args.seeds)) != len(args.seeds)
        or not args.ks
        or min(args.ks) < 1
        or max(args.ks) > 500
    ):
        parser.error("Use distinct seeds and K in [1,500]")
    if not args.data.exists():
        if not args.download:
            parser.error(
                "Data absent; pass --download to fetch the public SNAP edge list"
            )
        args.data.parent.mkdir(parents=True, exist_ok=True)
        with urlopen(SOURCE, timeout=60) as response:
            payload = response.read(5_000_001)
        if len(payload) > 5_000_000:
            raise ValueError("Download exceeds 5 MB safety limit")
        if digest(payload) != ARCHIVE_SHA256:
            raise ValueError(
                "Official archive changed; review provenance before updating the pinned SHA-256"
            )
        temporary = args.data.with_suffix(".download.gz")
        temporary.write_bytes(payload)
        edges = load_edges(temporary)
        if len(edges) != 88234 or len({n for edge in edges for n in edge}) != 4039:
            raise ValueError("Downloaded graph does not match published SNAP totals")
        temporary.replace(args.data)
    if digest(args.data.read_bytes()) != ARCHIVE_SHA256:
        raise ValueError("Archive SHA-256 differs from the reviewed SNAP download")
    edges = load_edges(args.data)
    node_count = len({n for edge in edges for n in edge})
    if len(edges) != 88234 or node_count != 4039:
        raise ValueError("Expected official 4,039-node / 88,234-edge SNAP graph")
    args.output.mkdir(parents=True, exist_ok=True)
    source_path = ROOT / "user-service/src/discovery/graph.client.ts"
    report = {
        "schema_version": 1,
        "created_at": datetime.now(UTC).isoformat(),
        "dataset": {
            "name": "SNAP ego-Facebook combined",
            "page": PAGE,
            "download": SOURCE,
            "nodes": node_count,
            "edges": len(edges),
            "file_sha256": digest(args.data.read_bytes()),
            "canonical_edges_sha256": edge_digest(edges),
        },
        "protocol": {
            "task": "static held-out link reconstruction",
            "train_fraction": 0.8,
            "test_fraction": 0.2,
            "candidate_cap": 500,
            "ks": sorted(set(args.ks)),
            "seeds": args.seeds,
            "tie_break": "deterministic UUIDv5 ascending",
            "ranking_baselines": "CN/Jaccard/AA rerank the same current-production candidate pool",
            "eligibility": "all nodes active, named, discoverable; no blocks/requests/cooldowns",
            "precision_labels": "known held-out edges; other pairs are unobserved",
            "timing": "local NumPy computation of all rankers, not API latency",
        },
        "implementation": {
            "graph_client_sha256": digest(source_path.read_bytes()),
            "evaluator_sha256": digest(Path(__file__).read_bytes()),
            "python": platform.python_version(),
            "numpy": np.__version__,
        },
        "limitations": [
            "No future timestamps or acceptance labels",
            "Ego-network sampling bias",
            "Unknown nonedges are not confirmed negative relationships",
            "Does not evaluate authentication, privacy, caching or endpoint latency",
            "Direct Neo4j/API equivalence requires separate integration verification",
        ],
        "runs": [],
    }
    for seed in args.seeds:
        report["runs"].append(
            evaluate_seed(edges, seed, sorted(set(args.ks)), args.output)
        )
        (args.output / "report.json").write_text(
            json.dumps(report, indent=2), encoding="utf-8"
        )
    report["aggregate"] = summarize(report["runs"], sorted(set(args.ks)))
    (args.output / "report.json").write_text(
        json.dumps(report, indent=2), encoding="utf-8"
    )
    with (args.output / "summary.csv").open(
        "w", newline="", encoding="utf-8"
    ) as stream:
        writer = csv.writer(stream)
        writer.writerow(["method", "k", "metric", "mean", "stddev", "min", "max"])
        for method, by_k in report["aggregate"].items():
            for k, by_metric in by_k.items():
                for metric, values in by_metric.items():
                    writer.writerow(
                        [
                            method,
                            k,
                            metric,
                            *(values[x] for x in ("mean", "stddev", "min", "max")),
                        ]
                    )
    print(f"Report: {args.output / 'report.json'}", flush=True)
    for method in METHODS:
        value = report["aggregate"][method][
            "10" if 10 in args.ks else str(min(args.ks))
        ]
        print(
            method,
            {
                key: round(value[key]["mean"], 6)
                for key in ("precision", "recall", "ndcg")
            },
        )


if __name__ == "__main__":
    main()
