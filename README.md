# Inventory Manager

Things the inventory screen and hotbar are missing: a **Delete** button, **Open all chests**, **five more hotbar slots**, and a **fix for inventory pages** that come out blank or repeat items.

*This mod was coded with AI.*

- Client side only: nothing is sent to other players, and it works on any server.
- No menu and nothing to set up. The buttons appear in the info panel at the bottom right of the inventory screen.
- Every button needs a second click ("Click again") within a few seconds, so nothing happens by accident.

## Delete

Rest the mouse on an item in your inventory for a moment and its Delete button appears under the item's description. The buttons stay on that item while you move the mouse down to them, even if you cross other items on the way (the info panel switches back to the chosen item once you leave the grid).

- **Only items you can buy again can be deleted**: every drink from the vending machine (Catcher's Cola, Speed Slurpo, Shrink Soda, the wine and the rest) and the ring box. Fish, rods, treasure chests and everything else can't be deleted, because you couldn't get them back.
- **Stacks:** if the item is stacked (the game stacks drinks, and some mods stack more), you get **Delete 1** and **Delete all (xN)**. If it isn't stacked, you get a single **Delete** and it removes just that one.
- **Favorited items are never deleted.** Un-favorite the item first (right-click it).
- If you are holding the item, it is put away.

## Open all chests

When you have treasure chests, an **Open all chests (N)** button appears. It opens every chest at once and gives what the game gives for each one: a cosmetic you don't own yet, or $100 once you own them all. You get one message with the result instead of one pop-up per chest. Favorited chests are left closed.

## Bigger hotbar

Five more hotbar slots, **6 7 8 9 0**, added to the right of the game's five. They use the game's own slot graphics and sit in the same place on screen, and the whole row stays centered.

- **The keys are locked like the game's own 1-5**: they do nothing while you are typing in chat or have a menu or pop-up open. (Some hotbar mods keep reading the number keys while you type, so typing a 6 in chat would switch your item.)
- **Putting an item on a slot:** open the inventory, rest the mouse on an item and press 6, 7, 8, 9 or 0, exactly like 1-5. The keypad numbers work too. The inventory's tooltips and labels say 1-0 / 0 to match.
- Your bindings are saved with the rest of your hotbar.
- **Use only one hotbar mod.** If another mod has already added slots, Inventory Manager leaves the hotbar alone (it writes a line in the GDWeave log), but two expanding mods are best avoided anyway.

## Page fix

If your inventory has more pages than it should, some pages are nearly empty, or an item shows up on several pages, this is why: the game works out the number of pages from every entry of the tab, including hidden ones it never draws, and draws each page from a fixed starting point, so a page with hidden entries is short and reaches into the next page's items. Inventory Manager recounts the pages from what is really shown and redraws the page, so each item appears once and the page counter is right (for example 2 / 2 instead of 4 / 4).

- It only steps in when the open tab has hidden entries. With none, the game's own pages are left alone.
- It never changes or removes anything in your inventory, only what is displayed.
- It shows one pop-up naming the hidden entries it found (their item ids and how many) and saves the same line to `InventoryManager.log` in the game's data folder (`%APPDATA%\Godot\app_userdata\webfishing_2_newver`), which shows which mod they come from. (A GDScript mod can't write to GDWeave.log.)

## Works with other inventory mods

The mod never sorts, moves or restacks anything, so it doesn't fight with inventory sorting or stacking mods. It has not been tested together with them yet.

## Building

The mod is plain GDScript packed into `package/InventoryManager/InventoryManager.pck` with the Godot 3.5 engine's own packer:

```
godot --no-window -s pack.gd
./build.sh
```

`build.sh` makes `out/InventoryManager-mod.zip` (drop the folder into `GDWeave/mods`) and `out/InventoryManager-<version>.zip` (the Thunderstore upload).

## License

[MIT](LICENSE): you are free to copy, change and share your own versions of this mod, as long as you keep the copyright notice.
