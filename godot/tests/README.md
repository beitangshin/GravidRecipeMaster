# Godot tests

Run the Godot smoke tests from the repository root:

```powershell
$godot = "C:\path\to\Godot.exe"
& $godot --headless --path . --script res://godot/tests/sqlite_smoke.gd
& $godot --headless --path . --script res://godot/tests/repository_smoke.gd
& $godot --headless --path . --script res://godot/tests/navigation_smoke.gd
```

These tests verify the native SQLite connection, parameterized queries, Chinese,
English, and Swedish intent parsing, arbitrary ingredient exclusion, explicit
related-result fallback, dictionary and review-queue queries, six-screen
navigation, real result pagination, and combined smart-search rendering in the UI.
