"""Prespecified B0–B4 link reconstruction, separate from the historical CLI."""

import argparse
import csv
import gzip
import json
import platform
import random
import statistics
from collections import Counter, defaultdict
from datetime import UTC, datetime
from pathlib import Path
from urllib.request import urlopen

import networkx as nx
import numpy as np

from evaluate import (
    ARCHIVE_SHA256, PAGE, ROOT, SOURCE, Topology, degree_bucket, digest,
    edge_digest, load_edges, metrics, split_edges,
)

SEEDS = (3101, 3102, 3103, 3104, 3105)
HISTORICAL = (42, 2026, 2027)
KS = (5, 10, 20)
METHODS = (
    "loccoc_current", "adamic_adar", "aa_pool_v1", "aa_retrieve_v1",
    "aa_two_hop_v1", "random_global", "random_candidates",
)
SCHOOL_PAGE = "https://sociopatterns.org/datasets/high-school-contact-and-friendship-networks/"
SCHOOL_SOURCE = "https://sociopatterns.org/assets/data/HighSchool2013_friendship_network.csv.gz"
SCHOOL_SHA256 = "22b2c9d09bfca93a18962698918ad58dce683952dc4fce4c69a9fc03d3c11713"


class VariantTopology(Topology):
    def aa_scores(self, user, neighbors=None):
        if neighbors is None:
            neighbors = np.flatnonzero(self.matrix[user])
        scores = np.zeros(len(self.nodes))
        for bridge in sorted(neighbors, key=lambda node: self.degree[node]):
            # A degree-one neighbor can only reach the viewer, excluded below.
            if self.degree[bridge] == 1:
                continue
            adjacent = np.flatnonzero(self.matrix[bridge])
            scores[adjacent] += self.weights[bridge]
        return scores

    def variant_rankings(self, user, seed, cap=500):
        base, cn = self.candidates(user, cap)
        allowed = self.matrix[user] == 0
        allowed[user] = False
        near = np.flatnonzero(allowed & (cn > 0))
        base_near, far = base[cn[base] > 0], base[cn[base] == 0]
        neighbors = np.flatnonzero(self.matrix[user])
        historical_aa = np.einsum("i,ij->j", self.weights[neighbors], self.matrix[neighbors])
        aa = self.aa_scores(user, neighbors)
        aa_near = self.order(near, aa)[:cap]
        global_pool = np.flatnonzero(allowed).tolist()
        global_rng = random.Random(f"snap:{seed}:{self.nodes[user]}:random-global")
        # Preserve the historical top-20 prefix even when extending its pool.
        prefix = global_rng.sample(global_pool, min(max(KS), len(global_pool)))
        remaining = sorted(set(global_pool) - set(prefix))
        global_random = prefix + global_rng.sample(
            remaining, min(max(0, cap - len(prefix)), len(remaining))
        )
        pool_rng = random.Random(f"snap:{seed}:{self.nodes[user]}:random-candidates")
        candidates = base.tolist()
        pool_prefix = pool_rng.sample(candidates, min(max(KS), len(candidates)))
        rest = sorted(set(candidates) - set(pool_prefix))
        pools = {
            "loccoc_current": candidates,
            "adamic_adar": self.order(base, historical_aa).tolist(),
            "aa_pool_v1": np.concatenate((self.order(base_near, aa), far)).tolist(),
            "aa_retrieve_v1": np.concatenate((aa_near, far)).tolist(),
            "aa_two_hop_v1": aa_near.tolist(),
            "random_global": global_random,
            "random_candidates": pool_prefix + pool_rng.sample(rest, len(rest)),
        }
        return pools, len(near), set(far.tolist())


def school_graph(payload):
    directed = set()
    for line in gzip.decompress(payload).decode("ascii").splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        u, v = map(int, line.split())
        if min(u, v) < 0 or u == v or (u, v) in directed:
            raise ValueError("Invalid, looped or repeated survey nomination")
        directed.add((u, v))
    nodes = {n for pair in directed for n in pair}
    edges = sorted((u, v) for u, v in directed if u < v and (v, u) in directed)
    return nodes, edges, {"nominations": len(directed)}


def load_dataset(dataset, download):
    school = dataset == "highschool-reciprocal"
    page, url, expected = (SCHOOL_PAGE, SCHOOL_SOURCE, SCHOOL_SHA256) if school else (
        PAGE, SOURCE, ARCHIVE_SHA256
    )
    path = ROOT / "evaluation/data" / url.split("/")[-1]
    if not path.exists():
        if not download:
            raise FileNotFoundError(f"{path} missing; use --download")
        with urlopen(url, timeout=60) as response:
            payload = response.read(5_000_001)
        if len(payload) > 5_000_000 or digest(payload) != expected:
            raise ValueError("Unexpected dataset archive")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(payload)
    payload = path.read_bytes()
    if digest(payload) != expected:
        raise ValueError("Dataset archive hash mismatch")
    if school:
        nodes, edges, extra = school_graph(payload)
    else:
        edges = load_edges(path)
        nodes = {node for edge in edges for node in edge}
        if (len(nodes), len(edges)) != (4039, 88234):
            raise ValueError("Unexpected SNAP graph size")
        extra = {}
    return nodes, edges, {
        "name": dataset, "page": page, "download": url, "archive_sha256": expected,
        "canonical_edges_sha256": edge_digest(edges), "nodes": len(nodes),
        "edges": len(edges), **extra,
    }


def evaluate(nodes, edges, seed, output):
    train, test = split_edges(edges, seed)
    graph = VariantTopology(nodes, train)
    truth = defaultdict(set)
    for a, b in test:
        x, y = graph.index[a], graph.index[b]
        assert graph.matrix[x, y] == graph.matrix[y, x] == 0
        truth[x].add(y)
        truth[y].add(x)
    totals = defaultdict(Counter)
    samples = Counter()
    position_counts = defaultdict(Counter)
    far_positions = defaultdict(Counter)
    with (output / f"users-{seed}.csv").open("w", newline="", encoding="utf-8") as stream:
        writer = csv.writer(stream)
        writer.writerow(["node", "degree", "near_count", "hidden", "base_far_top_k",
                         "method", "k", "candidate_count", "candidate_recall",
                         "precision", "recall", "ndcg", "hit_rate", "full_k", "nonempty"])
        for user, positives in sorted(truth.items()):
            pools, near_count, far = graph.variant_rankings(user, seed)
            degree = int(graph.degree[user])
            common_groups = ["all", "degree:" + degree_bucket(degree)]
            if near_count < 10:
                common_groups.append("near:<10")
            if near_count > 500:
                common_groups.append("near:>500")
            pool_recall = {m: len(positives.intersection(p)) / len(positives) for m, p in pools.items()}
            for method, pool in pools.items():
                assert len(pool) == len(set(pool)) <= 500 and user not in pool
                assert not graph.matrix[user, pool].any()
                for rank, peer in enumerate(pool[:max(KS)], 1):
                    position_counts[method, rank]["shown"] += 1
                    position_counts[method, rank]["hits"] += int(peer in positives)
                    if peer in far and method != "random_global":
                        far_positions[method, rank]["shown"] += 1
                        far_positions[method, rank]["hits"] += int(peer in positives)
                for k in KS:
                    base_far = any(peer in far for peer in pools[METHODS[0]][:k])
                    groups = common_groups + (["b0_far_top_k"] if base_far else [])
                    values = metrics(pool, positives, k)
                    baseline = metrics(pools[METHODS[0]], positives, k)
                    writer.writerow([graph.nodes[user], degree, near_count, len(positives), int(base_far),
                                     method, k, len(pool), pool_recall[method], *values.values()])
                    values.update(candidate_count=len(pool), candidate_recall=pool_recall[method])
                    baseline.update(candidate_count=len(pools[METHODS[0]]),
                                    candidate_recall=pool_recall[METHODS[0]])
                    for group in groups:
                        key = group, method, k
                        samples[key] += 1
                        for metric, value in values.items():
                            shift = value - baseline[metric]
                            totals[key][metric] += value
                            totals[key]["delta_" + metric] += shift
                            if metric in ("ndcg", "recall", "full_k"):
                                totals[key]["worse_" + metric] += int(shift < -1e-12)
                                totals[key]["better_" + metric] += int(shift > 1e-12)
    rows = [
        {"seed": seed, "group": group, "method": method, "k": k, "users": samples[key],
         **{name: value if name.startswith(("worse_", "better_")) else value / samples[key]
            for name, value in totals[key].items()}}
        for key in sorted(samples) for group, method, k in [key]
    ]
    for k in KS:
        for group in ("degree:0", "degree:1-5", "degree:6-20", "degree:21-100", "degree:101+",
                      "near:<10", "near:>500", "b0_far_top_k"):
            for method in METHODS:
                if (group, method, k) not in samples:
                    rows.append({"seed": seed, "group": group, "method": method, "k": k, "users": 0})
    positions = [
        {"seed": seed, "method": m, "position": r,
         "shown": position_counts[m, r]["shown"], "hits": position_counts[m, r]["hits"],
         "three_hop_shown": far_positions[m, r]["shown"] if m != "random_global" else None,
         "three_hop_hits": far_positions[m, r]["hits"] if m != "random_global" else None}
        for m in METHODS for r in range(1, max(KS) + 1)
    ]
    return {
        "seed": seed, "train_edges": len(train), "hidden_edges": len(test),
        "train_sha256": edge_digest(train), "hidden_sha256": edge_digest(test),
        "users": len(truth), "users_without_answers": len(nodes) - len(truth),
        "rows": rows, "positions": positions,
    }


def summary(runs):
    groups = defaultdict(list)
    for run in runs:
        for row in run["rows"]:
            if row["users"]:
                groups[row["group"], row["method"], row["k"]].append(row)
    rows = []
    for (group, method, k), values in sorted(groups.items()):
        for metric in values[0].keys() - {"seed", "group", "method", "k"}:
            scores = [row[metric] for row in values]
            rows.append(dict(group=group, method=method, k=k, metric=metric, splits=len(scores),
                             mean=statistics.fmean(scores), min=min(scores), max=max(scores),
                             sd=statistics.stdev(scores) if len(scores) > 1 else None))
    return sorted(rows, key=lambda row: (row["group"], row["method"], row["k"], row["metric"]))


def dump_csv(path, rows):
    fields = list(dict.fromkeys(key for row in rows for key in row))
    with path.open("w", newline="", encoding="utf-8") as stream:
        writer = csv.DictWriter(stream, fieldnames=fields)
        writer.writeheader()
        writer.writerows(rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset", choices=["snap-facebook", "highschool-reciprocal"],
                        default="snap-facebook")
    parser.add_argument("--download", action="store_true")
    parser.add_argument("--historical", action="store_true")
    parser.add_argument("--output", type=Path, help="Write a run without replacing default results")
    args = parser.parse_args()
    nodes, edges, manifest = load_dataset(args.dataset, args.download)
    seeds = HISTORICAL if args.historical else SEEDS
    output = args.output or (
        ROOT / "evaluation/results" / f"adamic-adar-{args.dataset}{'-historical' if args.historical else ''}"
    )
    output.mkdir(parents=True, exist_ok=True)
    tracked = [
        "evaluation/friend_recommendation/" + name for name in
        ("evaluate.py", "evaluate_variants.py", "requirements.txt", "requirements-variants.txt")
    ] + [
        "user-service/src/discovery/graph.client.ts",
        "user-service/src/discovery/discovery.runtime.ts",
        "user-service/src/discovery/discovery.service.ts",
        "user-service/src/discovery/discovery.repository.ts",
        "libs/common/src/config/environment.ts",
        "scripts/verify-discovery-e2e.mjs",
        "docs/specs/user/adamic-adar-recommendations.md",
    ]
    result = {
        "created_at": datetime.now(UTC).isoformat(), "dataset": manifest,
        "seeds": seeds, "ks": KS, "cap": 500, "hidden_fraction": 0.2,
        "eligibility": "all active, named and mutually visible; no relationship policies",
        "python": platform.python_version(), "platform": platform.platform(),
        "numpy": np.__version__, "networkx": nx.__version__,
        "source_sha256": {name: digest((ROOT / name).read_bytes()) for name in tracked},
        "runs": [],
    }
    for seed in seeds:
        result["runs"].append(evaluate(nodes, edges, seed, output))
        print(f"{args.dataset}: split {seed} complete", flush=True)
    result["summary"] = summary(result["runs"])
    dump_csv(output / "per-split.csv", [row for run in result["runs"] for row in run["rows"]])
    dump_csv(output / "by-position.csv", [row for run in result["runs"] for row in run["positions"]])
    dump_csv(output / "summary.csv", result["summary"])
    (output / "report.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    print(output)


if __name__ == "__main__":
    main()
