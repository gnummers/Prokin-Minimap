# Repository Guidelines

## Project Structure & Module Organization
This repository is a World of Warcraft addon. The runtime source lives at the repo root:
- `Prokin-Minimap.lua` - main addon logic
- `Prokin-Minimap-Ledger.lua` - gold ledger and history tracking
- `Prokin-Minimap-GoldTracker.lua` - income/expense tracking helpers
- `Prokin-Minimap.toc` - addon manifest loaded by the game
- `Media/` - addon art and icons
- `CurseForge/` - packaging outputs and release artifacts

Keep gameplay-facing logic in the Lua files above. Use `README.md` for user-facing setup notes and `CHANGELOG.md` for release history.

## Build, Test, and Development Commands
There is no formal build system or automated test runner in this repository.
- `Copy-Item .\Prokin-Minimap\* C:\World of Warcraft\_anniversary_\Interface\AddOns\Prokin-Minimap\ -Recurse` - install the addon for local testing.
- `git status --short` - verify only intended files changed.
- `git diff -- Prokin-Minimap.lua` - review Lua changes before packaging.

For release validation, load the addon in-game and confirm the minimap, tooltip, and gold-tracking flows still work.

## Coding Style & Naming Conventions
Follow the style already used in the Lua sources:
- Use tabs for indentation in Lua blocks.
- Prefer `local` for file-scoped state and constants in `UPPER_SNAKE_CASE`.
- Use descriptive CamelCase function names such as `RefreshMinimap` and `SetMinimapSize`.
- Keep addon IDs and saved-variable names aligned with existing patterns, for example `ProkinMinimapDB`.

Avoid broad refactors that mix style changes with behavior changes.

## Testing Guidelines
No unit-test framework is currently configured. Validate changes manually in-game:
- Reload the UI after editing.
- Check `/pkm` commands, minimap resizing, widget positioning, and gold ledger output.
- Verify `Prokin-Minimap.toc` still lists the correct Lua files in load order.

## Commit & Pull Request Guidelines
Commit history uses short imperative subjects, often prefixed with `Fix:`, `Add`, `Update`, or `Release`. Keep commits focused and mention the user-visible effect.

Pull requests should include:
- A brief summary of behavior changes
- Steps used to verify the addon in-game
- Screenshots or short clips for UI changes
- Links to related issues or release notes when relevant

## Security & Configuration Tips
Do not commit personal addon settings or local game-path assumptions. Treat `ProkinMinimapDB` as runtime data only, and keep file paths compatible with standard WoW addon folders.
