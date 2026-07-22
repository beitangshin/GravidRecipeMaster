# TODO

## Next milestone

- Manually verify every machine-seeded safety rule against the full current Livsmedelsverket pages/PDF and record reviewer/date.
- Reconstruct exact quantities and steps for household recipes from conversation/kitchen notes, starting with dumplings, flatfish fish balls and pistachio pasta.
- Map household recipe ingredients only after quantities and preparation are known.
- Expand the ingredient dictionary and normalization aliases; 118,713 of 254,755 imported ICA ingredient rows currently have a normalized ingredient link, while every original line remains FTS-searchable.
- Complete and audit the resumable ICA detail crawl; retry only failed pages and verify ingredient/step/serving coverage before claiming completion.
- Add ingredient normalization, unit conversion and duplicate-detection tests before live crawling.
- Finish the recipe-detail, editable weekly-plan and shopping-list UI backed by real local data.
- Package and test non-Windows Godot-SQLite binaries before claiming macOS/Linux export support.
- Add streaming token rendering and user-visible editing of individual long-term assistant preferences.

## Environment notes

- `pytest` is not installed; current tests use the Python standard-library `unittest` runner.
- Main Livsmedelsverket pages return HTTP 403 to automated direct retrieval; human browser verification is required.
