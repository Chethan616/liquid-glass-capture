# liquid-glass-capture

A small SwiftUI app that GitHub Actions runs in the iOS Simulator to screenshot system glass effects.

- `App/` – SwiftUI app. Launch with `-scene kind:background:variant`, e.g. `shapes:checker:regular`.
  Kinds: `plain`, `shapes`, `sizes`, `container`, `controls`, `press`, `merge`, `toolbar`, `tabbar`.
  Variants: `regular`, `clear`, `tinted`, `tintedclear`, `interactive`.
- `App/Backgrounds.swift` – exact pixel definitions of every background (also written into each JSON).
- `UITests/` – XCUITest interactions recorded to video.
- `scripts/ci.sh` – builds, boots a simulator, captures light/dark/accessibility stills and videos.
- `captures/` – written by the workflow: `light/`, `dark/`, `a11y/`, `video/`, `meta/`, `logs/`.
  Every PNG has a JSON beside it with each glass frame in points and the screen scale.

Only Apple's public SwiftUI APIs are used (`glassEffect`, `GlassEffectContainer`, `.buttonStyle(.glass)`, `.glassProminent`).

Run the workflow by hand (Actions → capture → Run workflow) with `subset` = `full` (all stills and videos, ~75 min),
`lum` (uniform grey/colour backgrounds), `extra` (size series) or `pos` (position-code background for refraction).
Results are merged into `captures/`.
