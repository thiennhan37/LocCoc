import json
import math
import tempfile
import unittest
from pathlib import Path

import networkx as nx
import numpy as np
from evaluate import Topology
from evaluate_variants import VariantTopology, dump_csv
from export_b0_b2 import check_replay
from make_cypher_fixture import fixture, write_all_viewers


class Variants(unittest.TestCase):
    def setUp(self):
        nodes, edges = fixture()
        self.graph = VariantTopology(nodes, edges)
        self.oracle = nx.Graph()
        self.oracle.add_nodes_from(nodes)
        self.oracle.add_edges_from(edges)

    def pool(self, viewer):
        pools, count, far = self.graph.variant_rankings(self.graph.index[viewer], 3101)
        return {key: [self.graph.nodes[n] for n in pool] for key, pool in pools.items()}, count, far

    def test_hand_calculation_and_ties(self):
        a = self.graph.aa_scores(self.graph.index[10])
        self.assertAlmostEqual(a[self.graph.index[15]], 1 / math.log(3))
        self.assertAlmostEqual(a[self.graph.index[14]], 2 / math.log(21))
        self.assertGreater(a[self.graph.index[15]], a[self.graph.index[14]])
        self.assertEqual(a[self.graph.index[14]], a[self.graph.index[17]])
        pools, _, _ = self.pool(10)
        self.assertLess(pools["loccoc_current"].index(14), pools["loccoc_current"].index(15))
        self.assertLess(pools["aa_pool_v1"].index(15), pools["aa_pool_v1"].index(14))

    def test_numpy_matches_networkx(self):
        for viewer in [0, 2, 3, 5, 6, 8, 10, 100, 1000, 2000]:
            eligible = set(self.oracle) - set(self.oracle[viewer]) - {viewer}
            scores = self.graph.aa_scores(self.graph.index[viewer])
            oracle = nx.adamic_adar_index(self.oracle, ((viewer, peer) for peer in eligible))
            for _, peer, expected in oracle:
                self.assertTrue(np.isfinite(scores[self.graph.index[peer]]))
                self.assertAlmostEqual(scores[self.graph.index[peer]], expected, delta=1e-10)

    def test_underfill_disconnection_and_priority(self):
        pools, count, far = self.pool(0)
        self.assertEqual(count, 1)
        self.assertEqual({self.graph.nodes[n] for n in far}, {3, 4})
        self.assertEqual(pools["aa_two_hop_v1"], [2])
        for method in ["loccoc_current", "aa_pool_v1", "aa_retrieve_v1"]:
            self.assertEqual(pools[method][0], 2)
        self.assertEqual(self.pool(8)[0]["aa_pool_v1"], [])
        self.assertEqual(self.pool(6)[0]["aa_retrieve_v1"], [])
        self.assertEqual(pools["aa_retrieve_v1"].count(4), 1)

    def test_candidate_cutoff_before_or_after_aa(self):
        pools, count, far = self.pool(100)
        self.assertEqual(count, 502)
        self.assertFalse(far)
        self.assertEqual(len(pools["aa_pool_v1"]), 500)
        self.assertEqual(set(pools["aa_pool_v1"]), set(pools["loccoc_current"]))
        self.assertNotIn(104, pools["aa_pool_v1"])
        self.assertEqual(pools["aa_retrieve_v1"][0], 104)

    def test_preserves_legacy_rankings(self):
        nodes, edges = fixture()
        baseline = Topology(nodes, edges)
        for viewer in [0, 10, 100, 1000, 2000]:
            index = baseline.index[viewer]
            old, _ = baseline.rankings(index, 3101, 20)
            new, _, _ = self.graph.variant_rankings(index, 3101)
            for method in ["adamic_adar", "loccoc_current", "random_global", "random_candidates"]:
                self.assertEqual(old[method], new[method][:20])

    def test_streamed_oracle_matches_both_pools_and_counts_converging_paths(self):
        graph = VariantTopology(range(7), [(0, 1), (0, 2), (1, 3), (2, 3),
                                           (1, 4), (3, 5), (4, 5)])
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "viewers.jsonl"
            write_all_viewers(output, graph)
            rows = [json.loads(line) for line in output.read_text().splitlines()]
        self.assertEqual(len(rows), len(graph.nodes))
        for user, row in enumerate(rows):
            pools, _, _ = graph.variant_rankings(user, 3101)
            self.assertEqual(row["viewer"], user)
            self.assertEqual(row["cn"] + row["far"], pools["loccoc_current"])
            self.assertEqual(row["aa"] + row["far"], pools["aa_pool_v1"])
        self.assertEqual(rows[graph.index[0]]["paths"], [3])

    def test_replay_rejects_changed_metrics_and_split_hashes(self):
        row = {"seed": 3101, "group": "all", "method": "aa_pool_v1", "k": 10, "ndcg": 0.5}
        split = {"seed": 3101, "users": 2, "train_edges": 2, "hidden_edges": 1,
                     "train_sha256": "train", "hidden_sha256": "hidden"}
        settings = {"dataset": "example", "seeds": [3101], "ks": [10], "cap": 500, "hidden_fraction": 0.2}
        current = dict(**settings, runs=[dict(**split, rows=[row])])
        prior = dict(**settings, splits=[split])
        with tempfile.TemporaryDirectory() as directory:
            reference = Path(directory) / "reference.csv"
            dump_csv(reference, [row])
            self.assertEqual(check_replay(current, prior, reference), [row])
            row["ndcg"] = 0.6
            with self.assertRaisesRegex(ValueError, "Metric mismatch"):
                check_replay(current, prior, reference)
            split["hidden_sha256"] = "mismatch"
            with self.assertRaisesRegex(ValueError, "Split mismatch"):
                check_replay(current, prior, reference)


if __name__ == "__main__":
    unittest.main()
