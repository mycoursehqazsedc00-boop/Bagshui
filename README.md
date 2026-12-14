<h1>
<img src="Images/Logo.svg" width="204" align="left" alt="Bagshui">
<div width="100%">&nbsp;<br></div>
</h1>

# Bagshui (Patched for WoW 1.12 / Turtle WoW)

> **Feng shui for your bags:** All-in-one autosorting inventory replacement for Vanilla WoW 1.12 and Turtle WoW, enhanced with optional client-mod integration and layout/tooltip fixes.

<h4><picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://github.com/veechs/Bagshui/wiki/images/BagshuiScreenshots.png">
  <img alt="Bagshui Screenshots" src="https://github.com/veechs/Bagshui/wiki/images/BagshuiScreenshots.png">
</picture><br>
<a href="https://github.com/veechs/Bagshui/wiki/Screenshots">More Screenshots</a></h4>

## Client Mods Used

All client mods are **optional** and `pcall`-guarded (`Components/ClientMods.lua`, exposed as `BsClientMods`). Without them, Bagshui behaves like upstream.

| Mod | Purpose in this addon | Required? |
|---|---|---|
| **SuperWoW** | Negative `GetContainerItemInfo` item charges; `GetInboxItemLink()` / `GetSendMailItemLink()` for accurate mail tooltips; `ExportFile()` / `ImportFile()` for Share file export/import | Optional |
| **Nampower** | `GetItemLevel()` (v5.0+) / `GetItemStatsField(itemId, "itemLevel")` for `ilvl()` rule & `Ctrl+Alt` Item Properties tooltip; `WriteCustomFile()` / `ReadCustomFile()` fallback for Share file export/import | Optional |
| **ClassicAPI** | `C_Container.GetContainerItemQuestInfo()` (`QuestStarter()`), `GetContainerItemEquipmentSetInfo()` (`Outfit()` / `EquipmentSet()`), `C_Item.GetItemSellPriceByID()` (`SellPrice()`), `C_Item.GetItemSetIDByID()` / `GetItemSetInfo()` (`ItemSet()`), `GetInboxItemLink()` / `GetSendMailItemLink()`, `C_Container.MoveItem()` / `SwapItems()` cursorless restack & bag swap, `C_Item.GetItemInfo()` item-level fallback, `C_Item.RequestLoadItemDataByID()` cache preload, native `EditBox:SetReadOnly()`, `GetAddOnMemoryUsage()` in `/bagshui report` | Optional |
| **UnitXP SP3** | `UnitXP("notify", "taskbarIcon")` taskbar flash when `ERR_INV_FULL` fires while the client is in the background (throttled to 60s); `UnitXP("version", "tag")` version reporting in `/bagshui mods` | Optional |
| **VanillaHelpers** | `WriteFile()` / `ReadFile()` fallback for Share file export/import | Optional |

## Features

- Single-window inventory for **Bags**, **Bank**, and **Keyring**.
- [Customizable layout and design](https://github.com/veechs/Bagshui/wiki/Profiles) with automatic grouping and sorting.
- [Categorization](https://github.com/veechs/Bagshui/wiki/Categories) via [rules](https://github.com/veechs/Bagshui/wiki/Rules) and item lists.
- Per-inventory and account-wide [search](https://github.com/veechs/Bagshui/wiki/Searching).
- Offline viewing of any character's inventory and [item counts in tooltips](https://github.com/veechs/Bagshui/wiki/Item-Information#info-tooltip).
- Identification of [profession reagents and crafted items](https://github.com/veechs/Bagshui/wiki/Professions).
- Color tinting of unusable items and badges for stock changes, quality, quest items, and unusability.
- Empty slot stacking, custom graphics for profession bag slots, automated bag swapping, and selling protection.
- Clam (Open Container), Disenchant, Pick Lock, Hearthstone, and item restacking tools.
- [Colorblind mode](https://github.com/veechs/Bagshui/wiki/Accessibility#colorblind-mode) and pfUI skinning.

## What Was Added / Improved

- **Added (`ClientMods.lua` & integrations):**
  - `ItemLevelStat(min [, max])` (`ilvl`, `itemlevel`, `statlevel`) rule function powered by Nampower (with ClassicAPI `C_Item.GetItemInfo()` fallback), plus **Item Level** display in the `Ctrl+Alt` Item Properties tooltip (`ItemInfo:AddTooltipInfo()`).
  - `QuestStarter()` (`StartsQuest`) rule function powered by ClassicAPI, validated against the live container slot so offline data never produces false positives.
  - `Outfit()` / `EquipmentSet()` (`Outfit_EquipmentManager`) rule powered by ClassicAPI Equipment Manager (automatically provides `Outfit()` when ItemRack/Outfitter are absent, and stays available as `EquipmentSet()` alongside them).
  - `SellPrice()` (`VendorPrice`, `price`) and `ItemSet()` (`GearSet`) rule functions powered by ClassicAPI, plus **Sell Price**, **Item Set**, and **Equipment Sets** lines in the `Ctrl+Alt` Item Properties tooltip.
  - Exact mail tooltips via `GetInboxItemLink()` / `GetSendMailItemLink()` (ClassicAPI & SuperWoW) with catalog fallback.
  - Cursorless direct container moves during **Restack** and **SwapBag** via ClassicAPI `C_Container.MoveItem()` / `SwapItems()` with automatic fallback to stock `PickupContainerItem()`.
  - Native `EditBox:SetReadOnly()` support on read-only windows (`GameReport`, `LogWindow`, `Share`) when running ClassicAPI v1.25.2+.
  - Turtle WoW 1.18.1 `ItemFixes.lua` entry for `[51217]` (Fashion Coin) and fixed `ShirtSlot` mapping (`INVTYPE_BODY`) in `GameInfo.lua`.
  - File-based Share export/import (`/bagshui share exportfile <name>` and `importfile <name>`) using SuperWoW, VanillaHelpers, or Nampower `CustomData/` with read-back verification.
  - Bags-full taskbar flash via UnitXP SP3 on `ERR_INV_FULL` (60s throttle).
  - ClassicAPI `C_Item.RequestLoadItemDataByID()` preload in `ItemInfo:LoadItemIntoLocalGameCache()` and addon memory reporting in `/bagshui report`.
  - `/bagshui mods` diagnostic command and expanded `/bagshui report` client-mod summary.
- **Improved:**
  - Added **Fit Window to Screen** setting (on by default) to cap columns and scale down oversized windows cleanly without exceeding screen bounds.
  - Attached `Bagshui.eventFrame` `OnUpdate` on demand (0 CPU when the event queue is empty) and moved `ItemButton_OnUpdate` to hover-only on-demand with a shared 15s stock-state badge sweep on the inventory window frame.
  - Throttled `Bagshui.Tooltips` `OnUpdate` to `0.05s`.
  - `Share:ProcessImport()` now returns `true`/`false`.
- **Fixed:**
  - Fixed oversized bag windows caused by the layout shrink loop bailing out prematurely when groups were unshrinkable at the current row height (`UpdateWindow()`, `GetLayoutRowDimensions()`).
  - Fixed tooltip flicker between hidden/stale item buttons and between overlapping Bags and Bank windows (`Bagshui.hoveredItemSlotButton`, `IsMouseOverWindowOccluded()`).
  - Fixed `ClientMods:Detect()` updating `Bagshui.environment.BS_SUPER_WOW_LOADED` (instead of `_G`), `ClientMods:GetItemLevel()` permanently caching `false` on uncached/failed lookups, and `WriteTextFile()` verifying `ExportFile()` via `ImportFile()` with accurate mod attribution (`SuperWoW` vs `Nampower`).
  - Fixed `Inventory.Cache.lua` passing swapped `reinitialize`/`initialize` arguments to `ItemInfo:Get()`, `ItemInfo.lua` random-suffix `nil` crash & plain-string matching (`ITEM_QUALITY_COLORS` nil guard), `Bagshui.Tooltips.lua` `SetHyperlink` `pcall` error check / `GetNumPoints()` precedence / nil guards, `Ui.ScrollableList.lua` always-truthy `type(entry.bagshuiInventoryType)`, and nil guards in `ActiveQuestItems.lua` and `Compat.lua`.
  - Replaced `string.gmatch` with Lua 5.0 `string.gfind` in `Slash:Tokenize()`.

## Usage

- `/bagshui` or `/bs` — Open slash command help.
- `/bagshui mods` — Print detected client mods, versions, and active integrations.
- `/bagshui report` — Open the Game Report window (includes client mods and memory usage when ClassicAPI is loaded).
- `/bagshui share exportfile <name>` — Export all custom Profiles, Categories, and Sort Orders to `Bagshui_<name>.txt`.
- `/bagshui share importfile <name>` — Import from `Bagshui_<name>.txt`.

## Compatibility & Languages

- **Auction & Mail:** Blizzard UI, aux, Mail, Postal Returned / Postal / CT_MailMod.
- **Cooldown Counts:** OmniCC, pfUI, ShaguTweaks, Turtle Dragonflight.
- **Interface & Rules:** pfUI skin, `Outfit()` (ItemRack / Outfitter), `Wishlist()` (AtlasLoot), Turtle WoW Guild Bank deposit, `Transmog()` (Tmog + Bagshui-Tmog).
- **Localizations:** English (`enUS`) and Chinese (`zhCN`).

## Documentation

- [Wiki](https://github.com/veechs/Bagshui/wiki)
- [FAQ](https://github.com/veechs/Bagshui/wiki/FAQ)
- [Walkthroughs](https://github.com/veechs/Bagshui/wiki/Walkthroughs)
- [Changelog](Changelog.md)

## Credits & License

- Original addon: **veechs** ([Bagshui](https://github.com/veechs/Bagshui)) and [contributors](Credits.md)
- Upstream support: <a href="https://www.buymeacoffee.com/veechs" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-orange.png" alt="Buy Me A Coffee" height="28"></a>
- License: Same as original addon ([LICENSE](LICENSE)).
