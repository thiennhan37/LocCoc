"""Export aggregate paired results, gate decisions and a labeled comparison chart."""

import json
import math

from evaluate import ROOT, digest
from evaluate_variants import KS, METHODS, dump_csv

RESULTS = ROOT / "evaluation/results"
REPORTS = ROOT / "docs/reports"
OUTPUT = REPORTS / "2026-12-13-adamic-adar"
DATASETS = {
    "snap-facebook": "SNAP ego-Facebook",
    "snap-facebook-historical": "SNAP · seed lịch sử",
    "highschool-reciprocal": "SocioPatterns · đề cử hai chiều",
}
LABELS = dict(zip(METHODS, ["B0 · CN", "B1 · AA lịch sử", "B2 · AA sau cap",
                           "B3 · AA trước cap", "B4 · AA hai bước",
                           "Ngẫu nhiên toàn cục", "Ngẫu nhiên trong pool"], strict=True))
DISPLAY_METRICS = ("precision", "recall", "ndcg", "hit_rate", "full_k", "nonempty",
                   "candidate_recall", "candidate_count")


def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def overall(runs, method, k):
    return [next(row for row in run["rows"]
                 if (row["group"], row["method"], row["k"]) == ("all", method, k))
            for run in runs]


def validate_history(runs):
    historical = load(REPORTS / "2026-12-13-friend-recommendation-snap.json")
    for previous, current in zip(historical["runs"], runs, strict=True):
        assert current["seed"] == previous["seed"]
        assert current["train_sha256"] == previous["train_sha256"]
        assert current["hidden_sha256"] == previous["test_sha256"]
        for method in ("loccoc_current", "adamic_adar", "random_global", "random_candidates"):
            for k in KS:
                row = overall([current], method, k)[0]
                for metric, value in previous["metrics"][method][str(k)].items():
                    assert math.isclose(row[metric], value, rel_tol=0, abs_tol=1e-12), (
                        current["seed"], method, metric, row[metric], value
                    )


def quality_gate(runs, method):
    rows = overall(runs, method, 10)
    deltas = {m: sum(row["delta_" + m] for row in rows) / len(rows)
              for m in DISPLAY_METRICS}
    higher = sum(row["delta_ndcg"] > 0 for row in rows)
    regressions = [
        {key: row[key] for key in ("seed", "group", "users", "delta_recall", "delta_full_k")}
        for run in runs for row in run["rows"]
        if row["method"] == method and row["k"] == 10 and row["users"] >= 100
        and min(row["delta_recall"], row["delta_full_k"]) < -0.02
    ]
    checks = dict(ndcg_gain=deltas["ndcg"] >= 0.01, ndcg_splits=higher >= 4,
                  precision=deltas["precision"] >= -0.005, recall=deltas["recall"] >= -0.005,
                  candidate_recall=deltas["candidate_recall"] >= -0.005, full_k=deltas["full_k"] >= -0.005)
    return dict(passed=all(checks.values()), checks=checks, splits_higher=higher,
                delta_fractions=deltas, subgroup_regressions=regressions)


def chart(datasets):
    tags = ['<svg xmlns="http://www.w3.org/2000/svg" width="920" height="420" '
            'viewBox="0 0 920 420" role="img" aria-labelledby="title desc">',
            '<title id="title">Khôi phục cạnh ẩn — nDCG@10</title>',
            '<desc id="desc">Hai nguồn độc lập, năm split mỗi nguồn; thang điểm 0 đến 0,7.</desc>',
            '<rect width="100%" height="100%" rx="16" fill="#f7faf9"/>',
            '<g font-family="Segoe UI, Arial, sans-serif" fill="#16272d">',
            '<text x="35" y="45" font-size="25" font-weight="700">Khôi phục cạnh ẩn</text>',
            '<text x="35" y="72" font-size="15">nDCG@10 macro · trung bình năm split · B0 đến B4</text>']
    methods = METHODS[:5]
    colors = ["#5b7081", "#4597a6", "#07595e", "#027c6a", "#80a984"]
    start, span = 207, 610
    for i in range(8):
        x = start + span * i / 7
        tags.append(f'<path d="M{x:.1f} 101V345" stroke="#dce6e7"/>')
        tags.append(f'<text x="{x:.1f}" y="365" text-anchor="middle" font-size="13">0,{i}</text>')
    selected = ("snap-facebook", "highschool-reciprocal")
    for index, dataset in enumerate(selected):
        y = 109 + 125 * index
        tags.append(f'<text x="35" y="{y}" font-size="14" font-weight="700">{DATASETS[dataset]}</text>')
        stats = datasets[dataset]["summary"]
        for number, (method, color) in enumerate(zip(methods, colors, strict=True)):
            row = y + 9 + number * 20
            value = next(s["mean"] for s in stats if (s["method"], s["k"], s["metric"]) == (method, 10, "ndcg"))
            width = span * value / 0.7
            tags.append(f'<text x="35" y="{row+11}" font-size="13">{LABELS[method]}</text>')
            tags.append(f'<rect x="{start}" y="{row}" width="{width:.1f}" height="13" rx="3" fill="{color}"/>')
            tags.append(f'<text x="{start+width+8:.1f}" y="{row+11}" font-size="13">{value:.4f}</text>')
    tags.extend(['<text x="35" y="395" font-size="13">SNAP: cạnh Facebook ẩn · SocioPatterns: đề cử tình bạn hai chiều tại một trường</text>',
                 '</g></svg>'])
    return "\n".join(tags)

def performance_gates(graph_runs, http):
    result = {}
    endpoint_baseline = http[0]["ready"]
    for endpoint in http[1:]:
        algorithm = endpoint["algorithm"]
        graph = []
        for name, run in graph_runs.items():
            baseline = {(r["workload"], r["condition"]): r for r in run["rows"]
                        if r["algorithm"] == "cn_v1"}
            for row in run["rows"]:
                if row["algorithm"] != algorithm:
                    continue
                controls = baseline[row["workload"], row["condition"]]["total"]
                p95 = row["total"]["p95_ms"]
                control = controls["p95_ms"]
                ratio = p95 / control if p95 is not None and control else None
                errors = row["total"]["errors"] + controls["errors"]
                stages_within_timeout = all(
                    row["stages"][stage]["p95_ms"] <= 3000
                    for stage in ("two", "three") if row["stages"][stage]["p95_ms"] is not None
                )
                graph.append({"graph": name, "workload": row["workload"],
                              "condition": row["condition"], "p95_ratio": ratio,
                              "passed": ratio is not None and ratio <= 1.2 and errors == 0
                              and p95 <= 10000 and stages_within_timeout})
        p95 = endpoint["ready"]["p95_ms"]
        control = endpoint_baseline["p95_ms"]
        ratio = p95 / control if p95 is not None and control else None
        result[algorithm] = {
            "graph": graph,
            "all_measured_graph_gates_passed": all(row["passed"] for row in graph),
            "http_ready_p95_ratio": ratio,
            "http_ready_passed": ratio is not None and ratio <= 1.1
            and endpoint["ready"]["errors"] == endpoint_baseline["errors"] == 0,
        }
    return result


def main():
    datasets = {}
    csv_rows = []
    for name in DATASETS:
        source = load(RESULTS / f"adamic-adar-{name}/report.json")
        runs = source.pop("runs")
        if name == "snap-facebook-historical":
            validate_history(runs)
        if name == "snap-facebook":
            source["quality_gates"] = {method: quality_gate(runs, method) for method in METHODS[1:5]}
        source["summary"] = [row for row in source["summary"]
                             if row["group"] == "all" and row["metric"] in DISPLAY_METRICS]
        source["splits"] = []
        for run in runs:
            rows = run.pop("rows")
            positions = run.pop("positions")
            for row in rows:
                if row["group"] == "all":
                    csv_rows.append({"dataset": name, **row})
            source["splits"].append({
                **run,
                "samples_at_10": {r["group"]: r["users"] for r in rows
                                  if r["method"] == "loccoc_current" and r["k"] == 10},
                "three_hop_at_k": {
                    method: {
                        k: {metric: sum(r[metric] for r in positions
                                        if r["method"] == method and r["position"] <= k)
                            for metric in ("three_hop_shown", "three_hop_hits")}
                        for k in KS
                    }
                    for method in METHODS if method != "random_global"
                },
            })
        datasets[name] = source
    graph_files = {
        "synthetic": "adamic-adar-neo4j.json",
        "snap_train_3101": "adamic-adar-neo4j-snap.json",
        "snap_cold_recheck": "adamic-adar-neo4j-snap-cold-recheck.json",
    }
    graphs = {name: load(RESULTS / filename) for name, filename in graph_files.items()}
    for graph in graphs.values():
        graph.pop("plans")
    http = [load(RESULTS / f"adamic-adar-http-{algorithm}.json")
            for algorithm in ("cn_v1", "aa_pool_v1", "aa_retrieve_v1")]
    (OUTPUT.with_suffix(".json")).write_text(json.dumps({
        "datasets": datasets, "neo4j": graphs, "http": http,
        "performance_gates": performance_gates(graphs, http),
        "measured_environment": load(RESULTS / "adamic-adar-runtime-env.json"),
        "runtime_limits": {
            "neo4j_heap_initial_mb": 256,
            "neo4j_heap_max_mb": 512, "neo4j_page_cache_mb": 256,
            "server_tx_timeout_ms": 3000, "graph_http_timeout_ms": 5000,
            "refresh_runtime_budget_ms": 10000, "redis_lock_ms": 15000,
            "postgres_queue_lease_ms": 30000,
        },
        "verification_source_sha256": {
            path: digest((ROOT / path).read_bytes())
            for path in (
                "evaluation/friend_recommendation/export_variants.py",
                "evaluation/friend_recommendation/make_cypher_fixture.py",
                "evaluation/friend_recommendation/test_variants.py",
                "user-service/test/discovery-aa.e2e-spec.ts",
                "user-service/test/discovery.postgres.e2e-spec.ts",
                "user-service/test/social.postgres.e2e-spec.ts",
                "user-service/test/discovery-measurements.ts",
            )
        },
        "artifact_sha256": {
            name: digest((RESULTS / name).read_bytes())
            for name in ("adamic-adar-cypher-fixture.json", "adamic-adar-snap-cypher-fixture.json",
                         *graph_files.values(),
                         *(f"adamic-adar-http-{a}.json" for a in ("cn_v1", "aa_pool_v1", "aa_retrieve_v1")))
        },
    }, ensure_ascii=False, indent=2), encoding="utf-8")
    dump_csv(OUTPUT.with_suffix(".csv"), csv_rows)
    (OUTPUT.with_suffix(".svg")).write_text(chart(datasets), encoding="utf-8")


if __name__ == "__main__":
    main()
