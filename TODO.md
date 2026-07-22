# TODO

## Next milestone

- Manually verify every machine-seeded safety rule against the full current Livsmedelsverket pages/PDF and record reviewer/date.
- Reconstruct exact quantities and steps for household recipes from conversation/kitchen notes, starting with dumplings, flatfish fish balls and pistachio pasta.
- Map household recipe ingredients only after quantities and preparation are known.
- Expand the ingredient dictionary and normalization aliases; 118,713 of 254,755 imported ICA ingredient rows currently have a normalized ingredient link, while every original line remains FTS-searchable.
- Re-run the resumable ICA detail crawler periodically to pick up source recipe updates, then audit only changed or failed pages.
- Expand structured ingredient normalization and quantity parsing beyond the unit conversions already used by shopping-list aggregation.
- Add drag-and-drop meal rearrangement; the current planner edits each breakfast/lunch/dinner slot through a search dialog.
- Package and test non-Windows Godot-SQLite binaries before claiming macOS/Linux export support.
- Add streaming token rendering and user-visible editing of individual long-term assistant preferences.

## Environment notes

- `pytest` is not installed; current tests use the Python standard-library `unittest` runner.
- Main Livsmedelsverket pages return HTTP 403 to automated direct retrieval; human browser verification is required.
