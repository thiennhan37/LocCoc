import csv
import json
import math
import tempfile
import unittest
from pathlib import Path

import evaluate as ev


class EvaluationTests(unittest.TestCase):
    def test_metrics_hand_computed_and_missing_slots(self):
        values = ev.metrics([2, 3, 4], {2, 4, 9}, 5)
        self.assertEqual(values["precision"], 2 / 5)
        self.assertEqual(values["recall"], 2 / 3)
        self.assertEqual(values["ndcg"], 1.5 / (1 + 1 / math.log2(3) + 0.5))
        self.assertEqual(values["full_k"], 0)
        self.assertEqual(ev.metrics([], {1}, 10)["ndcg"], 0)

    def test_parser_rejects_invalid_or_duplicate_edges(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "edges.txt"
            for content in ("1 1\n", "1 2\n2 1\n", "-1 2\n", "1 2 3\n", ""):
                path.write_text(content)
                with self.assertRaises(ValueError):
                    ev.load_edges(path)
            path.write_text("# comment\n2 1\n2 3\n")
            self.assertEqual(ev.load_edges(path), [(1, 2), (2, 3)])

    def test_split_is_reproducible_without_bidirectional_leakage(self):
        edges = [(a, b) for a in range(10) for b in range(a + 1, 10)]
        train, test = ev.split_edges(edges, 42)
        self.assertEqual((train, test), ev.split_edges(list(reversed(edges)), 42))
        self.assertEqual(len(test), 9)
        self.assertEqual(set(train) | set(test), set(edges))
        graph = ev.Topology(range(10), train)
        for a, b in test:
            self.assertEqual(graph.matrix[graph.index[a], graph.index[b]], 0)
            self.assertEqual(graph.matrix[graph.index[b], graph.index[a]], 0)

    def test_production_order_against_independent_simple_path_oracle(self):
        # Enumerate actual paths independently of NumPy A^2/A^3 calculations.
        for seed in range(15):
            rng = ev.random.Random(seed)
            nodes = range(9)
            edges = [
                (a, b) for a in nodes for b in nodes if a < b and rng.random() < 0.3
            ]
            graph = ev.Topology(nodes, edges)
            adjacency = {node: set() for node in nodes}
            for a, b in edges:
                adjacency[a].add(b)
                adjacency[b].add(a)
            for user in nodes:
                counts = {2: {}, 3: {}}

                def walk(path, counts=counts, user=user, adjacency=adjacency):
                    depth, last = len(path) - 1, path[-1]
                    if depth in counts and last != user and last not in adjacency[user]:
                        counts[depth][last] = counts[depth].get(last, 0) + 1
                    if depth < 3:
                        for peer in adjacency[last] - set(path):
                            walk(path + [peer])

                walk([user])
                for cap in (1, 3, 500):
                    near = sorted(
                        counts[2], key=lambda x: (-counts[2][x], graph.index[x])
                    )[:cap]
                    far = sorted(
                        set(counts[3]) - set(counts[2]),
                        key=lambda x: (-counts[3][x], graph.index[x]),
                    )
                    expected = near + far[: cap - len(near)]
                    actual, cn = graph.candidates(graph.index[user], cap)
                    self.assertEqual([graph.nodes[x] for x in actual], expected)
                    for node, count in counts[2].items():
                        self.assertEqual(cn[graph.index[node]], count)

    def test_isolated_users_and_baselines_are_safe(self):
        graph = ev.Topology(range(6), [(0, 1), (1, 2), (2, 3), (1, 4)])
        rankings, pool = graph.rankings(graph.index[5], 42, 10)
        self.assertEqual(pool, [])
        self.assertEqual(rankings["loccoc_current"], [])
        self.assertEqual(len(rankings["random_global"]), 5)
        rankings, pool = graph.rankings(graph.index[0], 42, 10)
        for method, ranking in rankings.items():
            self.assertEqual(len(ranking), len(set(ranking)))
            self.assertNotIn(graph.index[0], ranking)
            self.assertNotIn(graph.index[1], ranking)
            if method != "random_global":
                self.assertEqual(set(ranking), set(pool))
        self.assertEqual(rankings, graph.rankings(graph.index[0], 42, 10)[0])

    def test_jaccard_and_adamic_adar_against_set_formulas(self):
        edges = [(0, 1), (0, 2), (1, 3), (1, 4), (1, 5), (2, 4), (3, 6), (4, 6)]
        graph = ev.Topology(range(7), edges)
        adjacency = {graph.index[node]: set() for node in range(7)}
        for a, b in edges:
            x, y = graph.index[a], graph.index[b]
            adjacency[x].add(y)
            adjacency[y].add(x)
        for user, user_neighbors in adjacency.items():
            predictions, pool = graph.rankings(user, 42, 10)
            jaccard, aa = {}, {}
            for peer in pool:
                common = user_neighbors & adjacency[peer]
                jaccard[peer] = len(common) / len(user_neighbors | adjacency[peer])
                aa[peer] = sum(
                    1 / math.log(len(adjacency[bridge])) for bridge in common
                )
            self.assertEqual(
                predictions["jaccard"], sorted(pool, key=lambda x: (-jaccard[x], x))
            )
            self.assertEqual(
                predictions["adamic_adar"], sorted(pool, key=lambda x: (-aa[x], x))
            )

    def test_small_end_to_end_report_retains_all_hidden_edge_endpoints(self):
        edges = [
            (0, 1),
            (1, 2),
            (2, 3),
            (3, 4),
            (4, 5),
            (5, 6),
            (1, 4),
            (2, 5),
            (6, 7),
            (7, 8),
        ]
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory)
            result = ev.evaluate_seed(edges, 42, [5, 10], output)
            partitions = json.loads((output / "split-42.json").read_text())
            endpoints = {node for pair in partitions["test"] for node in pair}
            self.assertEqual(result["evaluated_users"], len(endpoints))
            self.assertEqual(result["train_edges"] + result["test_edges"], len(edges))
            with (output / "users-42.csv").open(newline="") as stream:
                rows = list(csv.DictReader(stream))
            self.assertEqual(len(rows), len(endpoints) * len(ev.METHODS) * 2)
            self.assertEqual({int(row["node"]) for row in rows}, endpoints)
            measured = [
                float(row["recall"])
                for row in rows
                if row["method"] == "loccoc_current" and row["k"] == "10"
            ]
            self.assertEqual(
                result["metrics"]["loccoc_current"]["10"]["recall"],
                ev.statistics.fmean(measured),
            )

    def test_seed_summary_uses_sample_standard_deviation(self):
        runs = [
            {"metrics": {method: {"10": {"recall": value}} for method in ev.METHODS}}
            for value in (0.2, 0.4, 0.6)
        ]
        stats = ev.summarize(runs, [10])["loccoc_current"]["10"]["recall"]
        self.assertAlmostEqual(stats["mean"], 0.4)
        self.assertAlmostEqual(stats["stddev"], 0.2)


if __name__ == "__main__":
    unittest.main()
