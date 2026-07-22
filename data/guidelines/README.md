# Local guideline evidence library

This directory defines the project's private, local evidence library for pregnancy
nutrition and food-safety questions. The source manifest is `sources.json`; the
download lock is `manifest.lock.json`.

The prepared library currently contains 18 documents and 1,990 searchable chunks:

- Sweden: current Livsmedelsverket pregnancy food-safety, nutrition and Listeria
  pages, plus its English pregnancy-food booklet.
- Nordic region: Nordic Nutrition Recommendations 2023.
- United Kingdom: NICE NG247 and current NHS pregnancy food/vitamin guidance.
- International: WHO antenatal-care recommendations and EFSA dietary reference
  values.
- United States: ACOG healthy-eating guidance, CDC safer-food choices and the FDA
  pregnancy food-safety booklet.
- Canada: Health Canada safe-food handling and the Public Health Agency healthy
  pregnancy guide.
- China: NHC pregnancy weight-gain standard and China CDC pregnancy dietary
  guidance.
- Australia: Australian Dietary Guidelines.

Current Livsmedelsverket guidance has the highest priority for a user in Sweden.
Other jurisdictions are supplementary and must not silently override it. Every
retrieved chunk carries a stable `【LOCAL:...】` citation key, source URL, evidence
status, retrieval date and refresh deadline. Expired evidence triggers live-web
verification in the assistant.

Raw third-party documents and the derived SQLite file are intentionally ignored by
Git: they are local/private reference copies, not redistributable project assets.
Rebuild or refresh them from the official URLs with:

```powershell
$env:PYTHONPATH='src'
python -m gravid_recipe_master sync-guidelines
python -m gravid_recipe_master sync-guidelines --refresh
python -m gravid_recipe_master search-guidelines "孕妇 冷熏三文鱼 李斯特菌"
```

Only official public or openly licensed material belongs in this manifest. Do not
add pirated commercial nutrition books. Keep the source attribution and applicable
licence/copyright notice recorded for every source.
