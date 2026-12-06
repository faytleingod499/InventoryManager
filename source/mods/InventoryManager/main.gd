extends Node

# Inventory Manager
# Adds two things to the game's inventory screen, in the info panel at the bottom right:
#  - Delete: for items you can buy again (the drinks from the vending machine and the ring box). Unstacked items are
#    deleted one by one; for a stack there is "Delete 1" and "Delete all". Favorited items are never deleted.
#  - Open all chests: opens every treasure chest at once, with the same reward the game gives (a cosmetic you don't
#    own yet, otherwise $100), and shows one message instead of one per chest. Favorited chests are left alone.
# It never sorts or reorders the inventory, so it works next to inventory sorting mods.
# Both buttons need a second click within a few seconds, so nothing happens by accident.
#  - Bigger hotbar: five more slots (keys 6 7 8 9 0) next to the game's five, made as copies of the game's own slot so
#    they look the same, with the whole row staying centred. The keys follow the game's own rule for 1-5: they do
#    nothing while you type in chat or have a menu open. In the inventory, hover an item and press 6-0 to put it there.
#    Not used if another mod has already added slots to the hotbar.
#  - Page fix: the game counts hidden entries when it works out how many inventory pages there are and where each page
#    starts, but doesn't draw them, so pages can come out blank, or show items that are also on the page before. When the
#    open tab has such entries, this recounts the pages from what is really shown and redraws the page. It does nothing
#    when there are none (the game's own pages are right then), and it never changes the inventory itself.

const VERSION = "1.2.2"
const LOG_FILE = "user://InventoryManager.log"   # %APPDATA%\\Godot\\app_userdata\\webfishing_2_newver\\ on Windows

const CHEST_ID = "treasure_chest"
const DELETABLE_IDS = ["ringbox"]        # sold in the general shop
const DELETABLE_PREFIXES = ["potion_"]   # every drink, all sold in the vending machine
const CONFIRM_TIME = 3.0                 # seconds the second click stays valid
const POLL = 0.1                         # seconds between button updates
const DWELL = 0.25                       # the mouse must rest this long on an item before the buttons switch to it
const RESTORE_AFTER = 0.3                # seconds outside the grid before the info panel goes back to the chosen item

# the extra hotbar slots: the key that picks each one (the number row or the keypad) and the hotbar index of the first
const HOTBAR_FIRST = 5
const HOTBAR_LABELS = [6, 7, 8, 9, 0]
const HOTBAR_KEYS = [[KEY_6, KEY_KP_6], [KEY_7, KEY_KP_7], [KEY_8, KEY_KP_8], [KEY_9, KEY_KP_9], [KEY_0, KEY_KP_0]]

const COL_NORMAL = Color(0.662745, 0.498039, 0.286275, 1)
const COL_HOVER = Color(0.772549, 0.603922, 0.384314, 1)
const COL_PRESSED = Color(0.631373, 0.466667, 0.258824, 1)
const COL_OFF = Color(0.5, 0.42, 0.32, 0.75)
const COL_WARN = Color(0.78, 0.33, 0.27, 1)
const COL_WARN_HOVER = Color(0.86, 0.42, 0.34, 1)
const COL_WARN_PRESSED = Color(0.66, 0.26, 0.21, 1)
const COL_TEXT = Color(1, 0.933333, 0.835294, 1)
const COL_TEXT_OFF = Color(0.85, 0.78, 0.68, 0.7)

var clock = 0.0
var poll = 0.0
var inv = null          # the game's inventory screen
var box = null          # my container of buttons, a child of the info panel
var row = null
var btn_one = null
var btn_all = null
var btn_chests = null
var target_ref = 0      # the item the buttons act on: the last item the mouse RESTED on (see DWELL)
var hover_ref = 0       # the item under the mouse right now (0 = none)
var hover_since = 0.0   # clock time the mouse arrived on hover_ref
var left_at = 0.0       # clock time the mouse last left an item
var panel_stale = false # the game's info panel shows some other item than the target
var armed_what = ""     # "one", "all" or "chests": the button that was clicked once
var armed_ref = 0
var armed_until = 0.0
var last_sig = ""
var hotbar = null       # the game's hotbar row (HBoxContainer) when my slots are in it
var hotbar_foreign = null  # a hotbar row some other mod already changed: left alone
var key_was_down = [false, false, false, false, false]
var told_hidden = ""    # the hidden entries already shown in a pop-up this session
var pages_note = ""     # what was last written to the log about hidden entries (so it is written once per change)
var slot_scene = null   # the game's inventory slot scene, loaded on first use
var slot_factory = null # tests only: makes a slot when the game's scene isn't there


func _process(delta):
	clock += delta
	_hotbar_keys()
	if inv != null and is_instance_valid(inv):
		_fix_pages()
		_follow_mouse()
	poll += delta
	if poll < POLL:
		return
	poll = 0.0
	_tick()


# The items sit in a grid, so on the way from an item to the buttons the mouse crosses other items. Those must not
# become the target: an item only counts after the mouse has rested on it for DWELL. The game's info panel changes on
# every item the mouse touches, so once the mouse is off the items it is put back to the chosen item, which means the
# panel and the buttons always talk about the same item.
func _follow_mouse():
	var r = 0
	var hs = inv.get("hovered_slot")
	if typeof(hs) == TYPE_OBJECT and is_instance_valid(hs):
		var sr = hs.get("saved_ref")
		if sr != null:
			r = sr
	if r != hover_ref:
		hover_ref = r
		if r != 0:
			hover_since = clock
			panel_stale = r != target_ref   # the game's panel now shows r
			if panel_stale and target_ref != 0:
				_show_panel(target_ref, hs)   # same frame, before drawing: no flash of the other item
		else:
			left_at = clock
	if hover_ref != 0:
		if hover_ref != target_ref and clock - hover_since >= DWELL:
			target_ref = hover_ref
			panel_stale = false
			_show_panel(target_ref, hs)   # now it is the chosen one, so its description may show
	elif panel_stale and clock - left_at >= RESTORE_AFTER:
		_restore_panel()


func _slot_for(ref):
	if ref == 0:
		return null
	var grid = inv.get("item_grid")
	if typeof(grid) != TYPE_OBJECT or not is_instance_valid(grid):
		grid = inv.get_node_or_null("Panel/items")
	if grid == null:
		return null
	for c in grid.get_children():
		if c.is_queued_for_deletion():
			continue
		if c.get("saved_ref") == ref:
			return c
	return null


# Shows the target item in the game's info panel again, with the game's own function for hovering an item.
# Shows the description of `ref` in the game's info panel while the mouse may be on another slot (`under`). The game's
# own _item_entered is used; hovered_slot is put back to the slot really under the mouse (the 1-5 hotbar keys use it).
func _show_panel(ref, under):
	var slot = _slot_for(ref)
	var item = find_item(ref)
	if slot == null or item == null or not inv.has_method("_item_entered"):
		return
	inv._item_entered(slot, item)
	inv.hovered_slot = under
	panel_stale = false


func _restore_panel():
	panel_stale = false
	var slot = _slot_for(target_ref)
	var item = find_item(target_ref)
	if slot == null or item == null or not inv.has_method("_item_entered"):
		return
	inv._item_entered(slot, item)
	inv.hovered_slot = null   # the mouse is not on that item


func _on_button_hover():
	if panel_stale and hover_ref == 0:
		_restore_panel()


func _tick():
	_find_hotbar()
	_find_inventory()
	if inv == null or box == null or not is_instance_valid(box):
		return
	if not inv.is_visible_in_tree():
		_disarm()
		last_sig = ""
		return
	# only an item that is on the screen right now can be the target (the page or the tab may have changed)
	if target_ref != 0 and (find_item(target_ref) == null or _slot_for(target_ref) == null):
		target_ref = 0
		panel_stale = false
	_update_ui()
	_fix_hotbar_hints()


# ---------------------------------------------------------------------------------------------------- page fix

# How the game pages the inventory (inventory.gd `_refresh`): the entries of the open tab are listed (hidden ones too),
# the page count is that list divided by the page size, and page N is drawn from entry N*size onward, skipping hidden
# entries without counting them toward the page. So with hidden entries a page draws too few items and reaches into the
# next page's entries (the same item turns up on several pages), and the last pages are almost empty.
func _fix_pages():
	if not inv.is_visible_in_tree():
		return
	var grid = inv.get("item_grid")
	var data = get_node_or_null("/root/PlayerData")
	var globals = get_node_or_null("/root/Globals")
	if typeof(grid) != TYPE_OBJECT or not is_instance_valid(grid) or data == null or globals == null:
		return
	var per = inv.get("items_per_page")
	var tab = inv.get("tab_type")
	var cur = inv.get("page")   # the game's clamp() makes this a float
	if (typeof(per) != TYPE_INT and typeof(per) != TYPE_REAL) or per <= 0 or tab == null or (typeof(cur) != TYPE_INT and typeof(cur) != TYPE_REAL):
		return
	per = int(per)
	var shown = []     # entries the game would draw
	var hidden = {}    # id -> how many hidden entries
	var hidden_count = 0
	for item in data.inventory:
		if typeof(item) != TYPE_DICTIONARY or not globals.item_data.has(item.get("id")):
			continue
		var res = globals.item_data[item["id"]]["file"]
		if res.category != tab:
			continue
		if res.item_is_hidden:
			hidden_count += 1
			hidden[item["id"]] = hidden.get(item["id"], 0) + 1
		else:
			shown.append(item)
	if hidden_count == 0:
		pages_note = ""
		return   # nothing hidden: the game's own paging is right, leave it alone
	var last_page = max(0, int(ceil(shown.size() / float(per))) - 1)
	var page = int(clamp(cur, 0, last_page))
	inv.page = page
	var want = []
	for i in range(page * per, min(shown.size(), (page + 1) * per)):
		want.append(shown[i])
	var have = []
	for c in grid.get_children():
		if not c.is_queued_for_deletion():
			have.append(c.get("saved_ref"))
	var same = have.size() == want.size()
	if same:
		for i in range(want.size()):
			if have[i] != want[i]["ref"]:
				same = false
				break
	if not same:
		_draw_page(grid, want, data)
	_set_page_controls(page, last_page)
	var note = str(hidden_count) + "/" + str(shown.size()) + "/" + str(tab)
	if note != pages_note:
		pages_note = note
		var ids = []
		for id in hidden.keys():
			ids.append(str(id) + " x" + str(hidden[id]))
		var list = PoolStringArray(ids).join(", ")
		var line = "the " + str(tab) + " tab has " + str(hidden_count) + " hidden entries the game counts as pages (" + list + "); showing " + str(shown.size()) + " items in " + str(last_page + 1) + " pages"
		print("[InventoryManager] ", line)
		_write_log(line)
		# a mod written in GDScript can't write to GDWeave.log (that is the C# loader's file), so the same is in its own
		# log file and shown once in a pop-up
		if list != told_hidden and data.has_method("_send_notification"):
			told_hidden = list
			data._send_notification("hidden inventory entries (" + str(tab) + "): " + list.left(90), 1)


func _write_log(line):
	var f = File.new()
	var mode = File.READ_WRITE if f.file_exists(LOG_FILE) else File.WRITE
	if mode == File.READ_WRITE and f.open(LOG_FILE, File.READ) == OK:
		var big = f.get_len() > 100000   # start over rather than grow forever
		f.close()
		if big:
			mode = File.WRITE
	if f.open(LOG_FILE, mode) != OK:
		return
	f.seek_end()
	var t = OS.get_datetime()
	f.store_line("%04d-%02d-%02d %02d:%02d:%02d [InventoryManager %s] %s" % [t["year"], t["month"], t["day"], t["hour"], t["minute"], t["second"], VERSION, line])
	f.close()


func _set_page_controls(page, last_page):
	var label = inv.get_node_or_null("Panel/HBoxContainer/Label")
	if label != null:
		label.text = str(page + 1) + " / " + str(last_page + 1)
	var prev = inv.get("prev_page")
	var next = inv.get("next_page")
	if typeof(prev) == TYPE_OBJECT and is_instance_valid(prev):
		prev.disabled = page == 0
	if typeof(next) == TYPE_OBJECT and is_instance_valid(next):
		next.disabled = last_page <= page


# draws the slots like the game's own `_refresh` does
func _draw_page(grid, items, data):
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	inv.hovered_slot = null
	for item in items:
		var button = _new_slot()
		if button == null:
			return
		grid.add_child(button)
		button._setup_item(item["ref"])
		button.slot = data.inventory.find(item)
		var screen = inv.owner if inv.owner != null else inv
		button.connect("pressed", screen, "_item_pressed", [item])
		button.connect("_right_click", inv, "_item_locked", [item["ref"]])
		button.connect("mouse_entered", inv, "_item_entered", [button, item])
		button.connect("mouse_exited", inv, "_item_exited", [button])


func _new_slot():
	if slot_factory != null:
		return slot_factory.call_func()
	if slot_scene == null:
		slot_scene = load("res://Scenes/HUD/inventory_item.tscn")
	if slot_scene == null:
		return null
	return slot_scene.instance()


# ---------------------------------------------------------------------------------------------------- bigger hotbar

func _the_player():
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.size() == 0:
		return null
	return players[0]


func _the_hud():
	var player = _the_player()
	if player == null:
		return null
	var hud = player.get("hud")
	if typeof(hud) != TYPE_OBJECT or not is_instance_valid(hud):
		return null
	return hud


func _find_hotbar():
	var hud = _the_hud()
	if hud == null:
		return
	var row_node = hud.get_node_or_null("main/in_game/hotbar")
	if row_node == null:
		return
	if row_node == hotbar and is_instance_valid(hotbar):
		_ensure_hotbar_keys()
		return
	if row_node == hotbar_foreign:
		return
	if row_node.get_child_count() != 5:
		# not the game's five slots: another mod has already changed the hotbar, so I stay out of it
		hotbar_foreign = row_node
		hotbar = null
		print("[InventoryManager] the hotbar already has ", row_node.get_child_count(), " slots (another mod?), no extra slots added")
		return
	_build_hotbar(hud, row_node)


func _build_hotbar(hud, row_node):
	var template = row_node.get_child(row_node.get_child_count() - 1)
	var empty_hand = {"id": "empty_hand", "ref": 0, "size": 1.0, "quality": 0, "tags": []}
	for i in range(HOTBAR_LABELS.size()):
		# a copy of the game's own slot, so it looks and behaves the same
		var slot = template.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS | Node.DUPLICATE_USE_INSTANCING)
		slot.name = "InventoryManagerSlot" + str(HOTBAR_LABELS[i])
		slot.set("force_hotkey", HOTBAR_LABELS[i])
		slot.set("saved_ref", 0)
		row_node.add_child(slot)
		# the game's refresh disconnects this and connects it again with the item; it must exist first
		if hud.has_method("_item_pressed"):
			slot.connect("pressed", hud, "_item_pressed", [empty_hand])
	hotbar = row_node
	if _ensure_hotbar_keys():
		return
	var data = get_node_or_null("/root/PlayerData")
	if data != null:
		data.emit_signal("_hotbar_refresh")


# the game's hotbar list has an entry per slot (0-4); the extra slots need theirs. A loaded save or a reset brings the
# short list back, so this is checked all the time. Returns true if it added any (and asked the HUD to redraw).
func _ensure_hotbar_keys():
	var data = get_node_or_null("/root/PlayerData")
	if data == null or typeof(data.get("hotbar")) != TYPE_DICTIONARY:
		return false
	var added = false
	for i in range(HOTBAR_LABELS.size()):
		if not data.hotbar.has(HOTBAR_FIRST + i):
			data.hotbar[HOTBAR_FIRST + i] = 0
			added = true
	if added:
		data.emit_signal("_hotbar_refresh")
	return added


# Same rule as the game's own 1-5: nothing while typing in chat or with a menu or popup open (the game sets the player's
# `busy` for all of those). With the inventory open the keys put the hovered item on that slot instead, like 1-5 do.
func _hotbar_keys():
	var pressed = []
	for i in range(HOTBAR_KEYS.size()):
		var down = _key_down(i)
		if down and not key_was_down[i]:
			pressed.append(i)
		key_was_down[i] = down   # also while blocked, so holding a key through a closing menu does nothing
	if pressed.empty() or hotbar == null or not is_instance_valid(hotbar):
		return
	var player = _the_player()
	var hud = _the_hud()
	if player == null or hud == null:
		return
	if hud.get("using_chat") == true:
		return
	var popups = hud.get("popups")
	if typeof(popups) == TYPE_ARRAY and popups.size() > 0:
		return
	_ensure_hotbar_keys()
	for i in pressed:
		if inv != null and is_instance_valid(inv) and inv.is_visible_in_tree():
			_bind_hovered(HOTBAR_FIRST + i)
		elif player.get("busy") != true and player.has_method("_equip_hotbar"):
			player._equip_hotbar(HOTBAR_FIRST + i)


var key_override = null   # tests only: a headless run can't press real keys, so it supplies the key states

func _key_down(i):
	if key_override != null:
		return key_override[i]
	return Input.is_key_pressed(HOTBAR_KEYS[i][0]) or Input.is_key_pressed(HOTBAR_KEYS[i][1])


func _bind_hovered(hotbar_slot):
	var hs = inv.get("hovered_slot")
	if typeof(hs) != TYPE_OBJECT or not is_instance_valid(hs):
		return
	var index = hs.get("slot")
	var data = get_node_or_null("/root/PlayerData")
	if data == null or typeof(index) != TYPE_INT or index < 0 or index >= data.inventory.size():
		return
	data._bind_hotbar_slot(hotbar_slot, index)


# The game's inventory slots label the tenth slot "10" and its tooltips say "Press 1-5"; show 0 and 1-0 instead.
func _fix_hotbar_hints():
	if hotbar == null or inv == null or not is_instance_valid(inv):
		return
	var grid = inv.get("item_grid")
	if typeof(grid) != TYPE_OBJECT or not is_instance_valid(grid):
		return
	for c in grid.get_children():
		var label = c.get("hotkey_node")
		if typeof(label) == TYPE_OBJECT and is_instance_valid(label) and label.get("text") == "10":
			label.text = "0"
		var tip = c.get_node_or_null("root/tooltip_node")
		if tip != null:
			var body = tip.get("body")
			if typeof(body) == TYPE_STRING and body.find("Press 1-5 to") != -1:
				tip.set("body", body.replace("Press 1-5 to", "Press 1-0 to"))


# ---------------------------------------------------------------------------------------------------- finding the screen

func _find_inventory():
	# looked up every time: a new player (new world, respawn) builds a new HUD with a new inventory screen
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.size() == 0:
		return
	var hud = players[0].get("hud")
	if typeof(hud) != TYPE_OBJECT or not is_instance_valid(hud):
		return
	var screen = hud.get_node_or_null("main/menu/tabs/inventory")
	if screen == null:
		return
	if screen == inv and box != null and is_instance_valid(box):
		return
	if screen.get_node_or_null("Panel3") == null:
		print("[InventoryManager] the inventory screen has no info panel, buttons not added")
		return
	inv = screen
	_build_ui()


func _build_ui():
	var panel = inv.get_node("Panel3")
	var old = panel.get_node_or_null("InventoryManagerButtons")
	if old != null:
		old.queue_free()
	box = VBoxContainer.new()
	box.name = "InventoryManagerButtons"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.anchor_left = 0.0
	box.anchor_right = 1.0
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.margin_left = 12
	box.margin_right = -12
	box.margin_top = -12
	box.margin_bottom = -12
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.add_constant_override("separation", 6)
	box.visible = false
	panel.add_child(box)

	row = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_constant_override("separation", 6)
	box.add_child(row)

	btn_one = _make_button("_on_one")
	btn_all = _make_button("_on_all")
	row.add_child(btn_one)
	row.add_child(btn_all)
	btn_chests = _make_button("_on_chests")
	box.add_child(btn_chests)
	last_sig = ""


func _make_button(method):
	var b = Button.new()
	# the game's own button script: hover and click sounds
	var generic = "res://Scenes/Menus/Main Menu/ui_generic_button.gd"
	if ResourceLoader.exists(generic):
		b.set_script(load(generic))
	b.rect_min_size = Vector2(0, 34)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.add_color_override("font_color", COL_TEXT)
	b.add_color_override("font_color_hover", COL_TEXT)
	b.add_color_override("font_color_pressed", COL_TEXT)
	b.add_color_override("font_color_disabled", COL_TEXT_OFF)
	b.connect("pressed", self, method)
	b.connect("mouse_entered", self, "_on_button_hover")
	_style(b, false)
	return b


func _style(b, warn):
	b.add_stylebox_override("normal", _box(COL_WARN if warn else COL_NORMAL))
	b.add_stylebox_override("hover", _box(COL_WARN_HOVER if warn else COL_HOVER))
	b.add_stylebox_override("pressed", _box(COL_WARN_PRESSED if warn else COL_PRESSED))
	b.add_stylebox_override("disabled", _box(COL_OFF))
	b.add_stylebox_override("focus", StyleBoxEmpty.new())


func _box(color):
	var s = StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(8)
	s.content_margin_left = 8.0
	s.content_margin_right = 8.0
	s.content_margin_top = 4.0
	s.content_margin_bottom = 4.0
	return s


# ---------------------------------------------------------------------------------------------------- what is on offer

func is_deletable(id):
	id = str(id)
	if DELETABLE_IDS.has(id):
		return true
	for p in DELETABLE_PREFIXES:
		if id.begins_with(p):
			return true
	return false


func find_item(ref):
	if ref == null or ref == 0:
		return null
	for it in PlayerData.inventory:
		if it.get("ref") == ref:
			return it
	return null


func count_of(item):
	if item.has("count"):
		return int(max(int(item["count"]), 1))
	return 1


func is_favorite(ref):
	return PlayerData.locked_refs.has(ref)


func item_name(id):
	var d = Globals.item_data.get(id)
	if d != null and d.has("file"):
		return str(d["file"].item_name)
	return str(id)


# how many chests "open all" would open (favorited ones are skipped)
func chest_total():
	var total = 0
	for it in PlayerData.inventory:
		if it.get("id") == CHEST_ID and not is_favorite(it.get("ref")):
			total += count_of(it)
	return total


func _armed(what, ref):
	return armed_what == what and armed_ref == ref and clock < armed_until


func _disarm():
	armed_what = ""
	armed_ref = 0
	armed_until = 0.0


func _update_ui():
	var item = find_item(target_ref)
	if item == null:
		target_ref = 0
	var can_delete = item != null and is_deletable(item.get("id"))
	var fav = can_delete and is_favorite(target_ref)
	var count = count_of(item) if can_delete else 0
	var chests = chest_total()
	var a_one = _armed("one", target_ref)
	var a_all = _armed("all", target_ref)
	var a_chests = _armed("chests", 0)
	var sig = str([can_delete, fav, count, chests, a_one, a_all, a_chests, target_ref])
	if sig == last_sig:
		return
	last_sig = sig

	row.visible = can_delete
	btn_one.visible = can_delete
	btn_all.visible = can_delete and count > 1 and not fav
	btn_chests.visible = chests > 0
	box.visible = can_delete or chests > 0

	if can_delete:
		if fav:
			btn_one.text = "Unfavorite to delete"
			btn_one.disabled = true
			_style(btn_one, false)
		else:
			btn_one.disabled = false
			if a_one:
				btn_one.text = "Click again"
			elif count > 1:
				btn_one.text = "Delete 1"
			else:
				btn_one.text = "Delete"
			_style(btn_one, a_one)
		if count > 1 and not fav:
			btn_all.disabled = false
			btn_all.text = "Click again" if a_all else "Delete all (x" + str(count) + ")"
			_style(btn_all, a_all)
	if chests > 0:
		btn_chests.disabled = false
		if a_chests:
			btn_chests.text = "Click again to open " + str(chests)
		else:
			btn_chests.text = "Open all chests (" + str(chests) + ")"
		_style(btn_chests, a_chests)


# ---------------------------------------------------------------------------------------------------- clicks

func _on_one():
	_click("one", target_ref)

func _on_all():
	_click("all", target_ref)

func _on_chests():
	_click("chests", 0)


func _click(what, ref):
	if _armed(what, ref):
		_disarm()
		last_sig = ""
		if what == "chests":
			open_all_chests()
		else:
			delete_item(ref, what == "all")
		return
	armed_what = what
	armed_ref = ref
	armed_until = clock + CONFIRM_TIME
	last_sig = ""
	_update_ui()


func delete_item(ref, whole_stack):
	var item = find_item(ref)
	if item == null:
		return
	var id = item.get("id")
	# checked again here, not only when the button is drawn
	if not is_deletable(id) or is_favorite(ref):
		return
	var count = count_of(item)
	var nm = item_name(id).to_lower()
	if whole_stack and count > 1:
		PlayerData._remove_item(ref, true, true, true)
		PlayerData._send_notification("deleted " + nm + " (x" + str(count) + ")", 1)
	else:
		PlayerData._remove_item(ref)
		PlayerData._send_notification("deleted " + nm, 1)
	target_ref = 0
	last_sig = ""


# Same reward as the game's _open_chest: a cosmetic you don't own yet, otherwise $100.
func open_all_chests():
	var stacks = []
	var total = 0
	for it in PlayerData.inventory:
		if it.get("id") == CHEST_ID and not is_favorite(it.get("ref")):
			var n = count_of(it)
			stacks.append([it["ref"], n])
			total += n
	if total == 0:
		return
	# the game's own switch for silent unlocks: no popup per cosmetic, one summary below instead
	var was_silent = PlayerData.cosmetic_reset_lock
	PlayerData.cosmetic_reset_lock = true
	var got = []
	var cash = 0
	for i in total:
		var cosm = PlayerData._get_unowned_cosmetic()
		if cosm != null:
			PlayerData._unlock_cosmetic(cosm)
			if not PlayerData.new_cosmetics.has(cosm):
				PlayerData.new_cosmetics.append(cosm)
			got.append(cosm)
		else:
			PlayerData.money += 100
			cash += 100
	PlayerData.cosmetic_reset_lock = was_silent
	for s in stacks:
		PlayerData._remove_item(s[0], true, false, true)
	PlayerData.emit_signal("_inventory_refresh")
	PlayerData.emit_signal("_hotbar_refresh")

	var text = "opened " + str(total) + (" chest" if total == 1 else " chests") + ": "
	var parts = []
	if got.size() > 0:
		if got.size() <= 3:
			var names = []
			for c in got:
				names.append(str(Globals.cosmetic_data[c]["file"].name).to_lower())
			parts.append(", ".join(names))
		else:
			parts.append(str(got.size()) + " new cosmetics")
	if cash > 0:
		parts.append("$" + str(cash))
	text += " and ".join(parts)
	PlayerData._send_notification(text)
	last_sig = ""
