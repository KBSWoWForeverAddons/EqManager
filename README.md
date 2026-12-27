# EqManager

EqManager is a robust equipment set management addon for World of Warcraft, designed to handle complex gear swapping needs with ease. It allows users to save, manage, and automatically trigger equipment changes based on a wide variety of in-game events.

EqManager is inspired by the **GearQuipper** addon. While it draws inspiration from GearQuipper's robust equipment management, EqManager is a **complete cleanroom rewrite** designed with a more modular and strictly demarcated architecture. Notably, EqManager **does not include action bar management**, focusing purely on equipment excellence.

## Features

### Set Management
- **Full & Partial Sets**: Save complete equipment sets or subset elements for specific needs.
- **Reconstruction System**: Intelligent tracking of a Base Set and multiple Active Partial Sets, restoring only the gear that still belongs to the partial set being removed. Manual swaps stay equipped so you can save them afterward.
- **Base Set Protection**: Ensures fundamental gear states are maintained by preventing base sets from being unequipped.
- **Base Set Re-equip**: Click the base set label or checkbox to clear all partials and reset to your base gear configuration.
- **Auto-Detect Notifications**: Chat messages alert you when a partial set is detected as equipped or unequipped.
- **Custom Sorting**: Reorder your equipment sets manually using dedicated Up/Down buttons in the main UI.
- **Rename Set**: Select a set and click **Rename set...**. EqManager updates its event bindings, including unequip actions. Set names are case-insensitive and must be unique.
- **Per-Character Settings**: Each character maintains its own independent configuration, including auto-update preferences and UI options.
- **GearQuipper Import**: Seamlessly migrate all your sets, partial slots, and event bindings from GearQuipper with a single click.
- On login, EqManager uses the original GearQuipper bindings, when available, to repair old Leave Zone imports. It keeps entries whose original direction is ambiguous or whose action was edited.


### Equipment Queue & State Machine
- **Safety First**: Queues equipment changes during combat, casting, channeling, or shapeshifting, executing them safely as soon as the lockdown ends.
- **Conflict Resolution**: Handles race conditions by cancelling redundant or conflicting requests in rapid succession.
- **Latency Aware**: Adjustable switch delays to account for home/world latency, preventing server rate-limiting.
- **Delayed Resumption**: Adds a safety buffer after casting or combat ends before resuming swaps, ensuring stability during rapid actions like smelting.
- **Robust Verification**: Automatically verifies equipment states after a swap, with up to 3 automatic retries if items fail to equip/unequip.
- **Resilient Swaps**: Skips missing items with a warning message instead of stopping the swap process, allowing available gear to equip successfully.


### Automated Event Engine
Trigger automatic set swaps based on:
- **Zone Transitions**: **Leave Zone** runs for the previous zone before **Enter Zone** runs for your destination. Login and UI reload only trigger entry. Moving between subzones doesn't retrigger the surrounding zone. Bindings for a specific subzone match its full name. Battlegrounds have separate enter and leave events.
- **Active While**: For a partial set, open **Active While**, enable the rule, and use **Current Zone** to search and select zones. The set equips in any selected zone and unequips after you leave them all. Other conditions on the same rule must also match. An empty selection allows any zone.
- **Biome Transitions (WoW Forever)**: Create an **Enter Biome** event for the gear you want in a biome, and a **Leave Biome** event for the gear you want afterward. Pick a biome and add a set action to each event. Areas can have multiple biomes, and a known subzone can have different biomes from its zone. Enter events also run on login or UI reload for the current biomes.
- **Player States**: Mounting/Dismounting, entering Stealth, or going AFK.
- **Environment States**: Trigger swaps when Submerging or Emerging from water.
- **Group Dynamics**: Automatically switch gear when joining or leaving a Party or Raid.
- **Class Mechanics**: Druid Forms, Paladin Auras, Death Knight Presences, and Warrior Stances.
- **Action-Level Stance Filters**: Specify fine-grained Druid/Warrior/Priest form filters for individual actions on any Shapeshift or Leave Shapeshift trigger.
- **Form-Specific Exit Triggers**: Bind actions to leaving specific shapeshift forms (e.g., Flight Form) using precise form IDs.
- **Talent Specialization**: Automatic swaps when switching dual-specs with human-readable "Primary" and "Secondary" labels.
- **Expanded Zone Support**: Recursive scanning of multiple continents (Azeroth, Outland, Northrend, etc.) for comprehensive zone-based triggers.
- **PVP Status**: Conditional switches based on PVP combat status.
- **Action conditions** let you combine PvP flag, location, mount state, biome (WoW Forever), and form (shapeshift triggers). Click an action to edit it. Every condition must match when the trigger fires. Any checked biome qualifies, and an empty selection allows all biomes. Taxi flights count as unmounted.

For a Desert riding set, create a partial set and add these actions. Mount and Dismount already specify the mount state. Leave Biome checks conditions at your destination.

| Trigger | Condition | Action |
| --- | --- | --- |
| Mount | Desert | Equip riding set |
| Enter Biome → Desert | Mounted | Equip riding set |
| Dismount | Any | Unequip riding set |
| Leave Biome → Desert | Any | Unequip riding set |

### User Interface & Integration
- **Character Frame Integration**: Seamlessly adds a "SETS" button and labels to the standard PaperDollFrame.
- **Quick Slots**: Alt/Shift-click popups on equipment slots for lightning-fast manual swaps.
- **Visual Feedback**: Highlights missing items (red) and equipped items (green) with clear visual cues.
- **Missing Item Tooltips**: Set names turn red if components are missing; rich tooltips show icons and quality colors for missing pieces, with a Shift-Click option to link them to chat.
- **Bag Dimming**: Customizable dimming modes (Disabled, Non-Set Items, or Set Items) to help organize your inventory and identify clutter. (Supports Baganator and AdiBags).
- **Item Set Tooltips**: Displays set membership information directly on item tooltips with support for partial set indicators and membership status.
- **Event Provenance**: Detailed chat logging that identifies the specific event or manual action that triggered an equipment change.
- **Intelligent Selection**: Clicking a set name automatically selects it for editing and ensures it is equipped so you can immediately configure its slots.
- **Detailed Set Feedback**: Chat messages list exactly which items were updated during a manual save or automatic gear update.
- **Searchable Zone Picker**: A dedicated, searchable, and scrollable picker UI for easily finding zones among hundreds of options.
- **Refined Event Configuration**: Set PvP and Location conditions directly when adding or editing actions for an event.
- **Dynamic Stance Dropdowns**: Configure stance filters directly via a dynamic player-spellbook-aware dropdown when editing event actions, with a manual numeric input fallback.
- **Responsive UI**: Automatically detects and repositions its panes if other UI addons (like Extended Character Stats) are present.


### Compatibility
- Specifically tailored and tested for **Burning Crusade (TBC) Classic**.


### Client API compatibility
Item and bag operations use a shared capability layer (`EqManager.API`), preferring
namespaced APIs and falling back to legacy globals. Item tooltips use
`TooltipDataProcessor` when available and legacy scripts otherwise. Removed helm
and cloak visibility functions are skipped; appearance changes on these clients
must be managed through the game's transmog UI. Saved visibility settings remain intact.
Shapeshift menus normalize old and new return formats. Unsupported events are
skipped, and Retail specialization changes are handled alongside Classic talent groups.
The addon already uses `BackdropTemplate`; its existing dropdowns remain in use.

These changes do not certify every client or guarantee future patch compatibility.
The TOC interface versions must match the client being released for. Combat checks
apply to queued and quickslot swaps; server restrictions still apply.

Before releasing on a new client, enable Lua errors and verify login/reload,
full and partial sets, missing items, quickslots, tooltip membership, bag dimming,
form and specialization events, and a queued swap resumed after combat.

## Automated checks

From the repository root, run the suite with Lua 5.1 or newer.

```sh
lua5.1 tests/run.lua
```

Use `lua tests/run.lua` if your interpreter is named `lua`. The runner checks the Lua
files listed in the TOC and runs the tests with mocked WoW APIs. GitHub Actions
runs the same command on pushes to `main` and pull requests.

The suite covers API compatibility, full and partial swaps, queue recovery,
equipment auto-save and detection, character migration, GearQuipper import,
bag inventory and item membership, event bindings, and quickslot behavior.
For a new regression test, add a Lua file under `tests/` and list it in `tests/run.lua`.
The behavior tests run offline. Use the in-game checks above for client behavior.

## Local deployment

On Linux, use Git and Python 3.9 or newer from the repository root. The script
targets WoW Forever under Steam Proton prefix `3857424383` in your home directory.
It verifies the files before replacing the installed `Interface/AddOns/EqManager`
folder. Keep local edits in the repository.

```sh
python3 deploy.py --dry-run
python3 deploy.py
```

Run `git config --local core.hooksPath .githooks` once per clone to deploy after
each commit. On Linux the hook runs `python3 deploy.py --package`, which also
writes `EqManager-<commit>.zip` beside the addon and removes older local hash
archives. On Windows the hook uses `deploy.ps1` and `package.ps1`. Local packaging
does not publish a release.
