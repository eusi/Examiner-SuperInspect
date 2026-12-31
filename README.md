# <img width="64" height="64" alt="logo_small" src="https://github.com/user-attachments/assets/251d011c-ba44-4a6a-91d2-aab8723ff1b0" /> Examiner Enhanced
> **An Advanced Inspection Addon**

With Examiner, you can inspect other players' gear, stats, item level/GearScore, talents, PvP details, achievements, guild information, professions, glyphs and runes in one convenient window. Mouseover shortcuts, gear comparisons and a searchable inspection cache make inspecting players quick and comfortable.

Examiner Enhanced builds on Aezay's Examiner, extensively enhanced by sAks since 2024.

**Examiner Enhanced - Major Enhancements Since Examiner 2024:**

- **UI Overhaul:** New themes, scaling and customization.
- **Compatibility:** Supports all WoW versions, incl. Retail, Forever, Classic.
- **New Features:** Professions, Player Actions, Achievements, Role Indicators, SoD Runes and Glyphs.
- **Gear & Stats:** GearScore, improved stats and a new gear list.
- **Talents & PvP:** Improved talent views and improved PvP information.
- **Player Cache:** Search, filtering and sorting.
- **Integrations to Inspect:** Minimap, Titan Panel, Bazooka and WoW's addon list.
- **Further Improvements:** Gamepad support and faster & smoother inspections.

[*Full Changelog*](https://github.com/eusi/Examiner-SuperInspect/blob/master/CHANGELOG.md)

## Installation

We recommend an addon manager such as CurseForge, Wago App, or Minion (WoWInterface) to keep Examiner up to date.

- **Automatic:** Install via [CurseForge](https://www.curseforge.com/wow/addons/examiner-superinspect), [WoWInterface](https://www.wowinterface.com/downloads/fileinfo.php?id=26695#info), or [Wago](https://addons.wago.io/addons/examiner-superinspect-forever-retail-classic-sod).
- **Manual:** Download the ZIP from [GitHub Releases](https://github.com/eusi/Examiner-SuperInspect/releases) and extract the `Examiner` folder into your WoW client's `Interface/AddOns` folder. Then restart WoW.

<br>
<br>

![Examiner screenshots](https://github.com/user-attachments/assets/ce5fcfd7-b708-41de-8b65-bfaf9b6ae6fb)

**Supported clients:** Retail, Forever, Classic Era (incl. Hardcore and Season of Discovery), TBC Anniversary, and Mists of Pandaria Classic.

## Features

- **Gear overview:** Equipped items, item levels, GearScore, and combined gear stats.
- **3D model:** Rotate, move, and zoom - even NPCs and players from the opposite faction.
- **Inspect keybindings:** Inspect mouseover, your target, and yourself.
- **Combat-aware inspections:** Inspect players during combat when available. See a clear notice when data is missing, preview cached data, and get automatic retries after combat.
- **Talents:** Interactive trees and spell tooltips. Retail/Forever build exports and Wowhead links.
- **PvP:** Honor, kills, ranks, rank progress, and rated records on Retail, TBC and Mists.
- **Player cache:** Save inspections for later, with optional background caching for party members. Search, filter, and sort saved players.
- **Guilds:** Guild details and crests where available.
- **Achievements:** Completion dates, points, and rewards (Retail/Mists).
- **Professions:** Shows profession skill levels (Forever).
- **Runes:** Equipped Season of Discovery runes (SoD).
- **Glyphs:** Major and minor glyphs (Mists).
- **Auto-inspect:** Follow target changes while Examiner is open.
- **Modules:** Enable/disable modules and tabs.
- **Player actions:** Add friends, invite players, open a whisper, or view WoW Armory profiles.
- **Gear List:** A compact list of all items with item levels and an overall score.
- **Gear comparison:** Stat differences between players or individual items.
- **Settings:** Customize inspection, item-level, tooltip and caching options.
- **Appearance:** Window size and position, multiple themes, LibSharedMedia fonts, and text or icon menus.
- **11 translations:** enUS, deDE, frFR, esES, esMX, itIT, ptBR, koKR, ruRU, zhCN, zhTW.

Features depend on the client and available inspect data.

## Quick start

- **Inspect** through the player's unit menu or via `/ins [unit]`.
- Assign shortcuts under **Key Bindings > Examiner** if needed.
- Only gear is **cached** by default. Enable optional caching under **More > Settings**.

## Controls

- **Gear comparison:** Shift-left-click **Stats** to mark a reference, Shift-right-click to clear it.
- **Cache search and filters:** In **More > Cached Players**, use the filter icon to search by player or guild name and combine the search with class, level and alt filters. Click **X** or press **Esc** to close the search bar. Use **Clear filters** to show everyone again.
- **Model:** Left-drag to rotate, right-drag to move, scroll to zoom. Ctrl-left-click changes the background, Ctrl-right-click toggles it.
- **Gear List:** Turn it off under **More > Modules**.
- **Style / menu:** Choose these independently under **More > Appearance**.
- **Talent trees:** Switch views with the button in **Talents**. Set the default under **More > Appearance > Talent view**. Mists Classic uses talent and glyph rows.
- **Player actions and Armory:** Toggle independently under **More > Modules**.
- **Titan Panel / Bazooka:** Enable Examiner in your bar.
- **Minimap:** Enable under **More > Appearance**, drag to move.
- **Launcher (bar, minimap or addon list):** Left-click to inspect your target (or yourself), click again to close. Right-click for Settings.
- **WoW Options > AddOns > Examiner:** Open Examiner, Settings, or Appearance, or jump to WoW’s key bindings.

## Commands

`/ex` or `/examiner` lists all available commands. Both prefixes work with the following:

| Command | Action |
| --- | --- |
| `/ex inspect [unit]` or `/ins [unit]` | Inspect a player. Defaults to your target, or yourself without a target. |
| `/ex reset` | Center the window when **Make Examiner Movable** is enabled under Appearance. |
| `/ex si <itemLink>` | Print an item's gear stats. |
| `/ex compare <itemLink1> <itemLink2>` | Print item stat differences. |
| `/ex clearcache` | Delete all cached inspection data. |

## Support

Report bugs or suggest features in [GitHub Issues](https://github.com/eusi/Examiner-SuperInspect/issues).

## Ideas for future improvements

- **Cleaner addon structure:** One shared TOC for all supported clients instead of multiple ones.
- **Forever Dual Spec:** Show both talent specs once Blizzard provides the required API, finally.
- **Mouseover pre-inspection:** Fetch data on mouseover for faster inspections. The trade-off is more background work and cache space...

## History & Credits

I took over and rebuilt Aezay's original Examiner from taxidriveer in 2024, followed by another major overhaul in 2026, while keeping the original idea.

- Aezay, the original author of Examiner.
- taxidriveer, who took over from Aezay in 2019.
- Chester, the original author of SuperInspect, who gave me the idea to make this mod.
- Haldamir of Gorgonnash, for the German translation.
- Qcat0214, who made the Chinese translation for the 1.13.2 patch.
- omosiro, who made the Korean translation.
- chkid, for the Korean translation update for the 1.13.2 patch.
- g3gg0, changes to the German translation & author to one of the SuperInspect versions.
- Pettigrow of Sinstralis, for the translation to French.
- Siphony of EU-Onyxia, updated German translation.
- Dridzt, for some of the changes required to make Examiner work properly again in WotLK.
- quicksylver, for updating the English patterns to WotLK.
- Darigaaz of SoulFlayer(RU) for the Russian translation.
- Hoofik of AshenVale for the 3.0 patch update of the Russian translation.
- Maxfunkey (aka Carambha of EU-Lordearon), patch 3.0.2 update of the German and French translations.
- Thorakon (aka Pulgrim of EU-Alexstrasza), for the patch 3.0.3 update of the German translation.
- ericyen, for the Taiwan translation for the 3.1 release.
- eusi, for the updated talent module in Mists of Pandaria.
- ywfn, for making the PvP module work with all pvp and battleground changes.
- fallendos, for an update to the Korean patterns.
- Netrox, for the help in updating the talents module for WoD.
- Cidrei, updates to the GetUpgradedItemLevel lib to fix itemLevels for Timewarped items.
- Valmere for ZG enchants and more.
- vanillalad for Details talents implementation and AQ enchant (enUS).
- All the people using Examiner!

Cheers,<br>
sAks/eusi
