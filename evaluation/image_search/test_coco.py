from unittest import TestCase, skipUnless

from coco_concepts import concepts
from coco_data import ARCHIVE, PILOT, gallery
from coco_eval import query_set, relevance, score_order


class CocoTests(TestCase):
    def test_conjunction_requires_both_classes_in_one_image(self):
        labels = {1: {0, 4}, 2: {4}, 3: {0, 5}}
        self.assertEqual(relevance(labels, [0, 4]), [1])
        self.assertEqual(relevance(labels, [4, 5]), [])
        self.assertEqual(score_order([], [1])["top1"], 0)
        self.assertEqual(score_order([2], [])["falseAnswer"], 1)

    def test_ambiguous_words_are_not_extra_animals(self):
        self.assertEqual(concepts("Cho mình xem ảnh có máy bay với"), ["airplane"])
        self.assertEqual(concepts("cho minh xem anh co xe may voi"), ["motorcycle"])
        self.assertEqual(concepts("Tìm chó với voi"), ["dog", "elephant"])
        self.assertEqual(concepts("con cho voi con voi"), ["dog", "elephant"])

    @skipUnless(ARCHIVE.exists(), "Download COCO128 for the integration check")
    def test_benchmark_partitions_and_pilot_scope(self):
        photos, labels = gallery()
        rows = query_set(labels)
        splits = {s: {r["intent"] for r in rows if r["split"] == s}
                  for s in ("train", "validation", "test")}
        self.assertEqual([len(v) for v in splits.values()], [18, 18, 36])
        self.assertEqual(len(set.union(*splits.values())), 72)
        pilot = {i: labels[i] for i in sorted(photos)[:20]}
        self.assertEqual(sum(bool(relevance(pilot, c)) for c in PILOT.values()), 7)
        self.assertFalse(relevance(pilot, (0, 4)))
        self.assertTrue(relevance(labels, (0, 4)))
