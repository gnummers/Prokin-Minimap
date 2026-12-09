# Extended Target Window Roadmap

## Goal
Add a WoW: Forever module to Prokin-Minimap that lists hostile NPCs actively attacking the player or a party/raid member. Order rows by caster, ranged, then other, with the final group ordered by proximity. Show health and active cast/channel name and progress. Gray indicates a confirmed uninterruptible cast. The window must resize and switch between vertical and horizontal layouts.

The reference is EverQuest Live's Extended Target Window. Its Auto Add Hater Targets option populates a shared aggro roster for the player, group, and raid. EverQuest expanded the default roster to 20 slots in August 2022. This module borrows the roster concept and adds the requested priority ordering and cast display. [EverQuest update notes](https://www.everquest.com/update-notes/eq-update-notes-8-17-2022) · [EverQuest target window reference](https://www.bonzz.com/eqslang.htm)

## Release-critical API constraint
WoW: Forever uses the modern Mainline UI architecture and Blizzard states that Midnight's addon restrictions, including secret values, also apply to Forever. Combat information may be displayable through supported widgets while being unreadable to addon Lua. The Forever API documentation marks threat, health, identity, comparisons, and casting APIs as conditionally secret. Consequently, reliable aggro membership, exact ordering, and cast presentation must each be validated in the client and context where the module is meant to work. No release claim should exceed those results. If the client does not expose enough information to determine who an enemy is attacking, a fully automatic EverQuest-style roster cannot be delivered with the authorized addon API. [Blizzard combat addon policy](https://worldofwarcraft.blizzard.com/en-us/news/24246290/combat-philosophy-and-addon-disarmament-in-midnight) · [Forever API notes](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes/notes) · [Forever unit API documentation](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua)

The threat APIs (`UnitThreatSituation` and `UnitDetailedThreatSituation`) are additional candidates to probe, but the Forever documentation marks their outputs as conditional on the unit-token pair. Threat level also cannot stand in for verified current targeting: a mob may have threat toward a group member without currently attacking that member. The secret-safe widget APIs can display protected health, cast text, and bar values; they do not let addon Lua branch on protected values to compact and sort only aggroing rows. Probe these APIs in the same solo/party/raid matrix, and keep the exact aggro gate as a release requirement. [Forever threat API reference](https://warcraft.wiki.gg/wiki/API_UnitThreatSituation) · [Secret-value handling and permitted widget use](https://warcraft.wiki.gg/wiki/Secret_Values)

## Milestones

### 1. Live API feasibility spike
**Work:** Record current Forever build. In solo outdoor combat, party dungeon combat, and raid combat, inspect enemy discovery through nameplates, unit tokens and combat events. Separately determine whether NPC identity, current victim, health, spell name, cast timing, interruptibility, and distance are readable, secret-but-displayable, or unavailable. Test victim comparisons against player, party and raid units through aggro starts, tank swaps, reset and death. Identify which roster contexts can be supported reliably.

**Acceptance:** A checked-in matrix records each field, API, context, observed secrecy, refresh source, and result. Aggro inclusion is proven from actual current targeting/attack behavior, not nameplate proximity, combat state, or a merely positive threat value. The matrix defines the supported contexts and documented fallback for unknown distance. This is a release gate.

Use this evidence sheet during the Prokin/Moose test. For each row, provoke real aggro and compare the Extended Target rows against the mob's actual target and attack animation. Note whether each value is readable or only displayable, and record any Lua error or blocked action.

| Context | Victim compare (`UnitIsUnit`) | Nameplate token / identity | Health bar | Cast name/progress | Gray uninterruptible state | Distance/order | Result |
|---|---|---|---|---|---|---|---|
| Solo outdoor | Pending | Pending | Pending | Pending | Pending | Pending | Pending |
| Five-player group | Pending | Pending | Pending | Pending | Pending | Pending | Pending |
| Raid | Pending | Pending | Pending | Pending | Pending | Pending | Pending |

In the live client, use `/pkm xtarget`, exercise `vertical`, `horizontal`, `lock`, `unlock`, and `reset`, then test with nameplates both enabled and disabled. Verify a mob that is fighting another group is excluded, a victim swap updates membership, and a dead/reset mob disappears. Record unknowns as failures of that context's release gate rather than inferring success from the visible health or cast bars.

### 2. Module architecture and persisted settings
**Work:** Add `Prokin-Minimap-ExtendedTarget.lua` and load it from `Prokin-Minimap.toc`. Gate the module to Forever so Anniversary behavior is unaffected. Add defaults and migration-safe settings under `ProkinMinimapDB`. Integrate access through `/pkm options` and add show/hide, lock, reset, row scale, dimensions, and orientation preferences.

**Acceptance:** Fresh and existing saved variables load without errors. The module does not break existing slash commands, options, threat display, or addon initialization.

### 3. Aggro roster and ordering
**Work:** Track eligible hostile NPCs using only supported in-game addon APIs and stable unit identities. Include a mob only when current target/attack state confirms it is targeting the player or a group/raid member. Remove rows on death, reset, loss of verified aggro, token removal, or group change. Deduplicate token changes. Order casters, ranged mobs, then others; keep known caster/ranged classification stable between casts. Sort the final category by actual enemy distance when available. If the API exposes only useful range bands, label/use those bands. If distance is unavailable, preserve stable order and mark proximity sorting unavailable in documentation.

**Acceptance:** No false inclusion from nearby neutral mobs, friendly players, another group's pull, or a mob that has reset. Test aggro starts, victim swaps, party and raid membership changes, duplicate names, nameplate loss, death and reset. Update frequency and maximum tracked enemies remain bounded during large pulls.

### 4. Health and casting rows
**Work:** Add a row for each roster member with name and health. Show spell name and progress for casts and channels when the unit APIs expose them. Render secret values only through Forever-supported display widgets. Map confirmed `notInterruptible` state to gray using a secret-safe color API if required. Distinguish unknown interruptibility from confirmed uninterruptible casts. Clear interrupted, finished, or stale cast state correctly.

For restricted values, forward health and cast start/end times to `StatusBar:SetValue` and `StatusBar:SetMinMaxValues`, which accept secret arguments from tainted callers in the Forever docs. Do not pass secret `LuaDurationObject` values to `StatusBar:SetTimerDuration`: that API is marked `AllowedWhenUntainted`. Pass secret interruptibility through `C_CurveUtil.EvaluateColorFromBoolean` and forward the returned color components directly to the status bar without inspecting them. See [Forever status-bar API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleStatusBarAPIDocumentation.lua) and [Forever curve API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/CurveUtilDocumentation.lua).

**Acceptance:** Verify health changes and cast timing render without Lua reading secret values. Test cast, channel, interruption, completion, no-cast, uninterruptible cast, unknown flag, and unit removal. Gray is only used when uninterruptibility is confirmed.

### 5. Movable, resizable layouts
**Work:** Create vertical rows and a horizontal card layout with the same semantic priority order. Add drag, resize, lock/unlock, reset position, sensible min/max bounds, and SavedVariables persistence. Keep frames clamped to screen and avoid combat-protected actions.

**Acceptance:** Position, dimensions, and orientation persist over reload and relog. Both layouts remain usable at minimum and maximum sizes, supported UI scales, and crowded pulls.

### 6. In-game validation and performance
**Work:** Smoke test on the current Forever build in solo outdoors, five-player dungeons, and raids. Check small and large pulls, caster/ranged ordering, proximity, current-target feedback, health, casts, cast gray state, group roster changes, resets, UI scaling, reload, and no-nameplate conditions. Inspect Lua errors, taint/blocked actions, stale rows, flicker, and frame time. Test coexistence with the existing threat module and nameplate addons.

**Acceptance:** Every supported-context scenario passes without forbidden API attempts, errors, stale roster entries, or unbounded scans. Confirm the module is inactive on Anniversary. If a context fails its aggro-membership gate, exclude that context from release claims or defer release.

### 7. Documentation and packaging
**Work:** Update README feature and compatibility notes, add user controls and requirements, document supported contexts and limitations, add changelog entry, and include the Lua module in the normal release package.

**Acceptance:** Clean-install the package into a Forever addon directory, confirm TOC ordering and module loading, verify free and visible source, then attach screenshots or a short mixed-pull clip to the release review.

## Blizzard policy review
A display-only module using the sanctioned in-game addon API appears consistent with Blizzard's published UI Add-On Development Policy, subject to implementation review. The policy requires free distribution, visible code, acceptable performance, no in-game advertising or donation solicitation, and compliance with the ToU/EULA. The EULA prohibits unauthorized automation, cheats, and data mining. Do not automate targeting or interrupts, read process memory, inspect packets, modify client files, or try to infer restricted information from hidden data. Respect secret-value handling and Blizzard's API restrictions. Blizzard can disable addon functionality at its discretion, and this research is not an approval or legal opinion. [Blizzard UI Add-On Development Policy](https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534) · [Blizzard EULA](https://www.blizzard.com/en-us/legal/08b946df-660a-40e4-a072-1fbde65173b1/blizzard-end-user-license-agreement)

## Repository fit
The addon currently supports interface versions `20506` and `16001`. The new module should be loaded in the TOC after foundational modules and before `Prokin-Minimap.lua` if the main options window needs to register its controls. Follow the existing tab-indented Lua style and keep new SavedVariables migration in the established database initialization flow.


## RankSentinel source review (2026-12-08)
The installed addon confirms `CombatLogGetCurrentEventInfo` is unavailable and switches to `UNIT_SPELLCAST_SUCCEEDED`, `UNIT_AURA`, and a 15-second `C_DamageMeter` poll. Its unit-event fallback filters to player, party/raid members, and their pets; its own comment notes that `UNIT_SPELLCAST_SUCCEEDED` does not provide the cast target. The damage-meter path attributes group damage/healing spells, not NPC victims or aggro. This is a useful precedent for collecting group spell activity, but it does not provide an aggro workaround for this module. Do not treat combat membership, group spell activity, or nameplate presence as proof of mob aggro. Source reviewed: `D:\World of Warcraft\_forever_\Interface\AddOns\RankSentinel\RankSentinel.lua` (event registration near lines 102-107, unit event near 172-213, damage-meter poll near 356-424).

## Current release assessment (2026-12-08)
**Milestone 1 remains unpassed; the current Lua file is an experimental prototype, not a release candidate.** No live Forever combat matrix is available in this checkout: the Forever client is installed but was not running during this review. The official Forever API reference marks `UnitIsUnit` as `SecretWhenUnitComparisonRestricted`, `UnitCastingInfo`/`UnitChannelInfo` as `SecretWhenUnitSpellCastRestricted`, and health reads as secret in restricted contexts. Addon code cannot branch on a secret victim comparison to maintain an exact aggro roster. The RankSentinel fallback does not supply enemy victim data. Therefore the requested aggro inclusion, category order, and group/raid coverage remain unproven for restricted combat and the feature must not be packaged or described as release-ready until the live feasibility matrix passes. Source: [Forever Unit API documentation](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua), entries for `UnitIsUnit`, `UnitCastingInfo`, `UnitChannelInfo`, `UnitHealth`, and `UnitHealthPercent`.

The module recognizes a caster when the non-secret `castBarID` is present and retains that classification while the same nameplate token remains assigned; it clears the observation when that token is removed or reassigned. This allows casting enemies to remain in the caster group between casts for the duration of the nameplate. Caster creatures that have not yet been observed casting, and ranged mobs without a role entry in `ExtendedTarget.MOB_ROLES`, remain unclassified. A maintained role database or client-visible role signal is still needed to guarantee the requested caster/ranged ordering for every mob. The cast API documents `castBarID` as never secret. [UnitCastingInfo](https://warcraft.wiki.gg/wiki/API_UnitCastingInfo) · [UnitChannelInfo](https://warcraft.wiki.gg/wiki/API_UnitChannelInfo)

## Default-on diagnostic evidence
`/pkm xtarget debug` collects a bounded one-second CSV-style sample by default; `/pkm xtarget debug off` opts out, `on` resumes, `status` reports the saved row count, and `clear` clears the history. The diagnostic records API access states, group context, synthetic nameplate tokens, inclusion, assigned role, and row order. It deliberately excludes names, GUIDs, health values, spell names, and victim identities. The log is stored under the separate SavedVariables global `ProkinMinimapExtendedTargetDebug.samples`, with a 9,000-line cap. After the tester runs `/reload` or logs out, the client writes it to the plain-text file `WTF/Account/<account>/SavedVariables/Prokin-Minimap.lua`. WoW addon Lua has no supported arbitrary file-writing API, so SavedVariables is the supported local-disk export. Share only the `ProkinMinimapExtendedTargetDebug` table, not unrelated account settings. [SavedVariables reference](https://warcraft.wiki.gg/wiki/SavedVariables)
