# Crawler design

The crawler is not implemented yet. The current 23,399 ICA records came from the user-supplied `data/ICA_孕期菜谱全量策展.txt` export and were not independently fetched by this repository. A future crawler will run as a Python backend and will never live in the Godot UI.

Before enabling a source, record its robots URL, terms URL, public index/sitemap evidence, rate policy and last verification. Fetch only public pages or public APIs; do not bypass login, CAPTCHA, anti-bot controls or paywalls.

Every fetch will store requested URL, canonical URL, HTTP status, crawl timestamp, content hash, cache path and any error in `crawl_pages`. `crawl_jobs.checkpoint_json` makes category/index traversal resumable. Cached raw content will be archived rather than deleted.

Duplicate detection will combine canonical URL, normalized multilingual title, and ingredient-set similarity. Coverage reports will state “partial” unless a verified sitemap or complete traversal proves otherwise.

ICA recipes are the first source. Product matching and store inventory are separate concerns: generic ICA search terms do not imply that a product is currently stocked in a Solna store.
