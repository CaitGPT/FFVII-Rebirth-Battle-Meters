# Changelog

## 1.3.1

- Japanese: the panel's text follows the game's text language (Options > Language Text & Audio), in both styles. The
  characters' names, Total and Off come from the game itself. English is unchanged. `language = "auto"` in `config.lua`
  (or `"en"`, `"ja"`) chooses.
- In Japanese, a word too wide for its place in the compact style gets a slightly smaller font, and is cut short only if it
  still doesn't fit.
- `font` in `config.lua`: `"engine"`, the default, keeps the engine's font, which also draws Japanese. `"game"` tries the
  game's own Japanese font, and `"auto"` uses it only in Japanese. It is not yet checked in the game.

## 1.3.0 (2026-12-04)

- An optional compact style, by HenryNugraha: set `layout = "compact"` in `config.lua`. A bar per character, its length that
  character's share of the total, in party order for the whole battle with Unattributed last. Ctrl+Shift+D steps through Off,
  DPS · Compact, DPS · Full, HPS · Compact, HPS · Full, DTPS · Compact, DTPS · Full, All · Grid (all three meters side by side)
  and All · Stack (one under the other); each press shows the view's name for 2 seconds. A meter shows once it has something
  to count. `scale` resizes the compact panel.
- The classic panel stays the default and is unchanged.
- In the compact style Tifa stays black, as on the classic panel: her bar is solid, with a thin light edge so it shows on the
  dark panel.
- A panel draw that takes over 8 ms is logged in `UE4SS.log` (`slow draw`), with its view.
- The compact panel makes its widgets a few at a time after its first draw, so the first switch to the grid or the stack
  doesn't stall the game.
- A meter chosen in one style opens as its nearest view in the other.

## 1.2.0 (2026-11-21)

For most players this changes nothing yet. It is released ahead of our upcoming Simulator Upgrade mod, as a
quality-of-life update for anyone who will use both.

- Stands aside in Simulator Upgrade's Custom Training course, as it already does on Training Dummy's courses: that mod
  shows its own meters panel there (Battle Meters' and Training Dummy's meters in one), so the two panels no longer
  overlap. Battle Meters looks for the `meters-active.txt` marker Simulator Upgrade keeps in its mod folder while a
  course runs, at the battle's start and once a second after it. Everywhere else it works exactly as in 1.1.0.

## 1.1.0 (2026-11-08)

- Damage and healing by character, with the optional Battle Meters Native mod (UE4SS 3.0.1 only). DPS and HPS get a coloured
  line and one row per party member: who dealt the damage, and who did the healing. Each is credited only up to the HP really
  lost or gained, so overkill and overhealing don't count, and whatever no hit explains (poison, Regen) shows as Unattributed.
  The totals are unchanged.
- DTPS shows one row per party member for the damage each one took, under its line. It needs no hit events, so it works
  without Battle Meters Native too.
- Without Battle Meters Native, or in a scene that sends no hit events, everything works as in 1.0.0: DPS shows the total, and
  HPS's line is by who received the healing.
- `meters.json` includes each meter's split.

## 1.0.0 (2026-11-03)

First release.

- A small panel with DPS, HPS or DTPS in any battle. Ctrl+Shift+D steps through them and off, and the mod starts off.
- HPS shows MP spent and healing per MP.
- A coloured line on HPS and DTPS shows each party member's share: who received the healing, and who took the damage.
- Resets at each battle. The last numbers stay for 8 seconds.
- Works alongside Training Dummy: on its courses, only its panel shows.
