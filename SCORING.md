# Scoring

Each component score ranges from 0 to 100. The default deterministic overall formula is:

| Component | Weight |
|---|---:|
| Pregnancy safety | 25% |
| Household preference | 15% |
| Protein | 12% |
| Iron | 12% |
| Constipation friendliness | 12% |
| Ease | 8% |
| Budget | 6% |
| Meal prep | 5% |
| Freezer friendliness | 5% |

`src/gravid_recipe_master/scoring.py` validates that weights sum to 1. `AVOID` caps the total at 20. `REVIEW_REQUIRED` may be scored for internal prioritization but must never be displayed as pregnancy-safe.

Exact nutrition values will not be generated until quantities, serving yield and a legally accessible cited food-composition source are available. Iron scoring will later distinguish heme/non-heme sources and evidence-supported vitamin-C pairings. Constipation and low-bloating remain separate scores.

