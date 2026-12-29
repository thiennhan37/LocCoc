import math
from unittest import TestCase

import numpy as np

from evaluate import metrics, ranks, summarize
from pilot import grade


class MetricTests(TestCase):
    def test_recall_uses_full_gallery_and_precision_penalizes_empty_slots(self):
        result = metrics([1, 4], [1, 2, 3])
        self.assertEqual(result["p3"], 1/3)
        self.assertEqual(result["recall10"], 1/3)
        self.assertAlmostEqual(result["ndcg10"], 1/sum(1/math.log2(i) for i in (2, 3, 4)))

    def test_expected_empty_is_scored_separately(self):
        self.assertEqual(metrics([1], []), {"falseAnswer": 1})
        self.assertEqual(grade([], {}), {"falseAnswer": 0})

    def test_graded_secondary_match_gets_credit_only_for_ndcg(self):
        result = grade(["detail", "main"], {"detail": 1, "main": 2})
        self.assertEqual(result["p3"], 1/3)
        self.assertEqual(result["recall10"], 1)
        self.assertLess(result["ndcg10"], 1)
        self.assertGreater(result["ndcg10"], 0)

    def test_same_intent_variants_get_one_vote(self):
        query_rows = [{"intent": "one", "metrics": {"p3": 1}},
                      {"intent": "one", "metrics": {"p3": 1}},
                      {"intent": "two", "metrics": {"p3": 0}}]
        self.assertEqual(summarize(query_rows)["p3"], 0.5)
        self.assertEqual(ranks(np.array([0.1, 0.1, 0.2])).tolist(), [2, 3, 1])
