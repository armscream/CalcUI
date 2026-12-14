//* == Keyboard and Pointer input ==
//* The events come in one by one, and every one of them is given to the
//* widget it belongs to. The widget that is pressed takes the pointer
//* until the button is let go, and the widget that has the focus takes
//* the keys.

package CalcUI_Core
import "core:math"
HEADER_HEIGHT :: 24

// top_popup_under_pointer gives the open popup under the pointer the first
// claim on a press. A popup is a window over the rest of the UI, so a widget
// that happens to sit under it in the tree or the z order must not take the
// click. Returns the popup and the point in its own coordinate space.
top_popup_under_pointer :: proc(g: ^GUI, global: Vec2) -> (id: Widget_ID, local: Vec2, ok: bool) {
	id = Popup_Top(g)
	if id == INVALID_WIDGET_ID {id = INVALID_WIDGET_ID; return}
	w := Widget_Get(g, id)
	if w == nil || !(.Visible in w.state) {id = INVALID_WIDGET_ID; return}
	rect := widget_global_rect(g, id)
	if !rect_contains(rect, global.x, global.y) {id = INVALID_WIDGET_ID; return}
	if fi := float_index_of(g, id); fi != FLOAT_NONE {
		f := g.floats[fi]
		local = Vec2{global.x - f.pos.x, global.y - f.pos.y}
	} else {
		local = main_window_pos(g, global)
	}
	ok = true
	return
}

hit_test_top :: proc(g: ^GUI, global: Vec2) -> (id: Widget_ID, local: Vec2) {
	if pid, plocal, ok := top_popup_under_pointer(g, global); ok {
		return hit_test(g, pid, plocal), plocal
	}
	for i := len(g.floats) - 1; i >= 0; i -= 1 {
		f := g.floats[i]
		local = Vec2{global.x - f.pos.x, global.y - f.pos.y}
		if !rect_contains(Rect{x = 0, y = 0, w = f.size.x, h = f.size.y}, local.x, local.y) {
			continue
		}
		id = hit_test(g, f.widget, local)
		if id != INVALID_WIDGET_ID { return id, local }
	}
	local = main_window_pos(g, global)
	return hit_test(g, g.root, local), local
}

pointer_chain :: proc(g: ^GUI, global: Vec2) -> (chain: []Widget_ID, local: Vec2) {
	clear(&g.chain_scratch)
	if pid, plocal, ok := top_popup_under_pointer(g, global); ok {
		hits_that_take_the_mouse(g, pid, plocal, &g.chain_scratch)
		if len(g.chain_scratch) > 0 { return g.chain_scratch[:], plocal }
	}
	for i := len(g.floats) - 1; i >= 0; i -= 1 {
		f := g.floats[i]
		local = Vec2{global.x - f.pos.x, global.y - f.pos.y}
		if !rect_contains(Rect{x = 0, y = 0, w = f.size.x, h = f.size.y}, local.x, local.y) {
			continue
		}
		hits_that_take_the_mouse(g, f.widget, local, &g.chain_scratch)
		if len(g.chain_scratch) > 0 { return g.chain_scratch[:], local }
	}
	local = main_window_pos(g, global)
	hits_that_take_the_mouse(g, g.root, local, &g.chain_scratch)
	return g.chain_scratch[:], local
}

chain_target :: proc(chain: []Widget_ID) -> Widget_ID {
	if len(chain) == 0 { return INVALID_WIDGET_ID }
	return chain[0]
}

Event_Handled :: proc(g: ^GUI) {
	if g == nil { return }
	g.event_handled = true
}

Event_Is_Handled :: proc(g: ^GUI) -> bool {
	if g == nil { return false }
	return g.event_handled
}

Handle_Events :: proc(g: ^GUI) {
	events := g.events
	g.events = [dynamic]Event{}
	defer delete(events)
	if len(events) > 0 {g.frame_requested = true}
	old_hot := g.hot
	old_active := g.active
	old_focused := g.focused
	g.lmb_pressed = false
	g.lmb_released = false
	defer widget_states_sync(g, old_hot, old_active, old_focused, g.hot, g.active, g.focused)
	for ev in events {
		#partial switch e in ev {
		case Mouse_Move_Event:
			handle_mouse_move(g, e)
		case Mouse_Down_Event:
			handle_mouse_down(g, e)
		case Mouse_Up_Event:
			handle_mouse_up(g, e)
		case Wheel_Event:
			handle_wheel(g, e)
		case Key_Down_Event:
			handle_key_down(g, e)
		case Key_Up_Event:
			g.mods = e.mods
		case Text_Input_Event:
			fire_text(g, g.focused, e.text)
			delete(e.text)
		case Ime_Editing_Event:
			text_input_ime_editing(g, e.text, e.start, e.length)
			delete(e.text)
		case Resized_Event:
			g.viewport = Rect{x = 0, y = 0, w = e.size.x, h = e.size.y}
			invalidate_all(g, Dirty_Flags{.Arrange, .Hit})
			if g.backend.resize != nil {
				g.backend.resize(
					g.backend.ctx,
					i32(e.size.x * g.scale),
					i32(e.size.y * g.scale),
				)
			}
		case Quit_Event:
			g.quit_requested = true
		case Exposed_Event:
			draw_invalidate(g)
			Backend_Invalidate(g.backend)
		}
	}
}

handle_mouse_move :: proc(g: ^GUI, e: Mouse_Move_Event) {
	g.pointer = e.pos
	g.global_pointer = e.global
	g.pointer_known = true
	draw_invalidate(g)

	if g.resize.active {
		resize_update(g, e.global)
	} else if g.drag.armed {
		drag_update(g, e.global)
	} else if g.slider_active != INVALID_WIDGET_ID {
		slider_move_to(g, g.slider_active, e.pos)
	}

	chain, _ := pointer_chain(g, e.global)
	g.hot = chain_target(chain)

	if g.active != INVALID_WIDGET_ID {
		fire_pointer(g, g.active, Pointer_Event {
			kind = .Move,
			pos = e.pos,
			global = e.global,
		})
		return
	}
	fire_pointer_chain(g, chain, Pointer_Event {
		kind = .Move,
		pos = e.pos,
		global = e.global,
	})
}

handle_mouse_down :: proc(g: ^GUI, e: Mouse_Down_Event) {
	g.pointer = e.pos
	g.global_pointer = e.global
	g.pointer_known = true

	//* A click outside the menu that is open closes it, and the click
	//* goes to the widget under it. The place of the click is the place
	//* on the screen, so a click in a floating panel is judged against
	//* the window it belongs to.
	popup_close_outside(g, e.global)

	chain, local := pointer_chain(g, e.global)
	hot := chain_target(chain)
	g.hot = hot

	if e.button == .Left { focus_clear(g) }

	g.lmb_down = true
	g.lmb_pressed = true

	g.active = INVALID_WIDGET_ID
	if e.button == .Left { g.active = hot }

	fire_pointer_chain(g, chain, Pointer_Event {
		kind = .Down,
		pos = e.pos,
		global = e.global,
		button = e.button,
		clicks = e.clicks,
	})

	if is_slider(Widget_Get(g, hot)) {
		g.slider_active = hot
		slider_move_to(g, hot, e.pos)
		return
	}

	// An open popup owns the press. Tab, resize-grip and drag handling scan
	// the whole tree, so without this a viewport tab or splitter under the
	// popup would steal its click.
	_, _, popup_hit := top_popup_under_pointer(g, e.global)
	if !popup_hit {
		// Only let a tab take the press when the tab strip is actually the thing
		// on top. A dropdown panel over the strip must win the click, the way its
		// z order already wins the draw.
		if host, tab, button := tab_at(g, e.global);
		   tab != INVALID_WIDGET_ID && (hot == host || is_descendant(g, host, hot)) {
			//* A close cross is checked before the tab is activated, so a press on it
			//* never changes the visible tab.
			if tab_widget := Widget_Get(g, tab); tab_widget != nil && tab_widget.tab_closable {
				close := tab_close_rect(button)
				if rect_contains(close, e.pos.x, e.pos.y) {
					tab_request_close(g, host, tab)
					return
				}
			}
			set_active_tab(g, host, tab)
			if !drag_start_tab(g, tab, e.pos, button, e.global) {
				g.active = INVALID_WIDGET_ID
			}
			return
		}
		if id, edges := find_resize_grip(g, e.global); id != INVALID_WIDGET_ID {
			resize_begin(g, id, edges, e.global)
			return
		}
		if drag_start(g, hot, e.pos, e.global) {
			return
		}
	}
	focus_click(g, hot, local, e.clicks)
}

handle_mouse_up :: proc(g: ^GUI, e: Mouse_Up_Event) {
	g.pointer = e.pos
	g.global_pointer = e.global
	g.pointer_known = true
	g.lmb_down = false
	g.lmb_released = true
	g.slider_active = INVALID_WIDGET_ID

	if g.resize.active {
		resize_end(g)
		g.active = INVALID_WIDGET_ID
		return
	}
	if g.drag.active {
		drag_end(g, e.global)
		g.active = INVALID_WIDGET_ID
		return
	}
	if g.drag.armed {
		drag_cancel(g)
	}

	chain, _ := pointer_chain(g, e.global)
	up := chain_target(chain)
	g.hot = up

	if g.active != INVALID_WIDGET_ID {
		fire_pointer(g, g.active, Pointer_Event {
			kind = .Up,
			pos = e.pos,
			global = e.global,
			button = e.button,
		})
	} else {
	fire_pointer_chain(g, chain, Pointer_Event {
		kind = .Up,
			pos = e.pos,
			global = e.global,
			button = e.button,
		})
	}

	if g.active != INVALID_WIDGET_ID && g.active == up {
		fire_click(g, g.active)
	}
	g.active = INVALID_WIDGET_ID
}

handle_wheel :: proc(g: ^GUI, e: Wheel_Event) {
	if !g.pointer_known { return }
	chain, _ := wheel_chain(g, g.global_pointer)
	g.hot = wheel_hot(g, chain)
	fire_pointer_chain(g, chain, Pointer_Event {
		kind = .Wheel,
		pos = g.pointer,
		global = g.global_pointer,
		amount = e.amount,
	})
}

wheel_hot :: proc(g: ^GUI, chain: []Widget_ID) -> Widget_ID {
	for id in chain {
		w := Widget_Get(g, id)
		if w == nil { continue }
		if w.mouse_filter == .Ignore { continue }
		return id
	}
	return INVALID_WIDGET_ID
}

handle_key_down :: proc(g: ^GUI, e: Key_Down_Event) {
	g.mods = e.mods
	g.event_handled = false

	if e.key == .Escape {
		if g.resize.active {
			resize_cancel(g)
			return
		}
		if g.drag.armed {
			drag_cancel(g)
			return
		}
		if popup_close_top(g) { return }
		fire_key(g, g.focused, e)
		if g.event_handled { return }
		g.quit_requested = true
		return
	}

	if e.key == .Tab {
		fire_key(g, g.focused, e)
		if g.event_handled { return }
		next := focus_next(g, g.focused, !(.Shift in e.mods))
		if next != INVALID_WIDGET_ID { focus_set(g, next) }
		return
	}

	if shortcut_fire(g, e.key, e.mods) {
		Event_Handled(g)
		return
	}

	if direction := arrow_direction(e.key); direction >= 0 {
		focused := g.focused
		fire_key(g, focused, e)
		if g.event_handled { return }
		if !uses_arrow_keys(g, focused) {
			next := focus_neighbour(g, focused, direction)
			if next != INVALID_WIDGET_ID { focus_set(g, next) }
		}
		return
	}

	fire_key(g, g.focused, e)
}

fire_pointer_chain :: proc(g: ^GUI, chain: []Widget_ID, e: Pointer_Event) {
	g.event_handled = false
	for id in chain {
		if g.event_handled { return }
		fire_pointer(g, id, e)
	}
}

Widget_Capture_Pointer :: proc(g: ^GUI, id: Widget_ID) -> bool {
	if g == nil { return false }
	w := Widget_Get(g, id)
	if w == nil { return false }
	if !(.Enabled in w.state) { return false }
	g.active = id
	return true
}

Widget_Release_Pointer :: proc(g: ^GUI) {
	if g == nil { return }
	g.active = INVALID_WIDGET_ID
	g.slider_active = INVALID_WIDGET_ID
}

Pointer_Captured :: proc(g: ^GUI) -> Widget_ID {
	if g == nil { return INVALID_WIDGET_ID }
	return g.active
}

fire_click :: proc(g: ^GUI, id: Widget_ID) {
	w := Widget_Get(g, id)
	if w == nil { return }
	if !(.Enabled in w.state) { return }

	pressed: proc(g: ^GUI, id: Widget_ID) = nil
	if w.signals != nil { pressed = w.signals.on_pressed }

	if kind := widget_kind(g, w); kind.click != nil {
		kind.click(g, id, w)
		if pressed != nil { pressed(g, id) }
		return
	}

	#partial switch d in w.data {
	case Button_Data:
		if d.on_click != nil { d.on_click(g, id) }
	}
	if pressed != nil { pressed(g, id) }
}

Widget_Activate :: proc(g: ^GUI, id: Widget_ID) -> bool {
	if g == nil { return false }
	w := Widget_Get(g, id)
	if w == nil { return false }
	if !(.Enabled in w.state) { return false }
	fire_click(g, id)
	return true
}

fire_pointer :: proc(g: ^GUI, id: Widget_ID, e: Pointer_Event) {
	if g == nil || id == INVALID_WIDGET_ID { return }
	w := Widget_Get(g, id)
	if w == nil { return }
	if !(.Enabled in w.state) { return }
	kind := widget_kind(g, w)
	if kind.pointer == nil { return }
	event := e
	event.local = Vec2{e.pos.x - w.rect.x, e.pos.y - w.rect.y}
	kind.pointer(g, id, w, event)
}

item_list_click :: proc(g: ^GUI, id: Widget_ID, w: ^Widget) {
	style := resolved_style(g, w)
	content := content_rect_with(w.rect, style.box.content_margin)
	index := int((g.pointer.y - content.y) / ITEM_LIST_ROW)
	if index < 0 { return }
	item_list_select(g, id, index)
}

tree_click :: proc(g: ^GUI, id: Widget_ID, w: ^Widget) {
	d := tree_data(g, id)
	if d == nil { return }
	content := tree_content(g, w)
	tree_scroll_clamp(d, content.h)

	offset := g.pointer.y - content.y + d.scroll
	if offset < 0 { return }
	index := tree_item_at_row(d, int(offset / f32(TREE_ROW)))
	if index < 0 { return }

	//* Every press on a row selects it, including one on the chevron, so the
	//* selection (and whatever mirrors it) always follows the row the user
	//* clicked. The chevron also folds the node; the hit zone matches the
	//* drawn glyph rather than the whole gutter.
	tree_select_item(g, id, index)
	if tree_item_has_children(d, index) {
		axis := content.x + f32(TREE_PADDING) + f32(d.items[index].depth) * f32(TREE_INDENT)
		if g.pointer.x >= axis && g.pointer.x <= axis + 12 {
			d.items[index].expanded = !d.items[index].expanded
			tree_scroll_clamp(d, content.h)
			invalidate(g, id, Dirty_Flags{.Visual})
		}
	}
}

is_slider :: proc(w: ^Widget) -> bool {
	if w == nil { return false }
	#partial switch d in w.data {
	case Slider_Data:
		return true
	}
	return false
}

slider_move_to :: proc(g: ^GUI, id: Widget_ID, p: Vec2) {
	w := Widget_Get(g, id)
	if w == nil { return }
	style := resolved_style(g, w)
	content := content_rect_with(w.rect, style.box.content_margin)
	vertical := w.type == .VSlider
	track := slider_track(content, vertical)
	#partial switch d in w.data {
	case Slider_Data:
		span := d.max - d.min
		if span <= 0 { return }
		factor := f32(0)
		if vertical {
			if track.h <= 0 { return }
			factor = 1 - (p.y - track.y) / track.h
		} else {
			if track.w <= 0 { return }
			factor = (p.x - track.x) / track.w
		}
		slider_set_value(g, id, d.min + clamp(factor, 0, 1) * span)
	}
}

arrow_direction :: proc(key: Key) -> int {
	#partial switch key {
	case .Left:  return 0
	case .Up:    return 1
	case .Right: return 2
	case .Down:  return 3
	}
	return -1
}

uses_arrow_keys :: proc(g: ^GUI, id: Widget_ID) -> bool {
	w := Widget_Get(g, id)
	if w == nil { return false }
	if kind := widget_kind(g, w); kind.uses_arrow_keys { return true }
	#partial switch d in w.data {
	case Text_Box_Data:
		return true
	}
	return false
}

header_rect :: proc(w: ^Widget) -> Rect {
	return Rect{x = w.rect.x, y = w.rect.y, w = w.rect.w, h = HEADER_HEIGHT}
}

drag_start :: proc(g: ^GUI, id: Widget_ID, p: Vec2, global: Vec2) -> bool {
	w := Widget_Get(g, id)
	if w == nil { return false }
	if !w.draggable { return false }
	if is_tab_child(g, id) { return false }
	if !rect_contains(header_rect(w), p.x, p.y) { return false }
	return begin_drag(g, id, p, Vec2{p.x - w.rect.x, p.y - w.rect.y}, global)
}

drag_start_tab :: proc(g: ^GUI, tab: Widget_ID, p: Vec2, button: Rect, global: Vec2) -> bool {
	w := Widget_Get(g, tab)
	if w == nil { return false }
	if !w.draggable { return false }
	if !begin_drag(g, tab, p, Vec2{p.x - button.x, p.y - button.y}, global) { return false }
	if g.drag.size.x <= 0 || g.drag.size.y <= 0 {
		if host := Widget_Get(g, w.parent); host != nil {
			g.drag.size = Vec2{host.rect.w, max(host.rect.h - TAB_BAR_HEIGHT, 0)}
		}
	}
	return true
}

begin_drag :: proc(g: ^GUI, id: Widget_ID, p: Vec2, grab: Vec2, global: Vec2) -> bool {
	w := Widget_Get(g, id)
	if w == nil { return false }

	g.drag.armed = true
	g.drag.active = false
	g.drag.origin = global
	g.drag.widget = id
	g.drag.pos = global
	g.drag.grab = grab
	g.drag.ghost = w.rect
	g.drag.size = Vec2{w.rect.w, w.rect.h}
	g.drag.slot = w.rect
	g.drag.target = INVALID_WIDGET_ID
	g.drag.tab_host = INVALID_WIDGET_ID
	g.drag.zone = .None
	g.drag.zone_allowed = {true, true, true, true, true}
	g.drag.kind = .None
	g.drag.swap = false
	g.drag.float_index = float_of(g, id)
	g.drag.plan = Dock_Plan{}
	draw_invalidate(g)
	return true
}

drag_update :: proc(g: ^GUI, global: Vec2) {
	if !g.drag.armed { return }
	g.drag.pos = global

	if !g.drag.active {
		dx := global.x - g.drag.origin.x
		dy := global.y - g.drag.origin.y
		if dx * dx + dy * dy < DRAG_THRESHOLD * DRAG_THRESHOLD { return }
		g.drag.active = true
		//* Starting a drag brings the float to the top of the window stack.
		if g.drag.float_index >= 0 {
			g.floats[g.drag.float_index].raise = true
		}
		invalidate(g, g.drag.widget, Dirty_Flags{.Arrange, .Hit})
	}

	local := main_window_pos(g, global)

	if g.drag.float_index >= 0 {
		f := &g.floats[g.drag.float_index]
		f.pos = Vec2{global.x - g.drag.grab.x, global.y - g.drag.grab.y}
	} else {
		g.drag.ghost = Rect{
			x = local.x - g.drag.grab.x,
			y = local.y - g.drag.grab.y,
			w = g.drag.size.x,
			h = g.drag.size.y,
		}
	}

	drag_refresh(g, global)
}

drag_refresh :: proc(g: ^GUI, global: Vec2) {
	local := main_window_pos(g, global)
	g.drag.target = find_drop_target(g, g.drag.widget, local)
	g.drag.tab_host = find_tab_host(g, g.drag.widget, local)

	container := g.drag.target
	zone := Dock_Zone.None
	allowed := [DOCK_ZONE_SLOTS]bool{}
	if container != INVALID_WIDGET_ID {
		center_ok := g.drag.tab_host != INVALID_WIDGET_ID
		allowed = dock_zones_allowed(g, g.drag.widget, container, center_ok, local)
		zone = dock_zone_for_allowed(g, container, local, allowed)
	}
	if zone == .Center {
		if g.drag.tab_host != INVALID_WIDGET_ID {
			container = g.drag.tab_host
		} else {
			zone = .None
		}
	}

	g.drag.zone_allowed = allowed
	g.drag.zone = zone
	g.drag.swap = .Ctrl in g.mods
	g.drag.plan = dock_plan(g, g.drag.widget, container, zone, g.drag.swap, local)
	g.drag.kind = g.drag.plan.kind
	draw_invalidate(g)
}

drag_end :: proc(g: ^GUI, global: Vec2) {
	if g.drag.active {
		drag_refresh(g, global)

		if g.drag.plan.kind != .None {
			if g.drag.float_index >= 0 {
				unfloat_panel(g, g.drag.float_index)
				g.drag.float_index = FLOAT_NONE
			}
			dock_apply(g, g.drag.widget, g.drag.plan)
		} else {
			//* A drop that has no dock plan is a tear-out: the panel becomes a
			//* float where it was released. This covers the viewport and any
			//* area that is not a split or tab host.
			if g.drag.float_index < 0 {
				pos := Vec2{global.x - g.drag.grab.x, global.y - g.drag.grab.y}
				Make_Float_Panel(g, g.drag.widget, pos, g.drag.size)
			}
		}
		delta := Vec2{global.x - g.drag.origin.x, global.y - g.drag.origin.y}
		signal_dragged(g, g.drag.widget, delta)
	}
	drag_cancel(g)
}

drag_cancel :: proc(g: ^GUI) {
	if g.drag.widget != INVALID_WIDGET_ID {
		invalidate(g, g.drag.widget, Dirty_Flags{.Arrange, .Hit})
	}
	g.drag = drag_state_none()
	draw_invalidate(g)
}

drag_state_none :: proc() -> Drag_State {
	return Drag_State{float_index = FLOAT_NONE}
}

is_descendant :: proc(g: ^GUI, ancestor, node: Widget_ID) -> bool {
	w := Widget_Get(g, node)
	for w != nil {
		if w.parent == ancestor { return true }
		if w.parent == INVALID_WIDGET_ID { return false }
		w = Widget_Get(g, w.parent)
	}
	return false
}

ITEM_LIST_ROW :: 22

//* Selects an item and emits the item-selected signal.
item_list_select :: proc(g: ^GUI, id: Widget_ID, index: int) {
	w := Widget_Get(g, id)
	if w == nil {return}
	#partial switch &d in w.data {
	case Item_List_Data:
		if index < 0 || index >= len(d.items) {return}
		for &item in d.items {item.selected = false}
		d.items[index].selected = true
		d.selected = index
	}
	invalidate(g, id, Dirty_Flags{.Visual})
	signal_item_selected(g, id, index)
}

TREE_ROW     :: 20

TREE_INDENT  :: 16

//* Horizontal padding between a row's left edge and its chevron gutter.
TREE_PADDING :: 4

tree_data :: proc(g: ^GUI, id: Widget_ID) -> ^Tree_Data {
	w := Widget_Get(g, id)
	if w == nil {return nil}
	#partial switch &d in w.data {
	case Tree_Data:
		return &d
	}
	return nil
}

tree_content :: proc(g: ^GUI, w: ^Widget) -> Rect {
	style := resolved_style(g, w)
	return content_rect_with(w.rect, style.box.content_margin)
}

tree_content_height :: proc(d: ^Tree_Data) -> f32 {
	if d == nil {return 0}
	return f32(tree_visible_row_count(d)) * f32(TREE_ROW)
}

//* Returns true when the item at `index` has at least one child. Items are a
//* pre-order flattening, so a child is the very next entry at a greater depth.
tree_item_has_children :: proc(d: ^Tree_Data, index: int) -> bool {
	if d == nil || index < 0 || index + 1 >= len(d.items) {return false}
	return d.items[index + 1].depth > d.items[index].depth
}

//* Returns the index of the item drawn at visible row `row`, or -1. Rows
//* hidden by a collapsed ancestor are skipped.
tree_item_at_row :: proc(d: ^Tree_Data, row: int) -> int {
	if d == nil || row < 0 {return -1}
	hidden_depth := -1
	visible := 0
	for item, i in d.items {
		if hidden_depth >= 0 && item.depth > hidden_depth {continue}
		hidden_depth = -1
		if visible == row {return i}
		visible += 1
		if tree_item_has_children(d, i) && !item.expanded {hidden_depth = item.depth}
	}
	return -1
}

//* Returns the visible row an item is drawn at, or -1 when an ancestor hides
//* it.
tree_row_of_item :: proc(d: ^Tree_Data, index: int) -> int {
	if d == nil || index < 0 || index >= len(d.items) {return -1}
	hidden_depth := -1
	visible := 0
	for item, i in d.items {
		if hidden_depth >= 0 && item.depth > hidden_depth {continue}
		hidden_depth = -1
		if i == index {return visible}
		visible += 1
		if tree_item_has_children(d, i) && !item.expanded {hidden_depth = item.depth}
	}
	return -1
}

//* Counts the rows the draw pass emits: the tree minus everything under a
//* collapsed node.
tree_visible_row_count :: proc(d: ^Tree_Data) -> int {
	if d == nil {return 0}
	count := 0
	hidden_depth := -1
	for item, i in d.items {
		if hidden_depth >= 0 && item.depth > hidden_depth {continue}
		hidden_depth = -1
		count += 1
		if tree_item_has_children(d, i) && !item.expanded {hidden_depth = item.depth}
	}
	return count
}

tree_scroll_clamp :: proc(d: ^Tree_Data, viewport: f32) {
	if d == nil {return}
	scroll_clamp(&d.scroll, tree_content_height(d), viewport)
}

tree_scroll_to_item :: proc(d: ^Tree_Data, index: int, viewport: f32) {
	if d == nil {return}
	if index < 0 {return}
	row := tree_row_of_item(d, index)
	if row < 0 {return}
	top := f32(row) * f32(TREE_ROW)
	bottom := top + f32(TREE_ROW)
	if top < d.scroll {
		d.scroll = top
	} else if bottom > d.scroll + viewport {
		d.scroll = bottom - viewport
	}
	tree_scroll_clamp(d, viewport)
}

tree_select_item :: proc(g: ^GUI, id: Widget_ID, index: int) {
	w := Widget_Get(g, id)
	if w == nil {return}
	#partial switch &d in w.data {
	case Tree_Data:
		//* A negative index clears the selection; the facade documents -1 that
		//* way so a view can mirror an external selection being dropped.
		if index < -1 || index >= len(d.items) {return}
		for &item in d.items {item.selected = false}
		d.selected = index
		if index >= 0 {
			d.items[index].selected = true
			content := tree_content(g, w)
			tree_scroll_to_item(&d, index, content.h)
		}
	}
	invalidate(g, id, Dirty_Flags{.Visual})
	if index >= 0 do signal_item_selected(g, id, index)
}

//* Clamps the value, snaps it to the configured step and emits value-changed.
slider_set_value :: proc(g: ^GUI, id: Widget_ID, new_value: f32) {
	w := Widget_Get(g, id)
	if w == nil {return}
	value := new_value

	#partial switch &d in w.data {
	case Slider_Data:
		value = clamp(value, d.min, d.max)
		if d.step > 0 {
			value = clamp(d.min + math.round((value - d.min) / d.step) * d.step, d.min, d.max)
		}
		if d.value == value {return}
		d.value = value
	}
	signal_value_changed(g, id, value)
	invalidate(g, id, Dirty_Flags{.Visual})
}

color_picker_data :: proc(g: ^GUI, id: Widget_ID) -> ^Color_Picker_Data {
	w := Widget_Get(g, id)
	if w == nil { return nil }
	#partial switch &d in w.data {
	case Color_Picker_Data:
		return &d
	}
	return nil
}

color_picker_end_edit :: proc(g: ^GUI, id: Widget_ID) {
	d := color_picker_data(g, id)
	if d == nil || !d.editing { return }
	d.editing = false
	d.caret = 0
	d.sel_start = 0
	d.sel_end = 0
	d.selection = Text_Selection{}
	invalidate(g, id, Dirty_Flags{.Visual})
}


//* The events the window layer hands to the GUI: the pointer, the keys, the
//* text that was typed and the size of the window.
//* A position is given twice: once in the window of the GUI and once on the
//* screen.
Mouse_Button :: enum { Left, Middle, Right }

//* Ordered so letters and digits can be mapped arithmetically from the
//* platform's key codes.
Key :: enum {
	None,
	A, B, C, D, E, F, G, H, I, J, K, L, M,
	N, O, P, Q, R, S, T, U, V, W, X, Y, Z,
	Digit0, Digit1, Digit2, Digit3, Digit4,
	Digit5, Digit6, Digit7, Digit8, Digit9,
	Space, Enter, Escape, Tab, Backspace, Delete, Insert,
		Left, Right, Up, Down, Home, End,
		Page_Up, Page_Down,
		F1, F2, F3, F4, F5, F6, F7, F8, F9, F10, F11, F12,
	}

Mod :: enum { Shift, Ctrl, Alt }
Mods :: bit_set[Mod]

Mouse_Down_Event :: struct {
	pos:    Vec2,
	global: Vec2,
	button: Mouse_Button,
	clicks: int, // 1 for a single click, 2 for a double click
}

Mouse_Up_Event :: struct {
	pos:    Vec2,
	global: Vec2,
	button: Mouse_Button,
}

Mouse_Move_Event :: struct {
	pos:    Vec2,
	global: Vec2,
}

Wheel_Event :: struct {
	amount: f32,
}

Key_Down_Event :: struct {
	key:    Key,
	mods:   Mods,
	repeat: bool,
}

Key_Up_Event :: struct {
	key:  Key,
	mods: Mods,
}

//* A character was typed. The producer allocates `text` with the heap
//* allocator; the core frees it once it has been handled.
Text_Input_Event :: struct {
	text: string,
}

//* An IME composition in progress. The text is the pre-edit string.
Ime_Editing_Event :: struct {
	text:  string,
	start: int,
	length: int,
}

Resized_Event :: struct {
	size: Vec2,
}

//* The window was uncovered or restored and has to be painted again.
Exposed_Event :: struct {}

Quit_Event :: struct {}

Event :: union {
	Mouse_Down_Event,
	Mouse_Up_Event,
	Mouse_Move_Event,
	Wheel_Event,
	Key_Down_Event,
	Key_Up_Event,
	Text_Input_Event,
	Ime_Editing_Event,
	Resized_Event,
	Exposed_Event,
	Quit_Event,
}

Shortcut :: struct {
	key:    Key,
	mods:   Mods,
//* Whether the command is done even when a widget that takes text has the keyboard.
	always: bool,
}

Command :: struct {
	name:     string,
	shortcut: Shortcut,
	action:   proc(g: ^GUI, id: Widget_ID),
	enabled:  bool,
}

Commands :: struct {
	list: [dynamic]Command,
}

//* Adds a command to the program and gives back its number.
Command_Add :: proc(
	g: ^GUI,
	name: string,
	shortcut: Shortcut,
	action: proc(g: ^GUI, id: Widget_ID),
) -> int {
	command := Command {
		name     = name,
		shortcut = shortcut,
		action   = action,
		enabled  = true,
	}
	append(&g.commands.list, command)
	return len(g.commands.list) - 1
}

Command_Set_Enabled :: proc(g: ^GUI, index: int, enabled: bool) {
	if index < 0 || index >= len(g.commands.list) {return}
	g.commands.list[index].enabled = enabled
}

// returns -1 when there is no command with that name.
Command_Find :: proc(g: ^GUI, name: string) -> int {
	for command, i in g.commands.list {
		if command.name == name {return i}
	}
	return -1
}

//* True when the key and the modifiers are the shortcut of a command.
shortcut_matches :: proc(shortcut: Shortcut, key: Key, mods: Mods) -> bool {
	if shortcut.key != key {return false}
	if (mods & shortcut.mods) != shortcut.mods {return false}
	if (mods & ~shortcut.mods) != (Mods{}) {return false}
	return true
}

//* The command of a key, if there is one. A command that is turned off
//* is passed over.
command_for_key :: proc(g: ^GUI, key: Key, mods: Mods, has_text: bool) -> int {
	for command, i in g.commands.list {
		if !command.enabled {continue}
		if !shortcut_matches(command.shortcut, key, mods) {continue}
		if has_text && !command.shortcut.always {continue}
		return i
	}
	return -1
}

//* Executes the key command, if valid; returns result.
shortcut_fire :: proc(g: ^GUI, key: Key, mods: Mods) -> bool {
	has_text := widget_takes_text(g, g.focused)
	index := command_for_key(g, key, mods, has_text)
	if index < 0 {return false}
	command := g.commands.list[index]
	if command.action != nil {command.action(g, g.focused)}
	return true
}

//* Whether the widget takes the text that is typed: a field of text, a
//* search field, a chat field, a field of numbers or the palette. A
//* colour picker takes the text of its code while that code is being
//* typed.
widget_takes_text :: proc(g: ^GUI, id: Widget_ID) -> bool {
	w := Widget_Get(g, id)
	if w == nil { return false }
	#partial switch d in w.data {
	case Text_Box_Data, Rich_Text_Editor_Data, Search_Field_Data,
		Chat_Input_Data, Number_Input_Data, Command_Palette_Data:
		return true
	case Color_Picker_Data:
		return d.editing
	}
	return false
}
