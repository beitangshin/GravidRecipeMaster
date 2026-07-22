# Crawler design

The current 23,399 ICA recipe index came from `data/ICA_孕期菜谱全量策展.txt`.
That source contains complete ingredient lines but explicitly omits servings and cooking
instructions. `gravid-recipes crawl-ica-details` now fills those fields from the
public `Recipe` JSON-LD embedded in each ICA recipe page. Crawling remains in the
Python backend and never runs inside the Godot UI.

Before enabling a source, record its robots URL, terms URL, public index/sitemap evidence, rate policy and last verification. Fetch only public pages or public APIs; do not bypass login, CAPTCHA, anti-bot controls or paywalls.

Every fetch stores requested URL, canonical URL, HTTP status, crawl timestamp,
content hash, structured gzip cache path and any error in `crawl_pages`.
`recipe_detail_crawls` records per-recipe coverage and retry state, while
`crawl_jobs.checkpoint_json` records run progress. Successful structured page data
is cached under ignored `cache/ica_recipe_details/`, so an interrupted run resumes
without requesting completed pages again. Only pages with both ingredients and at
least one instruction are marked complete.

The default policy uses six workers and a global eight-request-per-second ceiling,
with exponential retry for timeouts, HTTP 429 and transient 5xx responses. The
rate, worker count and timeout are configurable. ICA's robots file and the public
recipe sitemap were checked before enabling the detail crawl; the configured user
agent is not disallowed from these recipe URLs.

Typical resumable run:

```powershell
$env:PYTHONPATH = (Join-Path (Get-Location) 'src')
python -m gravid_recipe_master.cli crawl-ica-details --workers 6 --rate 8
```

Duplicate detection will combine canonical URL, normalized multilingual title, and ingredient-set similarity. Coverage reports will state “partial” unless a verified sitemap or complete traversal proves otherwise.

ICA recipes are the first source. Product matching and store inventory are separate concerns: generic ICA search terms do not imply that a product is currently stocked in a Solna store.
