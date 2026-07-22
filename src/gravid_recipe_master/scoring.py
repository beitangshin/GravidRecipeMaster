from __future__ import annotations

from collections.abc import Mapping

from .rules import cap_overall_score

DEFAULT_WEIGHTS = {
    "pregnancy_safety_score": 0.25,
    "household_preference_score": 0.15,
    "protein_score": 0.12,
    "iron_score": 0.12,
    "constipation_score": 0.12,
    "ease_score": 0.08,
    "budget_score": 0.06,
    "meal_prep_score": 0.05,
    "freezer_score": 0.05,
}


def calculate_overall_score(
    status: str,
    scores: Mapping[str, float],
    weights: Mapping[str, float] = DEFAULT_WEIGHTS,
) -> float:
    if abs(sum(weights.values()) - 1.0) > 1e-9:
        raise ValueError("Score weights must sum to 1.0")
    missing = set(weights) - set(scores)
    if missing:
        raise ValueError(f"Missing component scores: {', '.join(sorted(missing))}")
    raw = sum(max(0.0, min(100.0, scores[name])) * weight for name, weight in weights.items())
    return round(cap_overall_score(status, raw), 2)

