# Tether

A World of Warcraft addon for the Forever client (Interface 16001). It needs no other addon.

The tooltip for a unit or an object under the mouse pointer hangs from the pointer and follows it: its top-left corner sits at the pointer's bottom-right. Near the right edge of the screen it hangs to the left of the pointer instead, and near the bottom edge above it, so it never covers the pointer. This edge behaviour can't work while the game hides a tooltip's size: the tooltip then hangs from its top-left corner, still at the set distance from the pointer. **In combat the tooltip is back where the game puts it.**

Only the tooltip the game places in its default corner moves. Tooltips of buttons, bag items and minimap buttons, and the comparison and link tooltips, stay where they are.

## Settings

Tether's page is in the game's Settings, under AddOns; its line in the game's Addon Compartment (the addon button by the minimap) opens it with a click, and hovering the line says what Tether does. The page is built from the game's own controls:

- **Hang the tooltip from the pointer**: the switch. Off, every tooltip is the game's own.
- **Hang from the other side at the screen's edges**: the edge behaviour above. Off, the game slides the tooltip back onto the screen.
- **To the right of the pointer's tip** and **Below the pointer's tip**: how far from the pointer's tip the tooltip's corner is, 0 to 60 px each (14 and 18 at first).

The last three are greyed while the switch is off. The page's Defaults button puts all four back. The settings are kept in `TetherDB`.

## Installing

Put `src/` in the game's `Interface/AddOns/` folder under the name `Tether` (or run `../link.sh tether`), then restart the game.

## How it works

Tether hooks the game's `GameTooltip_SetDefaultAnchor` and moves the tooltip to the pointer on every frame while it shows. It stops, leaving the tooltip to whoever owns it, when the tooltip gets another owner or hides, and in combat it puts the game's own anchor back. No state is stored on the game's tooltip frame; the only changes to it are secure post-hooks on its `SetOwner`, `FadeOut` and `OnHide`.

## Tests

Offline, from the repository root: `lua5.1 tools/test_place.lua` (where the tooltip goes for a pointer position) and `lua5.1 tools/test_load.lua` (every file of the TOC against a stub game: the hook, the following, combat, the saved settings, the Settings page and the compartment line). Lint: `luacheck .`.

## License

MIT. See [LICENSE](LICENSE). Copyright (c) 2026 Christoffer Hallas.

If you send a pull request or other contribution, you agree to the [CLA](CLA.md).
