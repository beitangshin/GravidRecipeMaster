# TODO

## Next milestone

- Manually verify every machine-seeded safety rule against the full current Livsmedelsverket pages/PDF and record reviewer/date.
- Reconstruct exact quantities and steps for household recipes from conversation/kitchen notes, starting with dumplings, flatfish fish balls and pistachio pasta.
- Map household recipe ingredients only after quantities and preparation are known.
- Expand the ingredient dictionary and normalization aliases; 118,713 of 254,755 imported ICA ingredient rows currently have a normalized ingredient link, while every original line remains FTS-searchable.
- Independently implement ICA robots/terms discovery, cache format and checkpointed public index parser if future refreshes must be reproduced locally.
- Add ingredient normalization, unit conversion and duplicate-detection tests before live crawling.
- Build the recipe-detail screen on top of the real SQLite repository, including ingredients, steps, safety modifications and source links.
- Implement deterministic weekly-plan generation and shopping-list persistence; those two UI modules intentionally report `NOT IMPLEMENTED` until real workflows exist.
- Package and test non-Windows Godot-SQLite binaries before claiming macOS/Linux export support.
- Add streaming token rendering and user-visible editing of individual long-term assistant preferences.

## Environment notes

- `pytest` is not installed; current tests use the Python standard-library `unittest` runner.
- Main Livsmedelsverket pages return HTTP 403 to automated direct retrieval; human browser verification is required.
