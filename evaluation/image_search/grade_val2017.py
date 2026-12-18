"""Paired grading of real Gateway responses on a fixed COCO val2017 gallery."""

import hashlib
import json
import os
import subprocess
from collections import Counter
from pathlib import Path

import numpy as np

from coco_eval import latency, load, paired, relevance, score_order, write
from evaluate import summarize
from coco_data import ROOT
from val2017 import DIRECTORY, SHA256, annotations, cases


def measure_parser(queries):
    classes = os.environ.get("MOMENT_POST_CLASSES", ROOT / "post-service/target/classes")
    probe = Path(__file__).with_name("QueryProbe.java")
    output = subprocess.run(["java", "-cp", classes, probe], check=True, capture_output=True,
                            input="".join(q["query"] + "\n" for q in queries), encoding="utf-8")
    counts = Counter()
    for row, line in zip(queries, output.stdout.splitlines(), strict=True):
        row["parsed"] = line.split("|") if line else []
        row["exact"] = sorted(row["intent"].split("|")) == row["parsed"]
        if row["exact"]:
            counts[row["form"]] += 1
    return dict(counts)


def grade_variant(runs, queries, ids, vectors, name):
    rows = []
    assert len(runs) == len(queries) * 4
    for case in queries:
        matches = [r for r in runs if r["query"] == case["query"]]
        assert sorted(r["round"] for r in matches) == [0, 1, 2, 3]
        assert all(m["ranking"] == matches[0]["ranking"] for m in matches)
        assert all(not m["metadata"] and not m["descriptions"] for m in matches)
        ranking = list(map(int, matches[0]["ranking"]))
        assert len(ranking) == len(set(ranking)) == 50 and set(ranking) <= set(ids)
        if name == "before":
            # Allow small differences caused by float32 storage and close ties.
            similarities = vectors @ np.asarray(case["vector"])
            observed = [similarities[ids.index(i)] for i in ranking]
            np.testing.assert_allclose(observed, np.sort(similarities)[::-1][:50], atol=1e-5)
        truth = case["truth"]
        values = score_order(ranking[:10], truth)
        if truth:
            values["recall5"] = len(set(ranking[:5]).intersection(truth)) / len(truth)
            values["coverage50"] = len(set(ranking).intersection(truth)) / len(truth)
        rows.append(dict(intent=case["intent"], form=case["form"], kind=case["kind"],
                         metrics=values, top50=ranking, latencyMs=[r["latencyMs"] for r in matches]))
    groups = {}
    for group in ("single", "pair", "absent", "vi", "plain", "fallback", "translated"):
        members = [row for row, case in zip(rows, queries, strict=True)
                   if group in (row["kind"], row["form"], case["languageRoute"])]
        if members:
            groups[group] = dict(count=len(members), metrics=summarize(members))
    return dict(metrics=summarize(rows), groups=groups, rows=rows,
                warmMs=latency([r["latencyMs"] for r in runs if r["round"] > 0]),
                firstMs=latency([r["latencyMs"] for r in runs if r["round"] == 0]))


def changes(rows, before):
    for new, old in zip(rows, before, strict=True):
        assert set(new["top50"]) == set(old["top50"])
    positive = [(a, b) for a, b in zip(rows, before, strict=True) if a["kind"] != "absent"]
    deltas = [a["metrics"]["ndcg10"] - b["metrics"]["ndcg10"] for a, b in positive]
    counts = Counter("better" if d > 1e-9 else "worse" if d < -1e-9 else "same" for d in deltas)
    stats = {}
    for group in ("all", "single", "pair"):
        subset = [(a, b) for a, b in positive if group == "all" or a["kind"] == group]
        stats[group] = paired([a for a, _ in subset], [b for _, b in subset])
    return dict(ndcg10=stats, outcomes=dict(counts))


def main():
    labels = annotations()
    manifest = load(DIRECTORY / "manifest.json")["items"]
    ids = [int(item["label"]) for item in manifest]
    assert ids == list(labels) and len(ids) == 160
    native = load(DIRECTORY / "native-images-768.json")
    descriptions = load(DIRECTORY / "description-pilot-v1.json")
    for item, key in zip(manifest, ids, strict=True):
        digest = hashlib.sha256((DIRECTORY / f"{key:012}.jpg").read_bytes()).hexdigest()
        assert digest == item["sha256"] and digest in descriptions and not item["caption"]
    vectors = np.array([native[r["sha256"]]["vector"] for r in manifest])
    assert vectors.shape == (160, 768)
    signals = load(DIRECTORY / "query-pilot-v1.json")
    queries = list(cases())
    assert len(queries) == len({r["intent"] for r in queries}) == 72
    parsed = measure_parser(queries)
    for case in queries:
        truth = relevance(labels, case["classes"])
        kind = "single" if len(case["classes"]) == 1 else "pair"
        route = signals[case["query"]]["translated"]
        case.update(truth=truth, kind=kind if truth else "absent", vector=route["vector"],
                    languageRoute="fallback" if route["fallback"] else "translated")
    runs = load(DIRECTORY / "gateway.json")
    assert set(runs) == {"before", "after", "half"}
    variants = {k: grade_variant(v, queries, ids, vectors, k) for k, v in runs.items()}
    comparison = {k: changes(variants[k]["rows"], variants["before"]["rows"]) for k in ("after", "half")}
    for case in queries:
        del case["vector"]
    for name, data in variants.items():
        print(name, data["metrics"], data["warmMs"])
    print("Paired", comparison)
    write("val2017", dict(annotationSHA256=SHA256, items=manifest, queries=queries, variants=variants,
                         comparison=comparison, parserExact=parsed, requests=sum(len(v) for v in runs.values()),
                         fallback=sum(row["languageRoute"] == "fallback" for row in queries)))


if __name__ == "__main__":
    main()
