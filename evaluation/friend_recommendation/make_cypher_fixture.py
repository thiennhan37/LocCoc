"""Generate an isolated synthetic or training-only SNAP fixture for Neo4j."""

import json
import sys
import uuid
from pathlib import Path

import numpy as np
from evaluate import NAMESPACE, edge_digest, split_edges
from evaluate_variants import VariantTopology, load_dataset


def fixture():
    nodes = set(range(25))
    edges = {(0, 1), (1, 2), (2, 3), (2, 4), (3, 4), (4, 5), (6, 7)}
    edges |= {(10, 11), (10, 12), (10, 13), (11, 14), (12, 14), (13, 15),
              (13, 16), (15, 16), (11, 17), (12, 17)}
    edges |= {(bridge, leaf) for bridge, start in [(11, 30), (12, 60)]
              for leaf in range(start, start + 18)}

    # CN excludes the only degree-two bridge's candidate at the 500 boundary.
    edges |= {(100, 101), (100, 102), (100, 103), (103, 104)}
    edges |= {(bridge, target) for bridge in (101, 102) for target in range(110, 611)}

    for viewer, bridges, targets in [(1000, 10, 60), (2000, 100, 450)]:
        for offset in range(bridges):
            bridge = viewer + 1 + offset
            edges.add((viewer, bridge))
            for step in range(16):
                target = viewer + 200 + (offset * 7 + step) % targets
                edges.add((bridge, target))
        edges.add((viewer + 200, viewer + 900))

    nodes.update(n for edge in edges for n in edge)
    return nodes, sorted(edges)


def graph_id(node):
    return str(uuid.uuid5(NAMESPACE, f"snap-facebook:{node}"))


def write_all_viewers(path, graph):
    """Stream compact B0/B2 expectations. Node indices follow the fixture's sorted UUIDs."""
    with path.open("w", encoding="utf-8") as stream:
        for user in range(len(graph.nodes)):
            base, cn = graph.candidates(user, 500)
            near, far = base[cn[base] > 0], base[cn[base] == 0]
            aa = graph.aa_scores(user)
            reordered = graph.order(near, aa)
            paths = np.bincount(graph.dst, weights=cn[graph.src], minlength=len(graph.nodes))
            row = {
                "viewer": user,
                "cn": near.tolist(), "counts": cn[near].tolist(),
                "aa": reordered.tolist(), "scores": aa[reordered].tolist(),
                "far": far.tolist(), "paths": paths[far].tolist(),
            }
            stream.write(json.dumps(row, separators=(",", ":")) + "\n")


def write_fixture(path, snap=False, all_viewers=False):
    if snap:
        nodes, full_edges, _ = load_dataset("snap-facebook", False)
        edges, _ = split_edges(full_edges, 3101)
    else:
        nodes, edges = fixture()
    graph = VariantTopology(nodes, edges)
    if snap:
        counts = {}
        for i, node in enumerate(graph.nodes):
            if graph.degree[i] == 0:
                continue
            neighbors = graph.matrix[i].nonzero()[0]
            cn = graph.matrix[neighbors].sum(axis=0)
            near = (graph.matrix[i] == 0) & (cn > 0)
            near[i] = False
            counts[node] = (int(graph.degree[i]), int(near.sum()))
        workloads = {
            "few": next(node for node, (degree, near) in counts.items()
                        if 1 <= degree <= 5 and 1 <= near < 100),
            "medium": next(node for node, (degree, near) in counts.items()
                           if 6 <= degree <= 20 and 100 <= near < 500),
            "hub": max(counts, key=lambda node: counts[node][0]),
            "above_cap": next(node for node, (degree, near) in counts.items()
                              if 21 <= degree <= 100 and near > 500),
        }
        viewers = list(workloads.values())
    else:
        workloads = {"few": 0, "medium": 1000, "hub": 2000, "above_cap": 100}
        viewers = [0, 3, 5, 6, 8, 10, 100, 1000, 2000]
    methods = {"cn_v1": "loccoc_current", "aa_pool_v1": "aa_pool_v1",
               "aa_retrieve_v1": "aa_retrieve_v1"}
    cases = []
    workload_sizes = {}
    for viewer in viewers:
        user = graph.index[viewer]
        pools, near_count, far = graph.variant_rankings(user, 3101)
        if viewer in workloads.values():
            workload_sizes[graph_id(viewer)] = {"degree": int(graph.degree[user]), "near_count": near_count}
        base = pools["loccoc_current"]
        neighbors = graph.matrix[user].nonzero()[0]
        cn = graph.matrix[neighbors].sum(axis=0)
        aa = graph.aa_scores(user)
        paths3 = graph.matrix.T @ cn
        rankings = {}
        for algorithm, key in methods.items():
            rankings[algorithm] = [
                {"id": graph_id(graph.nodes[peer]), "distance": 3 if peer in far else 2,
                 "score": int(paths3[peer]) if peer in far else
                 (int(cn[peer]) if algorithm == "cn_v1" else float(aa[peer]))}
                for peer in pools[key]
            ]
        cases.append({"viewer": graph_id(viewer), "rankings": rankings})
        if not snap and viewer == 100:
            assert graph_id(104) not in {graph_id(graph.nodes[peer]) for peer in base}
            assert rankings["aa_retrieve_v1"][0]["id"] == graph_id(104)
    path.parent.mkdir(parents=True, exist_ok=True)
    if all_viewers:
        write_all_viewers(path.with_suffix(".jsonl"), graph)
    path.write_text(json.dumps({
        "nodes": sorted(map(graph_id, nodes)),
        "edges": [[graph_id(a), graph_id(b)] for a, b in edges],
        "cases": cases, "workloads": {key: graph_id(node) for key, node in workloads.items()},
        "workload_sizes": {key: workload_sizes[graph_id(node)] for key, node in workloads.items()},
        "name": "snap-facebook-train-3101" if snap else "synthetic",
        "edges_sha256": edge_digest(edges),
    }), encoding="utf-8")


if __name__ == "__main__":
    write_fixture(Path(sys.argv[1]), snap="--snap" in sys.argv[2:],
                  all_viewers="--all-viewers" in sys.argv[2:])
