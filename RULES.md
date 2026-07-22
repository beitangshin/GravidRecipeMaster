# Pregnancy-safety rules

Rules live in `data/seeds/pregnancy_rules.json` and are copied to the `pregnancy_rules` table. Application logic evaluates structured JSON conditions; safety decisions must not be scattered across scrapers or UI code.

## Precedence

Outcome precedence is `AVOID` → `REVIEW_REQUIRED` → `SAFE_WITH_MODIFICATION` → `SAFE`. An incomplete evidence record triggers `REVIEW_REQUIRED`. Any `AVOID` recipe has its overall score capped at 20.

## Current source status

The ruleset was accessed on 2026-07-22. Automated direct retrieval of the main Livsmedelsverket pregnancy page and English PDF returned HTTP 403. Official indexed pages, current official Q&A pages, reports, source review dates, and the following primary URLs were used to establish a conservative machine-seeded baseline:

- https://www.livsmedelsverket.se/matvanor-halsa--miljo/kostrad/gravida/mat-att-undvika/
- https://www.livsmedelsverket.se/4aac69/globalassets/publikationsdatabas/andra-sprak/rad-om-mat-till-dig-som-ar-gravid/advice-about-food-for-you-who-are-pregnant.pdf
- https://fragor.livsmedelsverket.se/org/livsmedelsverket/d/kan-gravida-ata-sushi-6sr8/
- https://www.livsmedelsverket.se/matvanor-halsa--miljo/kostrad/gravida/ata-julbord-gravid/
- https://www.livsmedelsverket.se/livsmedel-och-innehall/bakterier-virus-parasiter-och-mogelsvampar1/bakterier/salmonella/
- https://www.livsmedelsverket.se/matvanor-halsa--miljo/kostrad/gravida/hur-far-jag-tillrackligt-med-naring
- https://www.livsmedelsverket.se/livsmedel-och-innehall/tillagning-forvaring-hallbarhet/forvaring-av-kyld-mat/

No rule has yet been marked `HUMAN_VERIFIED`. Each exported rule carries its URL, access date, source summary, source review date when visible, and verification notes.

## Important interpretations

- Raw fish is not blanket-banned. Newly made/newly packed sushi, species limits, origin and parasite controls matter.
- Cold-smoked/cured fish is not blanket-banned. Packaging date, freshness and storage conditions matter.
- Swedish egg advice must not be replaced with non-Swedish blanket rules; origin is recorded for raw/runny use.
- Pasteurization alone is not sufficient to classify every cold soft cheese.
- Liver is different from liver pâté in the official guidance.
- Foods that may cause bloating are symptom flags, not pregnancy hazards.

Human review must update the seed version and add a migration rather than rewriting historical database decisions silently.

