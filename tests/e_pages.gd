extends SceneTree
# Headless test of the page fix. The inventory screen's paging code is the game's own (stubs/inventory_pages.gd, made by
# make_stubs.sh from the decompiled inventory.gd); the slots are stand-ins.

var fails = 0
var PD
var GL
var mod
var inv
var hud
var player

class PSlot extends Button:
	signal _right_click
	var saved_ref = 0
	var slot = 0
	func _setup_item(ref):
		saved_ref = ref

class PlayerStub extends Node:
	var hud = null
	var busy = false

func make_slot():
	return PSlot.new()

func check(cond, msg):
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		fails += 1

func res(category, hidden):
	var r = load("res://stubs/item_resource.gd").new()
	r.item_name = "x"
	r.category = category
	r.item_is_hidden = hidden
	return r

func add(id, ref):
	PD.inventory.append({"id": id, "size": 1.0, "ref": ref, "quality": 0, "tags": []})

func make_screen():
	var h = Control.new()
	var main = Control.new(); main.name = "main"; h.add_child(main)
	var menu = Control.new(); menu.name = "menu"; main.add_child(menu)
	var tabs = Control.new(); tabs.name = "tabs"; menu.add_child(tabs)
	inv = load("res://stubs/inventory_pages.gd").new()
	inv.name = "inventory"
	tabs.add_child(inv)
	var pnl = Panel.new(); pnl.name = "Panel"; inv.add_child(pnl)
	var items = GridContainer.new(); items.name = "items"; pnl.add_child(items)
	var box = HBoxContainer.new(); box.name = "HBoxContainer"; pnl.add_child(box)
	var prev = Button.new(); prev.name = "prev_page"; box.add_child(prev)
	var lab = Label.new(); lab.name = "Label"; box.add_child(lab)
	var nxt = Button.new(); nxt.name = "next_page"; box.add_child(nxt)
	inv.item_grid = items
	inv.prev_page = prev
	inv.next_page = nxt
	inv.slot_maker = funcref(self, "make_slot")
	prev.connect("pressed", inv, "_prev_page")
	nxt.connect("pressed", inv, "_next_page")
	var p3 = Panel.new(); p3.name = "Panel3"; inv.add_child(p3)
	var hdr = RichTextLabel.new(); hdr.name = "header"; p3.add_child(hdr)
	return h

func refs():
	var out = []
	for c in inv.item_grid.get_children():
		if not c.is_queued_for_deletion():
			out.append(c.saved_ref)
	return out

func label():
	return inv.get_node("Panel/HBoxContainer/Label").text

func frames(n = 3):
	for i in range(n):
		yield(self, "idle_frame")

func _initialize():
	var d = Directory.new()
	d.remove("user://InventoryManager.log")
	call_deferred("run")

func run():
	PD = root.get_node("PlayerData")
	GL = root.get_node("Globals")
	GL.item_data = {
		"shown": {"file": res("tool", false)},
		"ghost": {"file": res("tool", true)},     # hidden by the game's own rule (item_is_hidden)
		"fishy": {"file": res("fish", false)},
		"ghostfish": {"file": res("fish", true)},
	}
	player = PlayerStub.new()
	player.add_to_group("controlled_player")
	root.add_child(player)
	hud = make_screen()
	player.hud = hud
	root.add_child(hud)

	# the layout from the screenshots: 40 shown entries among 74, so the game counts 4 pages, page 2 draws 16 items and
	# pages 3 and 4 repeat the last few of those
	print("== the problem, with the game's own paging code alone")
	var shown_refs = []
	var n = 0
	var plan = []
	for i in range(24): plan.append("shown")
	for i in range(12): plan.append("shown")
	for i in range(12): plan.append("ghost")
	for i in range(22): plan.append("ghost")
	for i in range(2): plan.append("shown")
	for i in range(2): plan.append("shown")
	for id in plan:
		n += 1
		add(id, 1000 + n)
		if id == "shown":
			shown_refs.append(1000 + n)
	check(PD.inventory.size() == 74 and shown_refs.size() == 40, "74 entries, 40 of them shown: %d / %d" % [PD.inventory.size(), shown_refs.size()])
	var pages_before = []
	inv._refresh(0)
	check(label() == "1 / 4", "the game says 4 pages: " + label())
	for p in range(4):
		inv._refresh(p)
		pages_before.append(refs())
	check(pages_before[1].size() == 16, "page 2 draws 16 items: %d" % pages_before[1].size())
	var overlap = 0
	for r in pages_before[2]:
		if pages_before[1].has(r):
			overlap += 1
	check(overlap == pages_before[2].size() and pages_before[2].size() < 24, "page 3 only repeats items from page 2 (%d of %d)" % [overlap, pages_before[2].size()])
	check(pages_before[3].size() == 2, "page 4 draws 2 items already seen")

	print("== with the mod: two pages, nothing repeated")
	mod = load("res://mods/InventoryManager/main.gd").new()
	mod.slot_factory = funcref(self, "make_slot")
	root.add_child(mod)
	yield(create_timer(0.4), "timeout")   # the mod looks for the screen every 0.1 s
	inv._refresh(0)
	yield(frames(), "completed")
	var told = []
	for note in PD.notifications:
		if str(note[0]).find("hidden inventory entries") != -1:
			told.append(note[0])
	check(told.size() == 1 and str(told[0]).find("ghost x34") != -1, "one pop-up names the hidden entries: " + str(told))
	var lf = File.new()
	var logged = ""
	if lf.open(mod.LOG_FILE, File.READ) == OK:
		logged = lf.get_as_text()
		lf.close()
	check(logged.find("ghost x34") != -1 and logged.find("[InventoryManager 1.2.2]") != -1, "the same is written to the mod's log file: " + logged.strip_edges())
	check(label() == "1 / 2", "label says 1 / 2: " + label())
	check(refs() == shown_refs.slice(0, 23), "page 1 shows the first 24 shown items in order")
	check(inv.prev_page.disabled and not inv.next_page.disabled, "previous disabled, next enabled")
	inv.next_page.emit_signal("pressed")
	yield(frames(), "completed")
	check(label() == "2 / 2", "after Next: 2 / 2: " + label())
	check(refs() == shown_refs.slice(24, 39), "page 2 shows exactly the other 16 items: %d" % refs().size())
	check(not inv.prev_page.disabled and inv.next_page.disabled, "on the last page Next is disabled")
	inv._next_page()   # the keyboard shortcut calls it even when the button is disabled
	yield(frames(), "completed")
	check(label() == "2 / 2" and refs() == shown_refs.slice(24, 39), "pressing Next again stays on page 2")
	inv.prev_page.emit_signal("pressed")
	yield(frames(), "completed")
	check(label() == "1 / 2" and refs() == shown_refs.slice(0, 23), "Previous goes back to page 1")
	var seen = {}
	var dup = 0
	for p in range(2):
		inv._refresh(p)
		yield(frames(), "completed")
		for r in refs():
			if seen.has(r):
				dup += 1
			seen[r] = true
	check(dup == 0 and seen.size() == 40, "walking the pages shows each of the 40 items once")
	check(refs().size() > 0 and inv.item_grid.get_child(0).slot == PD.inventory.find(PD.inventory[inv.item_grid.get_child(0).slot]), "slots point into the real inventory")

	print("== items change while open")
	inv._refresh(1)
	yield(frames(), "completed")
	for i in range(14):   # remove 14 of the shown items on page 2: 2 left
		for e in PD.inventory:
			if e["ref"] == shown_refs[39 - i]:
				PD.inventory.erase(e)
				break
	inv._refresh()
	yield(frames(), "completed")
	check(label() == "2 / 2" and refs().size() == 2, "page 2 now has 2 items: %s %d" % [label(), refs().size()])
	for e in PD.inventory.duplicate():
		if e["ref"] in shown_refs.slice(24, 37):
			PD.inventory.erase(e)
	inv._refresh()
	yield(frames(), "completed")
	check(label() == "1 / 1" and refs().size() == 24 and inv.page == 0, "a page that no longer exists is left: " + label())

	print("== no hidden entries: the game's own pages are left alone")
	PD.inventory.clear()
	for i in range(30):
		add("shown", 5000 + i)
	inv._refresh(0)
	yield(frames(), "completed")
	var before = []
	for c in inv.item_grid.get_children():
		before.append(c.get_instance_id())
	yield(frames(5), "completed")
	var after = []
	for c in inv.item_grid.get_children():
		after.append(c.get_instance_id())
	check(label() == "1 / 2" and before == after and before.size() == 24, "same slots, same label")

	print("== only hidden entries")
	PD.inventory.clear()
	for i in range(30):
		add("ghost", 6000 + i)
	inv._refresh(0)
	yield(frames(), "completed")
	check(refs().size() == 0 and label() == "1 / 1" and inv.next_page.disabled, "empty tab shows one empty page: " + label())

	print("== hidden entries in another tab do not matter")
	PD.inventory.clear()
	for i in range(30):
		add("shown", 7000 + i)
	for i in range(40):
		add("ghostfish", 7100 + i)
	inv._refresh(0)
	yield(frames(), "completed")
	var b2 = []
	for c in inv.item_grid.get_children():
		b2.append(c.get_instance_id())
	yield(frames(4), "completed")
	var a2 = []
	for c in inv.item_grid.get_children():
		a2.append(c.get_instance_id())
	check(b2 == a2 and label() == "1 / 2", "the tools tab is untouched")
	inv.tab_type = "fish"
	inv._refresh(0)
	yield(frames(), "completed")
	check(refs().size() == 0 and label() == "1 / 1", "the fish tab (only hidden fish) is fixed: " + label())

	print("FAILURES: ", fails)
	quit()
