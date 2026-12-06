# Tests

`./tests/run.sh` runs `e_inv.gd` headless: stand-ins for the game's inventory screen, player and data, but the item
functions are the game's own (generated from the decompiled game by `make_stubs.sh`, nothing from the game is stored here).
It checks which items can be deleted, the two-click confirm, stacks, favorites, opening chests and rebuilding after a new HUD.

`e_hotbar.gd` checks the bigger hotbar: slots added, row centered, keys 6-0 (and the keypad), locked while typing or in a menu, binding from the inventory, new HUD, another hotbar mod. A headless run can't press real keys, so the mod is given the key states (`key_override`).

`e_pages.gd` checks the page fix with the game's own paging code (generated into `stubs/inventory_pages.gd`): it first reproduces a four-page inventory with only 40 shown items, then checks two pages, no repeats, Next/Previous, items changing and the no-hidden-entries case.

`v_inv.gd` renders the buttons on a mock of the inventory screen (needs the windowed Godot build and `xvfb-run`, set `OUT=<folder>`).
The mock uses the HUD's real anchors and margins, but approximate colors and the default font.
The game's base size is 1920x1080 with 2D stretch, so judge the layout at 1920x1080.
