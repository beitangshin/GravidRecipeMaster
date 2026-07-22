from __future__ import annotations

import unittest

from gravid_recipe_master.rules import RuleEngine, cap_overall_score, condition_matches


class ConditionTests(unittest.TestCase):
    def test_nested_conditions(self) -> None:
        condition = {
            "all": [
                {"field": "contains_liver", "op": "eq", "value": True},
                {"field": "kind", "op": "ne", "value": "liver_pate"},
            ]
        }
        self.assertTrue(condition_matches(condition, {"contains_liver": True, "kind": "liver"}))
        self.assertFalse(condition_matches(condition, {"contains_liver": True, "kind": "liver_pate"}))

    def test_unknown_egg_origin_is_not_treated_as_safe(self) -> None:
        engine = RuleEngine.from_seed()
        result = engine.evaluate(
            {
                "safety_evidence_complete": True,
                "raw_animal_food_type": "egg",
                "egg_origin": None,
            }
        )
        self.assertEqual("SAFE_WITH_MODIFICATION", result.status)
        self.assertIn("EGG-ORIGIN-001", result.official_rule_ids)


class RuleEngineRegressionTests(unittest.TestCase):
    def setUp(self) -> None:
        self.engine = RuleEngine.from_seed()

    def test_incomplete_recipe_requires_review(self) -> None:
        result = self.engine.evaluate({"safety_evidence_complete": False})
        self.assertEqual("REVIEW_REQUIRED", result.status)

    def test_raw_fish_is_reviewed_not_blanket_avoided(self) -> None:
        result = self.engine.evaluate(
            {
                "safety_evidence_complete": True,
                "raw_animal_food_type": "fish",
                "raw_food_controls_verified": False,
            }
        )
        self.assertEqual("REVIEW_REQUIRED", result.status)
        self.assertNotEqual("AVOID", result.status)

    def test_fully_controlled_raw_fish_is_not_matched(self) -> None:
        result = self.engine.evaluate(
            {
                "safety_evidence_complete": True,
                "raw_animal_food_type": "fish",
                "raw_food_controls_verified": True,
            }
        )
        self.assertEqual("SAFE", result.status)

    def test_cold_smoked_fish_requires_modification(self) -> None:
        result = self.engine.evaluate(
            {"safety_evidence_complete": True, "contains_cold_smoked_fish": True}
        )
        self.assertEqual("SAFE_WITH_MODIFICATION", result.status)

    def test_liver_is_avoid_and_caps_score(self) -> None:
        result = self.engine.evaluate(
            {
                "safety_evidence_complete": True,
                "contains_liver": True,
                "liver_product_type": "liver",
            }
        )
        self.assertEqual("AVOID", result.status)
        self.assertEqual(20.0, cap_overall_score(result.status, 95.0))

    def test_liver_pate_is_not_caught_by_liver_rule(self) -> None:
        result = self.engine.evaluate(
            {
                "safety_evidence_complete": True,
                "contains_liver": True,
                "liver_product_type": "liver_pate",
            }
        )
        self.assertEqual("SAFE", result.status)

    def test_alcohol_needs_control(self) -> None:
        result = self.engine.evaluate(
            {
                "safety_evidence_complete": True,
                "contains_alcohol": True,
                "alcohol_control_verified": False,
            }
        )
        self.assertEqual("SAFE_WITH_MODIFICATION", result.status)


if __name__ == "__main__":
    unittest.main()

