from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable, Mapping

from .paths import SEED_DIR

STATUS_PRIORITY = {
    "SAFE": 0,
    "SAFE_WITH_MODIFICATION": 1,
    "REVIEW_REQUIRED": 2,
    "AVOID": 3,
}


@dataclass(frozen=True)
class RuleResult:
    rule_id: str
    name: str
    outcome: str
    modification: str | None
    severity: int
    source_url: str


@dataclass(frozen=True)
class SafetyEvaluation:
    status: str
    reasons: tuple[str, ...]
    modifications: tuple[str, ...]
    official_rule_ids: tuple[str, ...]
    matched_rules: tuple[RuleResult, ...]


def load_rules(path: Path = SEED_DIR / "pregnancy_rules.json") -> list[dict[str, Any]]:
    document = json.loads(path.read_text(encoding="utf-8"))
    return list(document["rules"])


def _leaf_matches(condition: Mapping[str, Any], context: Mapping[str, Any]) -> bool:
    field = str(condition["field"])
    operator = condition.get("op", "eq")
    expected = condition.get("value")
    actual = context.get(field)
    if operator == "eq":
        return actual == expected
    if operator == "ne":
        return actual != expected
    if operator == "in":
        return actual in expected
    if operator == "not_in":
        return actual not in expected
    if operator == "truthy":
        return bool(actual)
    if operator == "falsy":
        return not bool(actual)
    if operator == "contains":
        return actual is not None and expected in actual
    if operator == "gte":
        return actual is not None and actual >= expected
    if operator == "lte":
        return actual is not None and actual <= expected
    raise ValueError(f"Unsupported rule operator: {operator}")


def condition_matches(condition: Mapping[str, Any], context: Mapping[str, Any]) -> bool:
    if "all" in condition:
        return all(condition_matches(item, context) for item in condition["all"])
    if "any" in condition:
        return any(condition_matches(item, context) for item in condition["any"])
    if "not" in condition:
        return not condition_matches(condition["not"], context)
    return _leaf_matches(condition, context)


class RuleEngine:
    def __init__(self, rules: Iterable[Mapping[str, Any]]):
        self.rules = tuple(rule for rule in rules if rule.get("active", True))

    @classmethod
    def from_seed(cls, path: Path = SEED_DIR / "pregnancy_rules.json") -> "RuleEngine":
        return cls(load_rules(path))

    def evaluate(self, context: Mapping[str, Any]) -> SafetyEvaluation:
        matched: list[RuleResult] = []
        for rule in self.rules:
            if condition_matches(rule["condition"], context):
                matched.append(
                    RuleResult(
                        rule_id=str(rule["rule_id"]),
                        name=str(rule["name"]),
                        outcome=str(rule["outcome"]),
                        modification=rule.get("modification"),
                        severity=int(rule["severity"]),
                        source_url=str(rule["official_source_url"]),
                    )
                )
        status = max(
            (result.outcome for result in matched),
            key=lambda value: STATUS_PRIORITY[value],
            default="SAFE",
        )
        matched.sort(key=lambda result: (-result.severity, result.rule_id))
        return SafetyEvaluation(
            status=status,
            reasons=tuple(result.name for result in matched),
            modifications=tuple(
                result.modification for result in matched if result.modification
            ),
            official_rule_ids=tuple(result.rule_id for result in matched),
            matched_rules=tuple(matched),
        )


def cap_overall_score(status: str, score: float) -> float:
    bounded = max(0.0, min(100.0, score))
    return min(20.0, bounded) if status == "AVOID" else bounded
