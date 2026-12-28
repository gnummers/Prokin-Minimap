# Prokin-Minimap

Prokin-Minimap is a World of Warcraft addon for **The Burning Crusade Anniversary** and **World of Warcraft: Forever** that turns the minimap into a square using the same mask approach ElvUI uses for TBC.

## Features

- Square minimap mask using `Interface\ChatFrame\ChatFrameBackground`
- Reports `GetMinimapShape()` as `SQUARE` for addon compatibility
- Reapplies the square mask on world entry, minimap show, and Blizzard hybrid minimap load
- Minimap zoom in and out with the mouse wheel
- Uses a pfUI-style custom zone label with a server-time suffix in `[HH:MM AM/PM]` format, plus runtime-safe suppression of Blizzard minimap header widgets so the floating bar, red X, and duplicate zone text do not appear
- Adds a draggable Prokin minimap button bordering the minimap with left-click role check, right-click options, and a hover tooltip that lists the current party or raid roles
- Adds online Friends and Guild roster counts and member locations to the minimap button tooltip, following ElvUI's hover roster behavior
- Adds dedicated Friends and Guild hover buttons below the minimap, to the right of the player coordinates, with class-colored online rosters and member locations
- Shows online friends, Battle.net friends and guild members on the world map: a badge on the zone they're in, or a class-coloured dot where they stand if they share their location (works with OpenMap users). Your own location is shared with your guild and with friends who use Prokin Minimap or OpenMap by default, never inside instances or while you appear offline; untick "Share my location with friends and guild" in Options to stop
- Shows a threat value beside each enemy nameplate in combat, on Plater or Blizzard nameplates. It displays the positive whole-number threat difference between you and the highest-threat other unit on that mob (zero if no other unit has threat). Red means you have aggro; green through yellow/orange shows how close you are to pulling. If the game blocks exact subtraction, it displays Blizzard's relative-threat percentage as a fallback. Use `/pkm threat` to see the target's calculation and `/pkm threat debug on|off|status|log|clear` to record plate display reasons. Turn it off with "Threat differential on nameplates" in Options
- Experimental WoW Forever Extended Target window: shows each visible nameplate, with health, cast name and an explicit `AGGRO`, `OTHER`, `FRIEND`, `DEAD` or `UNKNOWN` state. `AGGRO` means its current target matches you or a visible group/raid member; restricted data is labeled `UNKNOWN`. The layout is movable, resizable, scalable (`/pkm xtarget scale 0.75-1.50`), and vertical or horizontal. Fixed secure buttons are bound to `nameplate1` through `nameplate40` so rows can target by hardware click during combat. To preserve that mapping, row order is updated outside combat and stays fixed during combat. Known casters/ranged roles sort ahead of other mobs; observed casters stay classified for the nameplate's lifetime. Caster mobs not yet observed casting and ranged mobs without role data remain unclassified; other mobs are sorted by known distance when available. Enemy nameplates must be enabled. Forever can restrict combat identity, health, cast and threat data, so aggro detection and cast/health display may be incomplete in combat or instances. Combat targeting remains unverified until Moose tests in-game. The bounded diagnostic text log is off by default; when turned on with `/pkm xtarget debug on`, it records API states and row order plus setup and click results under synthetic nameplate tokens, including whether a clicked unit became the target. It stores no character or NPC names, GUIDs, health values, spell names or victim identities. Turn it off again with `/pkm xtarget debug off`. After `/reload` or logout, the local text SavedVariables file at `WTF/Account/<account>/SavedVariables/Prokin-Minimap.lua` contains the scan log as `ProkinMinimapExtendedTargetDebug.samples` and click/setup lines as `ProkinMinimapExtendedTargetDebug.clickLog`; `/pkm xtarget debug status` reports total lines
- Shows the current session Gold Per Hour (GPH) in the Prokin minimap button tooltip
- Uses TradeSkillMaster-style item pricing when available, with vendor fallback if TradeSkillMaster is not installed
- Tracks gold income and expenses including repairs, postage, crafting material costs, and trade window gold and items (both received and given)
- Calculates inventory worth and maintains per-character ledgers
- Automatically tracks disenchanting transactions (item loss vs. dust/shard gain)
- Thanks to the TradeSkillMaster authors for the pricing model inspiration
- Adds always-visible Blizzard-style tracking and LFG proxy buttons just outside the square minimap border without letting MinimapButtonButton collect them into its tray
- Keeps the Blizzard mail icon visible only while unread mail is waiting
- Keeps the Blizzard PvP or battleground button outside the square minimap border only when battlefield state is active, while preserving Blizzard's native secure queue interactions
- Lets you left-drag the visible Blizzard minimap widgets around the outside edge of the square minimap border
- Includes MinimapButtonButton compatibility so those Blizzard widgets are not pulled into its collected button tray
- Repositions the AutoMarkAssist minimap button to the square minimap edge without modifying AutoMarkAssist
- Gives the Prokin button, LibDBIcon addon buttons, Blizzard tracking button, and Forever day/night icon one size and lines them up along the left border, with an option to turn this off and a slider for the spacing between them
- Aligns GearQuest Forever's and Wowhead Looter's standalone minimap buttons with the rest of the addon icons along the left border
- Resizable zone text, from the options window or `/pkm zonetext`
- With icon alignment off, lets you left-drag the Forever day/night icon anywhere on the minimap
- Lets you move Blizzard's buff icons, with debuffs following underneath, from the options window or `/pkm buffs`
- Experimental WoW Forever Auction House upgrade scan: a **Prokin** tab on the Auction House lists the biggest upgrade and best value for every equipment slot, scored with Pawn scales or RestedXP Guides stat weights (one of them must be installed). Options picks the weights, class, specialization, required level range and stat filters. **Show** opens the listing in Blizzard's Buy view, where you confirm the purchase, and Shift+Right-click links the item in chat. Random-stat items ("of the Bear") are listed and scored per suffix
- Smart dungeon marking when you lead a 5-player dungeon group: Skull and Cross for the kill order, and crowd-control icons that match your group's Polymorph, Freezing Trap, Shackle Undead, Banish, Hibernate and Sap. It knows every 5-player dungeon boss and over 100 dangerous trash mobs (healers, summoners, fears and hard-hitting casters) to kill first. Automatic on The Burning Crusade Anniversary; on WoW Forever, Mark Pack marks a prepared pack and remains usable through combat, while Mark Mob marks a hovered NPC
- Saved minimap size with a default of **400x400**

## Compatibility

- **Game versions:** The Burning Crusade Anniversary, World of Warcraft: Forever
- **Interface:** `20506`, `16001`

On Forever, Blizzard's native queue eye replaces the LFG proxy button, so it appears only while queued and cannot be dragged. Blizzard's calendar button stays hidden, as it does on Anniversary.

## Installation

1. Download or clone this repository.
2. Copy the `Prokin-Minimap` folder into:
   `C:\World of Warcraft\_anniversary_\Interface\AddOns\` or `C:\World of Warcraft\_forever_\Interface\AddOns\`
3. Start the game and enable **Prokin-Minimap** in the addon list.

## Usage

- `/pkm` - show the current size and command help
- `/pkm size 400` - set the minimap to an exact square size
- `/pkm larger` - increase size by 25
- `/pkm larger 50` - increase size by a custom step
- `/pkm smaller` - decrease size by 25
- `/pkm smaller 50` - decrease size by a custom step
- `/pkm reset` - restore the default `400x400` size
- `/pkm zonetext 14` - set the zone text size, from 8 to 32
- `/pkm zonetext reset` - restore the default zone text size
- `/pkm buffs` - unlock or lock the buff icons, then drag the blue box to move them
- `/pkm buffs reset` - clear the saved buff position, then `/reload` to restore Blizzard's position
- `/pkm mark` - show smart marking status and your group's crowd control. Icons follow the standard convention: Skull and Cross kill first; Moon is Polymorph (Mage); Square is Freezing Trap (Hunter); Star is Sap (Rogue) or the third kill target; Diamond is Banish, Seduce or Fear (Warlock); Triangle is Hibernate or Entangling Roots (Druid) or the off-tank's elite; Circle is Shackle Undead or Mind Control (Priest), or the stack marker on your tank
- `/pkm mark key <key>` - change the Mark Pack key (default **5**). You can also set it in Prokin Minimap Options. It marks the pack in front of you on your own, as a party leader, or as a raid leader or assistant; `/pkm mark key none` turns it off, `/pkm mark key default` restores 5. The account-wide "Prokin Mark Pack" macro does the same from an action bar
- Revelation weapon enchant procs play the raid-warning sound the moment the buff lands, in or out of combat. Turn it off with "Revelation proc sound" in Options. `/pkm rev` shows Revelation diagnostics.
- Hides the warlock Imp's grumbling ("This better be the last one!" and the like) from chat, along with its speech bubbles, for every player's Imp. Turn it off with "Hide Imp speech" in Options or `/pkm imp off`. WoW does not let addons touch speech bubbles inside dungeons and raids, so there an Imp line turns off WoW's say and NPC speech bubbles for 7 seconds and then turns them back on (party and raid bubbles are not affected). Lines spoken during WoW Forever's chat lockdown can't be filtered. `/pkm imp` shows how many Imp lines were seen and hidden this session; `/pkm imp debug` prints what the game sent for each NPC or pet line, and logs speech bubbles to SavedVariables, to trace one that still shows; `/pkm imp test` treats your next /say as an Imp line to check bubble hiding
- `/pkm mark on` / `/pkm mark off` - turn smart marking on or off; `/pkm mark anyone` also marks when you are not the leader, `/pkm mark leader` restores the default
- `/pkm mark priority` / `/pkm mark ignore` - always kill your target's NPC first, or never mark it; repeat to undo
- `/pkm mark clear` - remove raid icons (on Forever, use the Clear All Marks key binding)
- `/pkm resetmoon` - restore the default position of the Forever day/night icon when icon alignment is off
- `/pkm options` - open the Prokin Minimap options window
- `/pkm xtarget [toggle|vertical|horizontal|scale <0.75-1.50>|lock|unlock|reset]` - configure the experimental WoW Forever Extended Target window (layout changes are out of combat)
- `/pkm xtarget debug [on|off|status|clear]` - manage its local diagnostic log (off by default); when on, after `/reload` or logout, it is in the addon's SavedVariables text file

### Downrank Macros (experimental)

On WoW Forever, a `/cast` macro always sends a spell's top rank, so it fails with "Target is too low level" on low-level players. Only a spell cast from an action-bar slot drops to a rank the target can take. These macros keep the plain spell in a hidden action slot and cast it from there on your mouseover, then your target, then yourself, so one mouseover macro gets the right rank.

| Class | Spells |
|---|---|
| Priest | Renew, Power Word: Shield, Power Word: Fortitude, Divine Spirit, Shadow Protection, Prayer of Fortitude |
| Druid | Mark of the Wild, Thorns, Rejuvenation, Regrowth, Gift of the Wild |
| Paladin | Blessings of Might, Wisdom, Protection and Sacrifice, Greater Blessings of Might and Wisdom (plus Sanctuary and Light where they exist) |
| Mage | Arcane Intellect, Dampen Magic, Amplify Magic |
| Shaman | Riptide (plus Earth Shield where it exists) |

Setup runs on login and `/reload`: it puts the spells you know in empty slots 24 and down (action bar page 2) and creates macros named "PKM ...". Drag the ones you want from `/macro` to your bars. It never replaces anything else in those slots.

- `/pkm downrank auto` - turn the automatic setup on or off
- `/pkm downrank` - run the setup now
- `/pkm downrank slot <n>` - use slot n and the ones below it instead
- `/pkm downrank force` - replace whatever is in the hidden slots
- `/pkm downrank debug` - print which rank was cast on whom, and any "too low level" errors
- `/pkm downrank status` - show the hidden slots and your mouseover and target levels

Good to know:

- Tested in-game on WoW Forever with Renew, Power Word: Shield, Power Word: Fortitude, Divine Spirit and Shadow Protection. Prayer of Fortitude, the other classes and The Burning Crusade Anniversary are not tested yet, and use in combat is not confirmed
- Power Word: Shield only works on your party or raid (a game rule)
- A spell still fails when even Rank 1 is too high for the target: Divine Spirit and Shadow Protection need a target of about level 20
- Regrowth picks its exact rank from the target's level when you press it, out of combat only

### Gold Tracking Commands

The Gold Tracker provides detailed income and expense tracking:

- `/pkm ledger` - display your current character's ledger (income, expenses, breakdown)
- `/pkm ledger <character-name>` - display a specific character's ledger
- `/pkm expenses [limit]` - show recent expense history (default 10 entries)
- `/pkm allcharacters` - display ledger summary for all characters on your account

The tooltip on the Prokin minimap button displays:
- **GPH**: Gold Per Hour from realized session money changes, after tracked cash expenses
- **Session Income**: Total gold earned
- **Session Expense**: Total gold spent (repairs, postage, materials)
- **Session Net**: Net income after expenses
- **Daily Total**: Daily income
- **Daily Expense**: Daily expenses
- **Daily Net**: Daily net income
- **Inventory Worth**: Total value of items in your bags

The custom zone label uses the server clock and appends the current time in the format `[HH:MM AM/PM]`.

Left-drag the visible Blizzard minimap widgets to reorganize them around the square border. Their positions are saved in `ProkinMinimapDB`, the tracking proxy still opens Blizzard's tracking menu when clicked, and the battleground queue button now uses Blizzard's native button directly so queue actions stay protected.

The Prokin minimap button starts a role check on left-click, opens the options window on right-click, and can be repositioned with Alt + Left Drag. Its tooltip shows each party or raid member's assigned role.

## Gold Tracking System

The Gold Tracker provides comprehensive expense tracking alongside income tracking:

### Tracked Expense Categories

1. **Repairs** - Costs from repairing armor and weapons
2. **Postage** - Mail postage fees
3. **Crafting Materials** - Value of items consumed when crafting
4. **Disenchanting** - Loss from disenchanting items (gain from dust/shards is tracked as income)
5. **Item Loss** - Other item losses not categorized
6. **Other Expenses** - Miscellaneous gold spending
7. **Trades** - Gold and items you give away in a trade window

Gold and items you receive in a trade window are counted as **Trade** income. The minimap tooltip shows a `Trades: +received / -given` line once you've traded that day, and `/pkm ledger` lists it under the income and expense breakdowns.

### How Tracking Works

- **Session and daily totals** include:
  - Looting gold and items
  - Quest rewards
  - Vendor sales
  - Mail items and gold
  - Disenchant dust/shards

- **GPH** is calculated from actual changes to the character's money balance. Estimated bag-item values are excluded until they become cash, preventing unsold loot from inflating gold per hour.
- **Item values** use TSM's `dbmarket` price when available. If TSM is absent or has no usable price, the game vendor sell price is used; items without a known sell price are omitted from estimates.

- **Expenses** are tracked from:
  - NPC repairs automatically detected via `GetRepairAllCost()`
  - Mail postage via `GetSendMailPrice()`
  - Crafting materials based on inventory changes
  - Item transactions automatically tracked through inventory snapshots

- **Inventory Worth** is calculated by:
  - Scanning all bags
  - Using TSM pricing (dbmarket) when available
  - Falling back to vendor prices if TSM is not installed

## Saved Variables

The addon stores its settings in:

- `ProkinMinimapDB`

## Repository

GitHub: <https://github.com/gnummers/Prokin-Minimap>

## Credits

- Smart marking's Classic and WoW Forever dungeon boss names come from [AKForeverTargeter](https://github.com/ajkatz/AKForeverTargeter) by Purrdee, under the MIT License (the notice is in `Prokin-Minimap-MarkerData.lua`). NPC IDs were looked up on Wowhead and cross-checked with the AzerothCore creature database.
- Friends and guild on the world map (`Prokin-Minimap-FriendMap.lua`) is adapted from [OpenMap](https://www.curseforge.com/wow/addons/openmap)'s friends feature and uses its location message format, so the two addons see each other. OpenMap is under the MIT License:

  > Copyright (c) 2026 OpenMap contributors
  >
  > Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
  >
  > The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
  >
  > THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
- The threat differential (`Prokin-Minimap-Threat.lua`) is based on **Zyin**'s [Threat to Aggro on Nameplates](https://wago.io/8UfXpy5hB) WeakAura (v3.0.1): the pull point read from the scaled threat percentage, the tank's lead measured to the next player's pull point, the warning when moving into melee would pull, the colour steps, naming a non-tank with aggro, and the nameplate limit for AoE farming. Thank you, Zyin. Their WeakAura credits ThreatClassic2 for its approach too.
- It also uses [ThreatClassic2](https://github.com/dfherr/ThreatClassic2)'s pull thresholds (110% in melee, 130% at range), range test and number format. ThreatClassic2 is under the MIT License:

  > Copyright (c) 2019 Alexander Burt (Es / EsreverWoW) and ThreatClassic2 contributors
  >
  > Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
  >
  > The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
  >
  > THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
- Thanks to the TradeSkillMaster authors for the pricing model inspiration.

## License

Licensed under the GNU Affero General Public License version 3 (AGPLv3). See [LICENSE](LICENSE).
