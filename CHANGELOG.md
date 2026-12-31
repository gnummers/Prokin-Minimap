## v1.0.91
- Auction House upgrade scan: fixed purchases timing out after a scan until the Auction House was closed and reopened. The scanner now only asks the Auction House about random-stat listings while the Prokin tab is open, so nothing competes with your purchase on the Buy tab.
- Random-stat listing lookups are paced (at most 40 a second, and none while the Auction House is busy with another request), and the scan waits until the Auction House is ready before asking for its next page of results.

## v1.0.90
- Gold tracking now counts trade windows in both directions: gold and items you receive are recorded as Trade income, and gold and items you give are recorded as Trade expense (items valued at TSM market or vendor price).
- Traded items are no longer counted a second time as loot or used crafting materials, and cancelled or failed trades add nothing.
- The minimap tooltip shows a "Trades: +received / -given" line on days you've traded, and /pkm ledger now lists an Income Breakdown alongside the Expense Breakdown.

## v1.0.89
- Auction House upgrade scan: scoring now finishes in seconds instead of minutes. Random-stat items still waiting on the game are set aside until their data arrives instead of being retried every frame, and gear your class can't wear or isn't the right level for is ruled out before any costly lookup.
- Leaving the Prokin tab to buy an item and coming back no longer re-scores the scan. Unfinished scoring carries on while you're on other Auction House tabs, and equipping an item updates the gains right away.
- The scan status now shows "Scoring" and "Loading" separately, and a new scan started soon after another no longer gets stuck on "Loading".

## v1.0.88
- Auction House upgrade scan: fixed the scan never finishing and the high CPU use after it. Random-stat items kept being asked for again on every pass; now each item is requested once, items that never load are skipped after a few answers or 30 seconds, and each listing is scored only once.
- Random-stat items ("of the Owl", "of the Bear") are now scored with their real stats, using the item link the game gives for each listing, so far fewer are skipped and more upgrades are found.
- Large scans are scored a little at a time across frames, so the game no longer freezes after a scan. The status shows "Scoring N item(s)..." until it's done.

## v1.0.87
- Auction House upgrade scan: fixed a Lua error and a long delay when clicking Show on an upgrade. Listings now load as soon as the results appear, so Show opens Blizzard's buy window right away. If a listing is still loading, Show waits for it, and searches for the item by name after 3 seconds.

## v1.0.86
- Auction House upgrade scan: fixed the results for each slot changing over and over after a scan, and the high CPU use that came with it. The scan now only re-scores when an item it was still waiting for loads, never after the Auction House is closed, and only once per second at most.
- Random-stat items ("of the Bear", "of the Owl") are now listed separately with their own price and scored with their real stats. Any the scan can't identify are skipped and counted in the status line instead of being scored wrong.
- The "Loading N item(s)..." count in the scan status now stays up to date.

## v1.0.85
- Imp speech bubbles in dungeons and raids: WoW doesn't let addons touch bubbles there, so after an Imp line Prokin Minimap turns off WoW's say and NPC speech bubbles for 7 seconds, then turns them back on. Party and raid chat bubbles aren't affected, and the setting is always restored on zone change, logout or the next login.
- In the open world, an Imp bubble whose text the game hides from addons is now matched by timing, so it's hidden too.
- Added `/pkm imp test`: the next line you /say is treated as an Imp line, to check bubble hiding without an Imp. `/pkm imp debug` now also saves a speech bubble log in SavedVariables.

## v1.0.84
- Fixed the Imp's speech bubbles still showing. A bubble that appears late, once the Imp comes on screen, is now hidden too, and a hidden bubble stays hidden when the Imp goes off screen and back.
- `/pkm imp debug` now also says whether each Imp line's speech bubble was found and hidden.

## v1.0.83
- Fixed the Imp's Demonic lines still showing for its owner. Imp lines are now also recognised by the pet's name (your pet and your group's pets), Demonic from any warlock pet is hidden, and every NPC chat type is checked. Lines typed by players are never hidden.
- Added `/pkm imp debug`, which prints what the game sent for each NPC or pet line this session, to trace any line that still shows.

## v1.0.82
- Added "Hide Imp speech" (on by default). The warlock Imp's grumbling, such as "This better be the last one!" and its untranslated Demonic lines, no longer shows in chat or in speech bubbles, from your Imp or anyone else's. Turn it off in Options or with `/pkm imp off`. WoW does not let addons touch speech bubbles inside dungeons and raids, so those still show. Lines spoken during WoW Forever's chat lockdown can't be filtered. `/pkm imp` shows how many Imp lines were seen and hidden this session.
- Fixed the README, which still described the Extended Target log as on by default.

## v1.0.81
- Fixed the minimap icons shifting into a second column when the MinimapButtonButton tray is opened. Icons collected by MinimapButtonButton or a similar addon no longer take up space on the minimap border, and Prokin no longer resizes them.

## v1.0.80
- All debug logging is now off unless you turn it on. Extended Target diagnostics used to record by default; they now need `/pkm xtarget debug on`, and updating turns them off for everyone. Logs already saved are kept until you run `/pkm xtarget debug clear`.

## v1.0.79
- The Revelation proc now plays the raid-warning sound the instant the buff lands, even in combat. WoW Forever hides buffs from addons during combat, so the game itself now plays the sound (`C_UnitAuras.AddAuraSound`).
- Removed the Revelation banner. The option is now "Revelation proc sound".
- Added `/pkm rev` Revelation diagnostics, with opt-in logging (`/pkm rev debug on|off|log|clear`).

## v1.0.78
- Add opt-in, bounded threat display logging and expand `/pkm threat` diagnostics to identify per-mob hidden values and nameplate display gates.
- Compare the differential with the highest-threat other unit on each mob, and use Blizzard's relative-threat percentage as a single-value fallback when secret values prevent exact subtraction.

## v1.0.77-alpha
- Display the positive whole-number difference between your threat and the highest-threat other unit on each mob. Keep red/green/yellow/orange aggro and pull-margin colors.
- Package the threat meter corrections and existing Extended Target click diagnostics for alpha testing

## v1.0.76-alpha
- Repackage the current Extended Target click diagnostics and threat meter code for a fresh tester install

## v1.0.75-alpha
- Add click-sequence diagnostics that record immediate and delayed `PLAYER_TARGET_CHANGED` events for Extended Target row clicks
- Restore per-mob threat differences and label raw-only output when Forever hides values needed for a differential
- Select CurseForge game versions 2.5.5 and 1.60.1 for this alpha

## v1.0.74-alpha
- Restore direct per-mob threat differences, treat missing player threat rows as zero when the holder is readable, mark raw-only hidden-value fallback with `~`, and report that fallback in `/pkm threat`
- Re-uploaded the alpha under a new addon version after CurseForge rejected a duplicate v1.0.73 file; compatibility is selected for TBC Anniversary 2.5.5 and WoW: Forever 1.60.1

## v1.0.73-alpha
- Check enemy target membership with Forever's `UnitIsPlayerControlledOrGroupMember` API, retaining `UnitIsUnit` comparisons only as a fallback
- Remove the default target action so only hostile nameplate clicks target; friendly and neutral rows no longer fall through to a target action
- Keep click diagnostics from older schemas separate so the new header only describes current-format rows
- Replace direct ScrollFrame scroll calls with secure mouse-wheel handling that moves the secure row container in combat
- Clamp the saved scroll position when resizing the window so newly exposed rows do not remain scrolled out of view
- Guard drag and resize release handlers against combat lockdown if combat begins during a layout gesture

## v1.0.72-alpha
- Fix secure combat targeting on clients with `ActionButtonUseKeyDown` enabled by explicitly matching the secure button's execution phase to its registered LeftButtonUp click
- Record the secure button's `useOnKeyDown` setting with click diagnostics so future target-switch failures can distinguish configuration from client behavior
- Add persistent row scaling from 0.75x to 1.50x with `/pkm xtarget scale <value>`; apply geometry changes outside combat
- Reorder by known caster/ranged role and proximity outside combat, then freeze row positions in combat to preserve secure click targets
- Avoid repeating secure row anchoring on every scan when order is unchanged
- Keep the Extended Target feature marked experimental pending the live solo, party, and raid feasibility matrix

## v1.0.71 (alpha)
- Show your threat as one plain number while soloing without a pet; when hidden threat values prevent calculating a differential, display your own threat with the game's readable threat-status color
- Defer Extended Target window visibility changes until combat ends so refreshes do not call protected `Show()` or `Hide()` functions during combat
- Keep secure target rows visible with `UNKNOWN` status when API data is unavailable; show each scanned nameplate with an explicit aggro state instead of filtering non-aggro units into transparent clickable rows
- Stop Extended Target scans and diagnostic collection when the feature is disabled, and block lock changes during combat lockdown
- Document that stable combat click targeting prevents live row reordering by caster/ranged role or distance
- Please test the Extended Target window in and out of combat with Moose

## v1.0.70 (alpha)
- Show your threat as one plain number while soloing without a pet
- Defer Extended Target window visibility changes until combat ends so refreshes do not call protected `Show()` or `Hide()` functions during combat
- Please test the Extended Target window in and out of combat with Moose

## v1.0.69 (alpha)
- Switch Extended Target rows to `SecureActionButtonTemplate` so hardware clicks use the secure target action path on Forever, including in combat
- Record the selected secure button template and explain click-result semantics in the SavedVariables debug log
- Please test combat target switching with Moose; this alpha has not yet been verified in-game

## v1.0.68 (alpha)
- Configure Extended Target rows with the hostile-unit secure click attributes used by the Forever target-stack reference
- Log synthetic row setup and post-click results (including whether the unit became the current target) to the default-on SavedVariables debug text log; no character or NPC names are recorded
- Include `Bindings.xml` in the release package to prevent the missing bindings warning
- Combat target switching remains unverified in-game; please test this alpha with Moose and share the SavedVariables log if clicks still fail

## v1.0.67 (alpha)
- Include the addon's existing `Bindings.xml` in the release package so WoW can load Prokin's Mark Pack, Mark Mob, and Clear Marks key bindings
- Carry forward the Extended Target secure click-to-target alpha; combat targeting still needs Moose's in-game validation

## v1.0.66 (alpha)
- Use fixed secure buttons for nameplate slots so players can click visible Extended Target rows to target mobs in combat; row bindings and layout are prepared outside combat
- Fix secret-value scroll handling and avoid calling `TargetUnit()` from addon Lua
- Fixed rows preserve click-to-target mapping as aggro changes, so the live list is no longer sorted by caster, ranged role, or distance
- Extended Target targeting has not yet been confirmed in a live Forever combat test; please test with Moose

## v1.0.65
- Add the experimental WoW Forever Extended Target window with default-on display, enemy health and casts, movable and resizable vertical or horizontal layouts, and lock controls
- Classify an observed casting mob for its current nameplate lifetime using the cast bar's non-secret identifier; retain per-nameplate diagnostics in a bounded local SavedVariables log (`/pkm xtarget debug off` opts out)
- Document incomplete aggro visibility and caster/ranged classification under Forever's combat API restrictions; this feature has not been verified in live party or raid combat
- Simplify threat nameplate output to one signed difference against the current aggro holder, or the strongest challenger while tanking

## v1.0.64
- The threat number now sits to the right of the nameplate's health bar, centred on it, instead of above its right end
- When WoW Forever hides threat numbers in combat, nameplates now show raw threat values instead of a percentage: your threat and the threat of whoever holds aggro, like "1.6K / 2.1K", where the gap is the differential. The game lets addons show hidden values but not subtract them, so the single differential number appears whenever the values are readable. Once you hold aggro yourself, only your own threat shows. Colours stay as before: green while safe, orange when about to pull, red once you have

## v1.0.63
- Fixed the threat differential not showing while tanking alone or with no one else on the threat table: it now shows what a newcomer in melee range would need to pull aggro (110% of your threat)
- Fixed nameplates already on screen after a login or `/reload` never getting a threat number
- Fixed the threat differential not showing while a pet tanks (such as a warlock's or hunter's) when the game hides the pet's threat: the number now comes from your own threat percentage, which is already measured against whoever holds aggro
- When WoW Forever hides threat numbers from addons, which it can do in combat, nameplates now show the game's own threat percentage instead of nothing, like the tooltip's "40% Threat": green while safe, orange when you're about to pull, red once you have (green for a tank holding aggro). The game lets addons display that value but not calculate with it, so the differential needs readable numbers
- Added `/pkm threat`: target an enemy in combat and run it to see each step of the threat differential (nameplate found, Plater or Blizzard health bar, whether the game hides the threat values, your threat, the group's threat, and what shows)

## v1.0.62
- Added a threat differential on nameplates, for Plater or Blizzard's own nameplates, based on Zyin's [Threat to Aggro on Nameplates](https://wago.io/8UfXpy5hB) WeakAura. In combat, each enemy nameplate shows a number above the right end of its health bar:
  - While you tank it: how much more threat the next player needs before they pull aggro off you, like "+4.2k"
  - Otherwise: how much more threat you can build before you pull aggro, like "-850", or "PULL" once you have. A "!" means stepping from range into melee would pull it, since aggro moves at 130% of the tank's threat at range but 110% in melee
  - Colour and size follow how close the next pull is: green from 4,000 threat, yellow under 4,000, orange under 1,000, red once it happens, growing larger as it gets closer
  - When a group member who isn't a tank has aggro, their class-coloured name is shown beside the number
- The pull point comes from the game's own scaled threat percentage, so melee and range are allowed for exactly. On The Burning Crusade Anniversary, threat is converted to 1 per point of damage, as on WoW Forever
- Nothing is drawn while more than 40 nameplates are showing, to keep AoE farming smooth. WoW Forever hides threat numbers from addons for some mobs; those nameplates show nothing. Turn it off with "Threat differential on nameplates" in Options
- Thanks to Zyin for the WeakAura this is based on, and to ThreatClassic2 (MIT License) for its thresholds and number format

## v1.0.61
- **Downrank macros now set themselves up.** On login and `/reload`, Priests, Druids, Paladins, Mages and Shamans get mouseover macros named "PKM ..." and the plain spells they need in empty hidden action slots (24 and down, on action bar page 2). Slots that already hold something are never replaced. Turn this off with `/pkm downrank auto`; drag the macros you want from `/macro`
- The macros let the game pick a rank a lower-level player can take, instead of failing with "Target is too low level". They cover buffs, shields and heals over time that have several ranks:
  - Priest: Renew, Power Word: Shield, Power Word: Fortitude, Divine Spirit, Shadow Protection, Prayer of Fortitude
  - Druid: Mark of the Wild, Thorns, Rejuvenation, Regrowth, Gift of the Wild
  - Paladin: Blessings of Might, Wisdom, Protection and Sacrifice, Greater Blessings of Might and Wisdom (plus Sanctuary and Light where they exist)
  - Mage: Arcane Intellect, Dampen Magic, Amplify Magic
  - Shaman: Riptide (plus Earth Shield where it exists)
- Regrowth picks its exact rank from the target's level when you press it, out of combat only
- Hidden slots update on the next login or `/reload` after you train a higher rank, and spell names follow the game's language
- **Experimental:** tested in-game on WoW Forever with Renew, Power Word: Shield, Power Word: Fortitude, Divine Spirit and Shadow Protection. Prayer of Fortitude, the other classes and The Burning Crusade Anniversary are not tested yet. The macros are designed to work in combat, but that isn't confirmed; the v1.0.60 notes said it was
- Game rules the macros can't change: Power Word: Shield only works on your party or raid, and a spell fails when even Rank 1 is too high for the target (Divine Spirit and Shadow Protection need about level 20)

## v1.0.60
- Added experimental downrank macros for Priests on WoW Forever. A `/cast` macro always sends the top rank and fails with "Target is too low level" on low-level players; `/pkm downrank` instead creates **PKM Renew**, **PKM PW Shield** and **PKM PW Fort** mouseover macros that cast from hidden action slots (24, 23, 22), where the game picks a rank the target can take. Works in combat. `/pkm downrank debug` prints which rank was cast; `/pkm downrank slot <n>` moves the hidden slots

## v1.0.59
- Added friends and guild on the world map, adapted from OpenMap. Online friends, Battle.net friends playing WoW on your faction, and guild members show on Blizzard's world map: a badge on the zone they're in, with who's there in its tooltip, or a class-coloured dot where they stand if they share their location. Both can be turned off in Options
- Your location is shared by default with your guild and with friends who use Prokin Minimap or OpenMap, so you show on their world map. Untick "Share my location with friends and guild" in Options to stop; Prokin says so in chat the first time it shares. It uses OpenMap's message format, so Prokin Minimap and OpenMap users see each other. Your location is never sent inside dungeons, raids or battlegrounds, or while Battle.net shows you as offline. With OpenMap installed, its own sharing setting is used instead

## v1.0.58
- Added an Options switch to show or hide Friends and Guild roster output in the Prokin icon tooltip
- Added a matching green and gold Guild button badge based on the supplied Friends artwork
- Fixed Revelation proc detection to react immediately to aura applications and refreshes, including localized aura names and combat log events where available
- GPH now uses realized session money changes; item estimates remain in session totals but no longer count as gold earned before sale
- TSM item pricing now safely falls back to vendor value when a market value is unavailable; without TSM, vendor values are used

## v1.0.57
- Removed the experimental WoW Forever layer detector and minimap display, plus the AutoLayer requests and Hopper integration
- Removed layer history, group-zone notices, and the language-based layer tools, including `/pkm layer`, `/pkm hop`, and `/pkm language`
- Removed the layer option and added cleanup for legacy layer data on load

## v1.0.56
- The options window now sizes itself to fit everything in it, so the help text at the bottom is no longer cut off at the window's edge, whatever your UI scale. It also starts 40 px taller

## v1.0.55
- The Revelation proc alert is now a pulsing banner in the middle of the screen with the Revelation icon, "REVELATION!" and "Next spell guaranteed crit". It stays up to 6 seconds, or until the buff fades, and still plays a sound
- Added a "Show Revelation proc alert" option to turn the alert off
- Revelation detection also watches spell ID 1248806, from an earlier build
- The Mark Pack key setting in Options now has Apply and Reset buttons, shows the default (5), and explains key names in its tooltip. Leaving the box empty turns the key off

## v1.0.54
- Fixed the options window layout: the Zone Text Size and Addon Icon Spacing sliders no longer overlap each other or the buff icon buttons, and the help text at the bottom now wraps inside the window instead of running off the right edge

## v1.0.53
- Added separate Options checkboxes to show or hide the Friends and Guild buttons; both remain visible by default
- Tightened the Options layout so the new controls fit in the window

## v1.0.52
- Fixed Revelation fallback detection to read the aura spell ID from the correct `UnitBuff` return value
- Added Wowhead Looter’s standalone minimap button to the left-side icon alignment
- Moved the Friends and Guild hover buttons to the right of player coordinates
- Widened the Options window text area and removed the extra border line beneath the Minimap Size slider

## v1.0.51
- Revelation notifications now detect repeated aura applications and refreshes even while an earlier Revelation buff is still active

## v1.0.50
- Added class colors to character names in the Friends and Guild hover rosters, using class-file tokens and localized class-name fallbacks

## v1.0.49
- Added dedicated Friends and Guild minimap hover buttons with individual online rosters and member locations; positioned the buttons below the minimap to the left of the player coordinates, with clearer spacing between section headers and roster rows
- Aligned GearQuest Forever's standalone minimap button with the left-side icon column

## v1.0.48
- Added separate Friends and Guild minimap hover buttons with individual online rosters and member locations
- Aligned GearQuest Forever's standalone minimap button with the left-side icon column

## v1.0.47
- Added Friends and Guild online rosters to the Prokin minimap button tooltip, including member locations, levels, classes, and status where the client provides them

## v1.0.46
- Mark Pack's prepared secure macro now remains available after combat starts, so the nearby pack can still be marked during combat. Mark Mob continues to mark a hovered NPC at any time.
- Added a Mark Pack key field to Prokin Minimap Options; press Enter to save. `/pkm mark key <key|none|default>` remains available.
- Added a visual notification and sound when Revelation activates. Detection uses WoW Forever's class-specific Revelation spell IDs.

## v1.0.45
- Smart marking and Mark Pack now follow the full standard target marker convention, using the crowd control of the classes in your party or raid:
  - Skull: first kill target. Cross: second kill target
  - Moon: Mage, Polymorph
  - Square: Hunter, Freezing Trap
  - Star: Rogue, Sap; without a rogue, the third kill target
  - Diamond: Warlock, Banish, then Seduce, then Fear
  - Triangle: Druid, Hibernate, then Entangling Roots; without a druid, an elite for the off-tank
  - Circle: Priest, Shackle Undead, then Mind Control; without a priest, Circle goes on your tank (the player with the Tank role, or a raid's main tank) as the stack/tank marker
- Crowd control that only holds certain creature types is placed first, so Freezing Trap no longer takes a demon a warlock could banish. In combat, the third kill target moves up to Cross when Skull dies

## v1.0.44
- Mark Pack now works outside dungeon groups: on your own anywhere, as a party leader, and in raids as the raid leader or an assistant (the only raid members the game lets mark). Raid crowd control counts every class in the raid
- The Mark Pack key (5) no longer takes over its action button. Near unmarked mobs, one press marks the pack; with nothing to mark, and all through combat, the key uses its usual action button. A key bound to something other than an action button is only taken inside instances
- On The Burning Crusade Anniversary, Mark Pack is also available where automatic marking is off, such as raids and solo play

## v1.0.43
- Fixed an `[ADDON_ACTION_FORBIDDEN]` error on WoW Forever at login: smart marking no longer registers the combat log, which Forever does not allow addons to use. Deaths are now seen on the mobs themselves
- Fixed a "junk after document element" warning from `Bindings.xml`

## v1.0.42
- Added smart dungeon marking, on by default when you lead a 5-player dungeon group. Each pack gets a kill order: Skull, then Cross, going to bosses, elites, healers and casters first. Crowd-control icons follow your group: Moon for Polymorph, Square for Freezing Trap, Circle for Shackle Undead, Diamond for Banish, Triangle for Hibernate and Star for Sap, each only on mobs it can hold. In combat, Cross moves to Skull when Skull dies and the next mob gets Cross. Icons other players placed are left alone
- On The Burning Crusade Anniversary, packs are marked automatically as you approach them. WoW Forever only lets the game place icons from a key press, so bind Mark Mob (Key Bindings > AddOns > Prokin Minimap) and press it while hovering a mob. A Clear All Marks binding is included
- On WoW Forever, the Mark Pack key marks a whole pack with one press: walk up to a pack and press **5**. Prokin holds 5 only while you lead a dungeon group, without changing your saved key bindings, so action button 5 works as normal everywhere else. Change it with `/pkm mark key <key>` (or `none`), or bind Mark Pack in Key Bindings. An account-wide "Prokin Mark Pack" macro is also created once, for putting it on an action bar on any character. Mark Pack works before the pull; in combat, use Mark Mob
- `/pkm mark` shows the marking state and your group's crowd control. `/pkm mark on|off`, `/pkm mark leader|anyone`, `/pkm mark priority` and `/pkm mark ignore` (for your target's NPC), and `/pkm mark clear`. Marking pauses while AutoMarkAssist is loaded
- Smart marking knows every 5-player dungeon boss in Classic, TBC and WoW Forever's new dungeons, so bosses get Skull and are never given a crowd-control icon, even though most show an ordinary level. It also knows over 100 dangerous trash mobs (healers, summoners, fears and hard-hitting casters, with TBC heroic versions), which are killed first, such as Scarlet Abbots, Coilfang Oracles and Cabal Acolytes. Boss names for Classic and Forever dungeons come from AKForeverTargeter by Purrdee (MIT License)

## v1.0.41
- Added an experimental Auction House upgrade scan for WoW Forever. A Prokin tab on the Auction House scans armor and weapons and lists the biggest upgrade and best value for every equipment slot (or that there is none). Items are scored with Pawn scales or RestedXP Guides stat weights (requires Pawn or RestedXP Guides). Options picks the weights, class, specialization (every spec of all 9 classes) and required level range, and can add stat filters so only items with the stats you want (any or all, with optional minimums) are listed. Options are saved per character. Show opens the listing in the Buy view, where you confirm the purchase, and Shift+Right-click on a result links the item in chat
- Added an experimental WoW Forever language test. `/pkm language` shows your preferred language, datacenter, guild language and change cooldown. Confirmed layers are logged with those settings (`/pkm language log`) to test reports that language affects layer placement. `/pkm language set <language> confirm` changes the account language, which the game then locks for its cooldown
- The layer log also records what players report can move you to another layer: joining or leaving a group (with the leader's zone), joining or leaving a guild, crossing into another zone, loading screens and world-refresh notices. A changed layer in the same zone is announced in chat and marked in the log. `/pkm language note <text>` adds your own note

## v1.0.40
- On WoW Forever, Prokin now warns in chat when your group leader is in a different zone, because that invite cannot change your layer. When the leader is in your zone, it reminds you to click the blue world-refresh notice and press Refresh Now

## v1.0.39
- Added an experimental layer display for WoW Forever in the bottom-right corner of the minimap, read from NPC data after two NPCs agree. It also shares the layer with AutoLayer, and can be turned off in options. `/pkm layer` shows details
- Fills AutoLayer's Hopper layer list without Nova World Buffs, using the highest copy seen in each zone over the last 12 hours
- Added an any-layer AutoLayer request, even when the current layer is known: left-click the layer display or type `/pkm hop`. Right-click the layer display opens the AutoLayer Hopper

## v1.0.38
- Fixed addon icons breaking out of the left-border column on minimaps smaller than 400. Icons now tighten to fit, and any that still don't fit start a new column outside the map
- Fixed invisible addon buttons leaving gaps in the left-border column. Show-on-hover buttons now go after the always-visible icons

## v1.0.37
- Added movable Blizzard buff icons: unlock them from the options window or `/pkm buffs`, then drag the blue box. Debuffs stay anchored under the buffs

## v1.0.36
- Added World of Warcraft: Forever support (TOC `16001`) alongside The Burning Crusade Anniversary
- Updated the Anniversary TOC to `20506` for patch 2.5.6
- Removed the clock below the minimap; the zone label still shows the time
- Pinned Blizzard's player coordinates directly under the minimap and centered them
- With icon alignment off, Forever's day/night icon can be left-dragged anywhere on the map; `/pkm resetmoon` restores it to the top-right corner
- Addon minimap buttons now share one size and line up along the left border, with an option to turn this off
- Added an Addon Icon Spacing slider to the options window to move those icons closer together or further apart
- The Blizzard tracking button and Forever's day/night icon now match the addon icon size, and join the left-border column and its spacing slider
- Added a zone text size setting in the options window and `/pkm zonetext <number|reset>`
- Updated tracking, item info, and addon-loading calls to the namespaced APIs Forever requires
- Fixed a Lua error on new mail, an invisible mail icon, and the round mask returning when map rotation changes on Forever
- Moved the Forever zoom buttons and addon compartment onto the square minimap
- Forever uses its native queue eye, which appears only while queued, instead of the LFG proxy button
- Handled secret values in the role tooltip, character ledger, and loot message parsing
- Fixed a Lua error when a loot message mentioned disenchanting
- Stopped replacing the global `GetRepairAllCost`, which could taint the merchant repair UI

## v1.0.34
- Tooltip and gold tracking now display negative values for net loss (e.g., after repairs or expenses)

## v1.0.33
- Added comprehensive expense tracking system with multi-category support (repairs, postage, crafting, disenchanting)
- Implemented per-character ledgers with timestamped expense history and category breakdowns
- Added inventory worth calculation using TSM pricing or vendor fallback
- Simplified tooltip to show only GPH, Session net, and Daily net income
- Added new slash commands: `/pkm ledger`, `/pkm expenses`, `/pkm allcharacters`
- Automatic repair cost detection via `GetRepairAllCost()`
- Automatic postage detection via `GetSendMailPrice()`
- Crafting material cost tracking through inventory snapshots
- Disenchanting transaction detection via chat message parsing
- Maintained backward compatibility with existing tracking features

## v1.0.32
- Changed the persistent Daily Total so each character tracks its own total separately
- Kept the midnight server-time reset behavior for each character's daily total

## v1.0.31
- Added TSM-independent item pricing fallback so gold tracking still works without TradeSkillMaster installed
- Added visible TradeSkillMaster author credit in the options help text and documentation

## v1.0.30
- Fixed the mail visibility watchdog so it no longer recurses when the mail frame is hidden
- Kept the periodic mail visibility check and alpha restore without the direct hide hook loop

## v1.0.29
- Added a periodic mail visibility watchdog that re-shows the mail icon, restores alpha, and keeps checking after reload if another addon hides it

## v1.0.28
- Hardened the Blizzard mail icon so it re-evaluates on inbox updates and re-shows itself if another addon hides it while unread mail exists
- Added one-time mail visibility hooks so the mail frame keeps correcting itself without accumulating duplicate hooks

## v1.0.27
- Added a digital-clock safeguard that suppresses the circular minimap sundial icon (`GameTimeFrame`) whenever it appears
- Forces Prokin Minimap to use the Blizzard digital minimap clock path so the clock consistently stays in the desired style

## v1.0.26
- Added a Prokin minimap button with left-click role checks, right-click options access, tooltip role display, and saved edge positioning
- Added an in-game options window for minimap size, addon button visibility, server-time display, minimap border visibility, and load-announcement toggles
- Restyled and resized the options UI, slider, and Prokin minimap button to better match the surrounding addon buttons and keep all option text within the window border
- Changed raid role display from per-player lines to summarized Tank, Healers, and DPS counts in the tooltip and raid role-check output

## v1.0.25
- Replaced the battleground proxy click path with Blizzard's native battlefield button so protected queue actions and the battleground confirmation dialog keep working
- Stopped hiding the Blizzard battlefield button so its dismiss and queue controls stay visible when the battleground countdown prompt appears

## v1.0.24
- Fixed the battleground or PvP proxy button so queue actions like `Leave Queue` stay on Blizzard's secure battlefield button path
- Reanchored the hidden Blizzard battlefield button to the saved proxy position so its native queue menu opens from the same place without tainting `AcceptBattlefieldPort()`

## v1.0.23
- Fixed the battleground or PvP proxy button so both left-click and right-click open Blizzard's queue menu while queued or ready to enter
- Preserved the active battleground button behavior so left-click still opens the scoreframe and right-click still opens the leave menu

## v1.0.22
- Deferred minimap refresh work that resizes the minimap while combat lockdown is active
- Reapplies the pending square minimap layout automatically after combat ends to avoid `ADDON_ACTION_BLOCKED`

## v1.0.21
- Lowered the Blizzard minimap clock by 5 pixels on the bottom edge so the square border no longer cuts through it
- Added a delayed, colorized load announcement that stays visible after `/reload`
- Fixed the load announcement to read the addon version correctly from the Anniversary metadata API and updated the message text formatting

## v1.0.20
- Fixed the Tracking proxy on TBC Anniversary's modern Blizzard minimap by opening the generated tracking menu directly on the proxy owner region
- Preserved Tracking drag behavior while moving menu activation onto Blizzard's required mouse-down flow and handling the menu system's global mouse event correctly
- Added an opt-in `/pkm trackingdebug` diagnostic toggle and changed tracking debug logging to default off for public builds

## v1.0.19
- Fixed the tracking proxy to open Blizzard's TBC tracking dropdown through `MiniMapTrackingDropDown` and reanchor it after the menu appears
- Matched the tracking proxy art to Blizzard's native TBC dimensions and tightened the widget overlap again to remove the last visible border gap

## v1.0.18
- Increased the Blizzard widget border overlap so the minimap icons sit closer to the square border art
- Switched the tracking proxy to Blizzard's exact TBC `MiniMapTracking` dropdown call for more reliable tracking-menu opening

## v1.0.17
- Switched the Blizzard proxy buttons to mouse-up activation so the tracking proxy follows the TBC control flow more closely
- Added explicit widget border overlap to eliminate the remaining visible gap between the square minimap border and Blizzard widgets

## v1.0.16
- Removed the visible pixel gap so the Blizzard minimap widgets sit flush against the square minimap border
- Improved tracking button detection so the proxy targets the first Blizzard tracking control that actually exposes a menu handler on TBC Anniversary
- Split the zone-header spacing from widget edge spacing so the zone name and server time label keep their 4 pixel top offset independently

## v1.0.15
- Fixed the draggable widget wrapper so it only hooks scripts a Blizzard frame actually supports on TBC Anniversary
- Resolved the `GameTimeFrame:GetScript()` and `MiniMapMailFrame:GetScript()` Lua errors caused by drag suppression logic probing missing `OnClick` handlers

## v1.0.14
- Fixed the tracking proxy button so clicking it opens Blizzard's tracking menu correctly
- Added saved left-drag positioning for the visible Blizzard minimap widgets around the outside edge of the square minimap border
- Preserves widget reordering across reloads and keeps the dragged widgets clamped to the square border

## v1.0.13
- Moved the tracking and LFG proxy buttons off the minimap itself so MinimapButtonButton no longer collects them into its tray
- Added a conditional PvP or battleground proxy button that only shows while Blizzard battlefield state is active
- Tightened the mail icon handling so it only shows when `HasNewMail()` reports unread mail

## v1.0.12
- Added always-visible Blizzard-style tracking and LFG proxy buttons outside the square minimap border
- Wired the tracking proxy to Blizzard's native tracking dropdown behavior and forwarded the LFG proxy to Blizzard queue handlers when available
- Stopped force-showing the PvP or battleground indicator so it only appears when Blizzard would normally display it

## v1.0.11
- Added MinimapButtonButton compatibility for the Blizzard tracking, LFG/queue, clock, mail, and PvP/battleground widgets
- Preserves the original widget methods so Prokin-Minimap can still reparent and anchor those frames even after MinimapButtonButton overrides them
- Writes those Blizzard widgets into the MinimapButtonButton blacklist so they stay out of its collected button tray on future loads

## v1.0.10
- Restored the Blizzard tracking, LFG/queue, clock, mail, and PvP/battleground minimap widgets
- Anchored those Blizzard widgets just outside the square minimap border
- Added re-anchoring hooks so Blizzard repositioning is corrected automatically
- Added `Blizzard_TimeManager` handling so the clock is re-anchored when it loads

## v1.0.9
- Added a Prokin-Minimap compatibility hook for AutoMarkAssist
- Repositions the `AMA_MinimapButton` to the square minimap edge without modifying AutoMarkAssist
- Updated README and release metadata for the new compatibility behavior

## v1.0.8
- Fixed the TBC Anniversary Lua error caused by calling Blizzard minimap button texture setters with `nil`
- Changed header suppression to clear and hide existing texture objects directly instead of using `Set*Texture(nil)`
- Updated release metadata for the compatibility fix

## v1.0.7
- Added a server-time suffix to the custom zone label
- Time displays in 12-hour format as `[HH:MM AM/PM]`
- Updated README and release metadata to document the new label format

## v1.0.6
- Fixed the minimap header suppression helper to handle Blizzard objects more safely at runtime
- Improved reliability of hiding the floating header chrome, red X, and duplicate zone text
- Updated README to reflect the pfUI-style custom zone label approach

## v1.0.5
- Expanded suppression of Blizzard minimap header elements
- Added broader handling for legacy and cluster-owned header widgets
- Improved attempts to stop the default zone header from reappearing

## v1.0.4
- Hardened the custom zone label replacement
- Improved Blizzard header suppression behavior
- Updated documentation for the custom zone label behavior

## v1.0.3
- Switched toward a custom minimap zone label approach
- Reduced reliance on Blizzard's default zone header
- Continued work on removing duplicate zone text and header chrome

## v1.0.2
- Added the first pass of minimap zone-header chrome cleanup
- Began removing the floating frame and close button around the zone name

## v1.0.1
- Added mousewheel zoom support for the minimap
- Matched the ElvUI-style zoom behavior for wheel up/down
- Applied zoom handling to both the normal minimap and hybrid minimap

## v1.0.0
- Initial public release
- Added ElvUI-style square minimap masking for TBC Anniversary
- Added persistent minimap resizing with a default size of `400x400`
- Added refresh hooks so the square minimap reapplies correctly
- Added hybrid minimap compatibility
- Added zone header spacing improvements
- Added a custom 1px black minimap border
- Added addon icon support and release packaging for GitHub/CurseForge
