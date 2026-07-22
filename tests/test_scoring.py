from __future__ import annotations

import unittest

from gravid_recipe_master.scoring import DEFAULT_WEIGHTS, calculate_overall_score


class ScoringTests(unittest.TestCase):
    def test_default_weights_sum_to_one(self) -> None:
        self.assertAlmostEqual(1.0, sum(DEFAULT_WEIGHTS.values()))

    def test_avoid_is_capped_at_twenty(self) -> None:
        scores = {name: 100.0 for name in DEFAULT_WEIGHTS}
        self.assertEqual(20.0, calculate_overall_score("AVOID", scores))

    def test_safe_score_uses_weighted_components(self) -> None:
        scores = {name: 80.0 for name in DEFAULT_WEIGHTS}
        self.assertEqual(80.0, calculate_overall_score("SAFE", scores))


if __name__ == "__main__":
    unittest.main()
