# Godot tests

Run the navigation smoke test from the repository root:

```powershell
& "C:\path\to\Godot.exe" --headless --path . --script res://godot/tests/navigation_smoke.gd
```

The test loads the main scene and verifies that all six sidebar entries switch
between the dashboard and their module content without script errors.
