"""Create a small replayable LocCoc demo from the pinned SNAP training graph."""

import argparse
import csv
import json
from pathlib import Path

import numpy as np
from evaluate import edge_digest, split_edges
from evaluate_variants import VariantTopology, load_dataset
from make_cypher_fixture import graph_id

SEED = 3101
ROLES = ("dismiss", "cancel", "reject", "block", "accept_unfriend", "privacy", "control")


def make_fixture():
    nodes, edges, source = load_dataset("snap-facebook", False)
    train, held_out = split_edges(edges, SEED)
    full = VariantTopology(nodes, train)
    training_neighbors = {node: set() for node in nodes}
    answers = {node: set() for node in nodes}
    for pairs, adjacency in ((train, training_neighbors), (held_out, answers)):
        for a, b in pairs:
            adjacency[a].add(b)
            adjacency[b].add(a)

    # Pick the first eligible UUID in a bounded two-hop ball. Including every
    # neighbor of each bridge preserves the viewer's two-hop scores.
    for viewer in full.nodes:
        friends = training_neighbors[viewer]
        if not 3 <= len(friends) <= 12:
            continue
        ball = {viewer, *friends}.union(*(training_neighbors[n] for n in friends))
        if not 55 <= len(ball) <= 90 or not answers[viewer] & ball:
            continue
        induced = [(a, b) for a in ball for b in training_neighbors[a] & ball if a < b]
        if len(induced) > 400:
            continue
        local = VariantTopology(ball, sorted(induced))
        index = local.index[viewer]
        ranks, near, far = local.variant_rankings(index, SEED)
        b0, b2 = ranks["loccoc_current"], ranks["aa_pool_v1"]
        if b0[:10] != b2[:10] and near >= 12:
            break
    else:
        raise RuntimeError("SNAP split has no suitable social demo")

    bridge_indices = np.flatnonzero(local.matrix[index])
    common = local.matrix[bridge_indices].sum(axis=0)
    scores = local.aa_scores(index)
    users = [
        {"id": graph_id(node), "username": f"demo_{n:03}", "displayName": f"Bạn thử {n:03}"}
        for n, node in enumerate(local.nodes, 1)
    ]
    b0_position = {peer: rank for rank, peer in enumerate(b0, 1)}
    top10 = [
        {
            "id": users[peer]["id"], "username": users[peer]["username"],
            "b2Rank": rank, "b0Rank": b0_position[peer],
            "commonFriends": int(common[peer]), "adamicAdar": float(scores[peer]),
            "bridgeDegrees": sorted(
                int(local.degree[bridge]) for bridge in bridge_indices if local.matrix[bridge, peer]
            ),
            "heldOutEdge": local.nodes[peer] in answers[viewer],
        }
        for rank, peer in enumerate(b2[:10], 1)
    ]
    assert not set(b2[:10]) & far
    for peer in b2[:len(ROLES)]:
        reverse, _, _ = local.variant_rankings(peer, SEED)
        assert index in reverse["aa_pool_v1"]
    return {
        "dataset": source, "seed": SEED, "trainEdgesSha256": edge_digest(train),
        "viewerId": users[index]["id"], "viewerTrainDegree": int(local.degree[index]),
        "viewerTwoHopCount": near,
        "users": users,
        "friendships": [[graph_id(a), graph_id(b)] for a, b in sorted(induced)],
        "roles": dict(zip(ROLES, (users[peer]["id"] for peer in b2[:len(ROLES)]), strict=True)),
        "b0Ranking": [users[peer]["id"] for peer in b0],
        "b2Ranking": [users[peer]["id"] for peer in b2],
        "top10": top10,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    fixture = make_fixture()
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / "social-fixture.json").write_text(
        json.dumps(fixture, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    for filename, rows in (("profiles.csv", fixture["users"]), ("top10.csv", fixture["top10"])):
        with (args.output / filename).open("w", newline="", encoding="utf-8-sig") as stream:
            writer = csv.DictWriter(stream, fieldnames=list(rows[0]))
            writer.writeheader()
            writer.writerows(rows)
    with (args.output / "friendships.csv").open("w", newline="", encoding="utf-8-sig") as stream:
        writer = csv.writer(stream)
        writer.writerow(["userIdA", "userIdB"])
        writer.writerows(fixture["friendships"])
    print(f"{len(fixture['users'])} profiles, {len(fixture['friendships'])} friendships: {args.output}")


if __name__ == "__main__":
    main()
