//* Docking, in the style of Dear ImGui.
//* A drop is planned before it is applied, and the plan holds the exact
//* rects the drop would produce, so the preview shows the result and not
//* a guess.

package CalcUI_Core
//* == drop types ==
//*   - Split: the container becomes a split and the panel is one of its
//*     slices. The container keeps its own type and contents, so
//*     nothing inside it changes shape.
//*   - Tabs: the panel becomes a tab of the container. The tab strip is
//*     drawn, so the panel that was already there stays reachable.
//*   - Swap: the panel and the container exchange their slots.

//* The height of a tab strip, in pixels.
TAB_BAR_HEIGHT :: 24
//* The padding around the text of a tab, in pixels.
TAB_PADDING :: 10
//* The size of the close cross drawn in a closable tab, in pixels.
TAB_CLOSE_SIZE :: 12
//* How far from the edge of a container a drop still counts as "on that
//* edge", as a fraction of the container's smaller side.
DOCK_EDGE_FRACTION :: 0.25
//* The smallest edge band, in pixels.
DOCK_EDGE_MIN :: 24
//* The most of the smaller side an edge band may take, so the two bands
//* can never eat the middle: a narrow panel keeps a reachable centre (tab)
//* zone instead of the edges meeting in the middle.
DOCK_EDGE_MAX_FRACTION :: 0.4
//* How far the pointer has to travel, in pixels, before a press on a
//* title bar becomes a drag.
DRAG_THRESHOLD :: 4

//* == Helpers ==

split_direction :: proc(w: ^Widget) -> Split_Direction {
	#partial switch d in w.data {
	case Split_Data:
		return d.direction
	}
	return .Horizontal
}

//* The tab of a tab host that is showing. A tab container keeps its
//* own tab, so it is asked as well.
tabs_active :: proc(w: ^Widget) -> int {
	#partial switch d in w.data {
	case Tabs_Data:
		return d.active
	case Tab_Container_Data:
		return d.active
	}
	return 0
}

is_tab_child :: proc(g: ^GUI, id: Widget_ID) -> bool {
	w := Widget_Get(g, id)
	if w == nil || w.parent == INVALID_WIDGET_ID { return false }
	p := Widget_Get(g, w.parent)
	return p != nil && (p.type == .Tabs || p.type == .TabContainer)
}

//* True when the widget is a tab of a dock tab host. A tab is not a
//* container of its own: a drop on a tab is a drop on the host that
//* holds it. Without this the panel would be put in a new host inside
//* the old one, and the tab would be in two strips at once.
is_tab_of_host :: proc(g: ^GUI, id: Widget_ID) -> bool {
	w := Widget_Get(g, id)
	if w == nil || w.parent == INVALID_WIDGET_ID { return false }
	p := Widget_Get(g, w.parent)
	return p != nil && (p.type == .Tabs || p.type == .TabContainer)
}

//* True when the widget is a tab that is not showing. A hidden tab
//* keeps no geometry, so it is neither drawn nor hit.
is_hidden_tab :: proc(g: ^GUI, id: Widget_ID) -> bool {
	w := Widget_Get(g, id)
	if w == nil || w.parent == INVALID_WIDGET_ID { return false }
	p := Widget_Get(g, w.parent)
	if p == nil || (p.type != .Tabs && p.type != .TabContainer) { return false }
	active := tabs_active(p)
	index := 0
	child := p.first_child
	for child != INVALID_WIDGET_ID {
		c := Widget_Get(g, child)
		if c == nil { break }
		if child == id { return index != active }
		index += 1
		child = c.next_sibling
	}
	return false
}

tab_bar_rect :: proc(w: ^Widget) -> Rect {
	return Rect{x = w.rect.x, y = w.rect.y, w = w.rect.w, h = TAB_BAR_HEIGHT}
}

tabs_content_rect :: proc(w: ^Widget) -> Rect {
	r := w.rect
	r.y += TAB_BAR_HEIGHT
	r.h -= TAB_BAR_HEIGHT
	if r.h < 0 { r.h = 0 }
	return r
}

tab_button_width :: proc(g: ^GUI, w: ^Widget) -> f32 {
	label := w.name
	if label == "" { label = "Tab" }
	size := Font_Measure(g, Font_Of(g, w), label)
	extra := f32(0)
	if w.tab_closable { extra = TAB_CLOSE_SIZE + 2 }
	return size.x + TAB_PADDING * 2 + extra
}

//* The room of the close cross of a tab button. It is the right end of the
//* button, so the same rect draws the cross and takes its click.
tab_close_rect :: proc(button: Rect) -> Rect {
	return Rect {
		x = button.x + button.w - TAB_CLOSE_SIZE - 4,
		y = button.y + (button.h - TAB_CLOSE_SIZE) * 0.5,
		w = TAB_CLOSE_SIZE,
		h = TAB_CLOSE_SIZE,
	}
}

//* tab_set_closable gives a tab child a close cross. A container reports the
//* press through `tab_container_take_close`; it never removes the tab itself.
tab_set_closable :: proc(g: ^GUI, id: Widget_ID, closable: bool) {
	w := Widget_Get(g, id)
	if w == nil { return }
	if w.tab_closable == closable { return }
	w.tab_closable = closable
	invalidate(g, id, Dirty_Flags{.Measure, .Arrange, .Visual, .Hit})
}

//* tab_request_close records a close press on one tab of a host. The owner
//* takes it with `tab_container_take_close`.
tab_request_close :: proc(g: ^GUI, host, tab: Widget_ID) {
	host_widget := Widget_Get(g, host)
	if host_widget == nil { return }
	index := 0
	child := host_widget.first_child
	for child != INVALID_WIDGET_ID {
		if child == tab { break }
		c := Widget_Get(g, child)
		if c == nil { return }
		index += 1
		child = c.next_sibling
	}
	#partial switch &d in host_widget.data {
	case Tab_Container_Data:
		d.close_requested = index
	}
	invalidate(g, host, Dirty_Flags{.Visual})
}

//* tab_container_take_close returns the index of the tab whose close cross was
//* pressed since the last call, or -1.
tab_container_take_close :: proc(g: ^GUI, id: Widget_ID) -> int {
	w := Widget_Get(g, id)
	if w == nil { return -1 }
	#partial switch &d in w.data {
	case Tab_Container_Data:
		index := d.close_requested
		d.close_requested = -1
		return index
	}
	return -1
}

//* The buttons of a tab host's strip, in child order. The strip runs
//* out of room when the tabs do not fit, so the caller clips them.
tab_button_rects :: proc(g: ^GUI, host: ^Widget, out: ^[MAX_TABS]Rect) -> int {
	bar := tab_bar_rect(host)
	x := bar.x
	n := 0
	child := host.first_child
	for child != INVALID_WIDGET_ID && n < MAX_TABS {
		c := Widget_Get(g, child)
		if c == nil { break }
		out[n] = Rect{x = x, y = bar.y, w = tab_button_width(g, c), h = bar.h}
		x += out[n].w
		n += 1
		child = c.next_sibling
	}
	return n
}

tab_strip_width :: proc(g: ^GUI, host: ^Widget) -> f32 {
	total := f32(0)
	child := host.first_child
	for child != INVALID_WIDGET_ID {
		c := Widget_Get(g, child)
		if c == nil { break }
		total += tab_button_width(g, c)
		child = c.next_sibling
	}
	return total
}

//* == Zones ==

//* The width of an edge band for a container. One size is used for all four
//* edges, taken from the smaller side, so a narrow or wide panel offers the
//* same set of zones instead of thin left/right and huge top/bottom bands.
dock_edge_band :: proc(w, h: f32) -> f32 {
	small := min(w, h)
	if small <= 0 { return 0 }
	band := max(small * DOCK_EDGE_FRACTION, DOCK_EDGE_MIN)
	if limit := small * DOCK_EDGE_MAX_FRACTION; band > limit { band = limit }
	return band
}

//* Which part of a container the pointer is over. The edges split the
//* container, the middle merges the panel into it as a tab.
dock_zone :: proc(container: Rect, p: Vec2) -> Dock_Zone {
	if !rect_contains(container, p.x, p.y) { return .None }

	band := dock_edge_band(container.w, container.h)
	dl := p.x - container.x
	dr := container.x + container.w - p.x
	dt := p.y - container.y
	db := container.y + container.h - p.y

	in_left := dl <= band
	in_right := dr <= band
	in_top := dt <= band
	in_bottom := db <= band

	//* Outside every edge band is the middle. Reading the zones from the
	//* same band the preview draws keeps the two in step on any size.
	if !in_left && !in_right && !in_top && !in_bottom { return .Center }

	//* At a corner two bands meet: the closest edge in pixels wins, so a
	//* corner resolves to one direction instead of two.
	best := f32(1.0e30)
	zone := Dock_Zone.None
	if in_left && dl < best { best = dl; zone = .Left }
	if in_right && dr < best { best = dr; zone = .Right }
	if in_top && dt < best { best = dt; zone = .Top }
	if in_bottom && db < best { best = db; zone = .Bottom }
	return zone
}

//* The part of a container the drop zones are measured on. The strip
//* of a tab host is always a tab drop, so the zones are the content
//* below it.
dock_zone_container :: proc(g: ^GUI, container: Widget_ID) -> Rect {
	w := Widget_Get(g, container)
	if w == nil { return {} }
	if w.type == .Tabs || w.type == .TabContainer { return tabs_content_rect(w) }
	return w.rect
}

dock_zone_for :: proc(g: ^GUI, container: Widget_ID, p: Vec2) -> Dock_Zone {
	allowed := [DOCK_ZONE_SLOTS]bool{true, true, true, true, true}
	return dock_zone_for_allowed(g, container, p, allowed)
}

//* dock_zone_for_allowed picks a zone from the ones the target can take. The
//* strip of a tab host is always a tab when the middle is allowed.
dock_zone_for_allowed :: proc(
	g: ^GUI,
	container: Widget_ID,
	p: Vec2,
	allowed: [DOCK_ZONE_SLOTS]bool,
) -> Dock_Zone {
	w := Widget_Get(g, container)
	if w == nil { return .None }
	if w.type == .Tabs || w.type == .TabContainer {
		bar := tab_bar_rect(w)
		if rect_contains(w.rect, p.x, p.y) && rect_contains(bar, p.x, p.y) {
			if allowed[dock_zone_index(.Center)] { return .Center }
		}
	}
	return dock_zone_choose(dock_zone_container(g, container), p, allowed)
}

//* dock_zone_choose is the middle and edges but only among the zones that are
//* allowed. A corner still resolves to one edge, and an edge that cannot take
//* the drop falls back to the middle tab zone.
dock_zone_choose :: proc(
	container: Rect,
	p: Vec2,
	allowed: [DOCK_ZONE_SLOTS]bool,
) -> Dock_Zone {
	if !rect_contains(container, p.x, p.y) { return .None }

	band := dock_edge_band(container.w, container.h)
	dl := p.x - container.x
	dr := container.x + container.w - p.x
	dt := p.y - container.y
	db := container.y + container.h - p.y

	in_left := dl <= band
	in_right := dr <= band
	in_top := dt <= band
	in_bottom := db <= band

	//* Outside every edge band is the middle.
	if !in_left && !in_right && !in_top && !in_bottom {
		return allowed[dock_zone_index(.Center)] ? .Center : .None
	}

	//* At a corner two bands meet: the closest allowed edge in pixels wins.
	best := f32(1.0e30)
	zone := Dock_Zone.None
	if in_left && allowed[dock_zone_index(.Left)] && dl < best {
		best = dl
		zone = .Left
	}
	if in_right && allowed[dock_zone_index(.Right)] && dr < best {
		best = dr
		zone = .Right
	}
	if in_top && allowed[dock_zone_index(.Top)] && dt < best {
		best = dt
		zone = .Top
	}
	if in_bottom && allowed[dock_zone_index(.Bottom)] && db < best {
		best = db
		zone = .Bottom
	}
	if zone != .None { return zone }

	//* The edge under the pointer cannot split here, so the drop is a tab.
	if allowed[dock_zone_index(.Center)] { return .Center }
	return .None
}

//* dock_axis_preferred is the size the layout solver asks a widget to take
//* along an axis: a manual size when it keeps one, its preferred size
//* otherwise. It matches what axis_solve uses.
dock_axis_preferred :: proc(c: ^Widget, horizontal: bool) -> f32 {
	if keeps_size(c, horizontal) { return manual_size_of(c, horizontal) }
	return layout_constraint(c, horizontal).preferred
}

//* dock_split_fits says whether splitting `container` along `axis` leaves room
//* for both the panel and whatever the container already holds at their
//* minimum sizes. It mirrors the sizes plan_split would produce.
dock_split_fits :: proc(
	g: ^GUI,
	panel, container: Widget_ID,
	axis: Split_Direction,
) -> bool {
	p := Widget_Get(g, panel)
	c := Widget_Get(g, container)
	if p == nil || c == nil { return false }

	horizontal := axis == .Horizontal
	space := horizontal ? c.rect.w : c.rect.h
	if space <= 0 { return false }

	total := dock_axis_preferred(p, horizontal)

	//* An empty box or split takes the panel as a fill, so only the panel
	//* itself has to fit.
	empty_fill := c.first_child == INVALID_WIDGET_ID &&
		c.type != .Panel && c.type != .Tabs && c.type != .TabContainer &&
		c.rect.w >= p.min_size.x && c.rect.h >= p.min_size.y
	if empty_fill { return true }

	if c.type == .Split && split_direction(c) == axis {
		//* The panel joins the existing slices of a split on the same axis.
		child := c.first_child
		for child != INVALID_WIDGET_ID {
			ch := Widget_Get(g, child)
			if ch == nil { break }
			if child != panel && !ch.absolute {
				total += dock_axis_preferred(ch, horizontal)
			}
			child = ch.next_sibling
		}
	} else {
		//* A new split wraps the whole container and the panel.
		total += dock_axis_preferred(c, horizontal)
	}
	return total <= space
}

//* dock_fill_fits mirrors plan_fill: a drop into a free gap of a layout box
//* takes that gap without competing with any minimum.
dock_fill_fits :: proc(g: ^GUI, panel, container: Widget_ID, p: Vec2) -> bool {
	pw := Widget_Get(g, panel)
	c := Widget_Get(g, container)
	if pw == nil || c == nil { return false }
	if c.first_child == INVALID_WIDGET_ID { return false }
	if c.type != .Split && c.type != .VBox && c.type != .HBox { return false }

	space, count := container_free_space(g, container)
	for i in 0 ..< count {
		if !rect_contains(space[i], p.x, p.y) { continue }
		if space[i].w >= pw.min_size.x && space[i].h >= pw.min_size.y { return true }
	}
	return false
}

//* dock_zones_allowed is the set of zones the target offers for this panel.
//* The middle is a tab when there is a host. An edge is offered only when a
//* split or a free gap on its axis can fit the panel, so a side that would
//* compete for space is not offered at all.
dock_zones_allowed :: proc(
	g: ^GUI,
	panel, container: Widget_ID,
	center_ok: bool,
	p: Vec2,
) -> [DOCK_ZONE_SLOTS]bool {
	allowed := [DOCK_ZONE_SLOTS]bool{}
	allowed[dock_zone_index(.Center)] = center_ok

	fill := dock_fill_fits(g, panel, container, p)
	horizontal := fill || dock_split_fits(g, panel, container, .Horizontal)
	vertical := fill || dock_split_fits(g, panel, container, .Vertical)

	allowed[dock_zone_index(.Left)] = horizontal
	allowed[dock_zone_index(.Right)] = horizontal
	allowed[dock_zone_index(.Top)] = vertical
	allowed[dock_zone_index(.Bottom)] = vertical
	return allowed
}

//* The rects a container offers: the four edges split it, the middle
//* merges a panel into it.
dock_zone_rects :: proc(container: Rect, out: ^[5]Rect) -> int {
	e := dock_edge_band(container.w, container.h)
	ew := e
	eh := e
	out[0] = Rect{x = container.x, y = container.y, w = container.w, h = eh}
	out[1] = Rect{x = container.x, y = container.y + container.h - eh, w = container.w, h = eh}
	out[2] = Rect{x = container.x, y = container.y, w = ew, h = container.h}
	out[3] = Rect{x = container.x + container.w - ew, y = container.y, w = ew, h = container.h}
	out[4] = Rect{
		x = container.x + ew,
		y = container.y + eh,
		w = container.w - ew * 2,
		h = container.h - eh * 2,
	}
	return 5
}

dock_zone_index :: proc(zone: Dock_Zone) -> int {
	#partial switch zone {
	case .Top:    return 0
	case .Bottom: return 1
	case .Left:   return 2
	case .Right:  return 3
	case .Center: return 4
	case .None:   return -1
	}
	return -1
}

dock_zone_rect :: proc(container: Rect, zone: Dock_Zone) -> Rect {
	rects: [5]Rect
	dock_zone_rects(container, &rects)
	i := dock_zone_index(zone)
	if i < 0 { return {} }
	return rects[i]
}

//* == Empty space ==
//* A container can have space that none of its children uses: an empty
//* container has all of it, and a container whose children do not fill
//* it has the rest. A panel dropped into that space takes it.

//* The most pieces the free space of a container is cut into. Every
//* child can cut a piece into four, so the number of pieces grows fast
//* and the pieces that do not fit are left out.
MAX_FREE_PIECES :: 8

//* Cuts `cut` out of `r`, leaving up to four pieces. The pieces are put
//* in `out` at `start_at`, and their number is returned. Pieces that do
//* not fit are left out, so the space that is reported stays free space.
subtract_rect :: proc(r, cut: Rect, out: ^[MAX_FREE_PIECES]Rect, start_at: int) -> int {
	start := start_at
	at := start
	limit := len(out)
	x0 := max(r.x, cut.x)
	y0 := max(r.y, cut.y)
	x1 := min(r.x + r.w, cut.x + cut.w)
	y1 := min(r.y + r.h, cut.y + cut.h)
	if x1 <= x0 || y1 <= y0 {
		if at < limit {
			out[at] = r
			at += 1
		}
		return at - start
	}

	if y0 > r.y && at < limit {
		out[at] = Rect{x = r.x, y = r.y, w = r.w, h = y0 - r.y}
		at += 1
	}
	if y1 < r.y + r.h && at < limit {
		out[at] = Rect{x = r.x, y = y1, w = r.w, h = r.y + r.h - y1}
		at += 1
	}
	if x0 > r.x && at < limit {
		out[at] = Rect{x = r.x, y = y0, w = x0 - r.x, h = y1 - y0}
		at += 1
	}
	if x1 < r.x + r.w && at < limit {
		out[at] = Rect{x = x1, y = y0, w = r.x + r.w - x1, h = y1 - y0}
		at += 1
	}
	return at - start
}

//* The space in a container that none of its children uses. The pieces
//* are returned with the largest one first.
container_free_space :: proc(g: ^GUI, id: Widget_ID) -> (rects: [MAX_FREE_PIECES]Rect, count: int) {
	w := Widget_Get(g, id)
	if w == nil { return }
	if w.rect.w <= 0 || w.rect.h <= 0 { return }

	//* Start with the whole container and cut the children out of it.
	//* The strip of a tab host is not part of it: the strip holds the
	//* tabs, so a panel dropped on it is a tab and not a fill.
	base := w.rect
	if w.type == .Tabs || w.type == .TabContainer { base = tabs_content_rect(w) }
	if base.w <= 0 || base.h <= 0 { return }

	pieces: [MAX_FREE_PIECES]Rect
	pieces[0] = base
	n := 1

	child := w.first_child
	for child != INVALID_WIDGET_ID && n > 0 {
		c := Widget_Get(g, child)
		if c == nil { break }
		next: [MAX_FREE_PIECES]Rect
		m := 0
		for i in 0 ..< n {
			m += subtract_rect(pieces[i], c.rect, &next, m)
		}
		pieces = next
		n = m
		//* The largest piece first: the pieces that do not fit are
		//* the ones that are cut off, so the big ones are kept.
		sort_pieces_by_size(&pieces, n)
		child = c.next_sibling
	}

	//* Drop the slivers a layout can leave behind, largest piece first.
	kept: [MAX_FREE_PIECES]Rect
	count = 0
	for i in 0 ..< n {
		if pieces[i].w < 1 || pieces[i].h < 1 { continue }
		if count >= MAX_FREE_PIECES { continue }
		area := pieces[i].w * pieces[i].h
		at := count
		for at > 0 && area > kept[at-1].w * kept[at-1].h {
			at -= 1
		}
		for j := count; j > at; j -= 1 {
			kept[j] = kept[j-1]
		}
		kept[at] = pieces[i]
		count += 1
	}
	rects = kept
	return rects, count
}

sort_pieces_by_size :: proc(pieces: ^[MAX_FREE_PIECES]Rect, n: int) {
	for i in 1 ..< n {
		p := pieces[i]
		area := p.w * p.h
		at := i
		for at > 0 && area > pieces[at-1].w * pieces[at-1].h {
			pieces[at] = pieces[at-1]
			at -= 1
		}
		pieces[at] = p
	}
}

//* An empty box or split has all of its space free: a panel dropped
//* into it takes that space, as long as it fits. A panel is not empty
//* space: it is a window, and a drop on it splits it or makes a tab.
plan_fill_empty :: proc(g: ^GUI, plan: ^Dock_Plan, panel, container: Widget_ID) -> bool {
	p := Widget_Get(g, panel)
	c := Widget_Get(g, container)
	if p == nil || c == nil { return false }
	if c.type == .Panel || c.type == .Tabs || c.type == .TabContainer { return false }
	if c.first_child != INVALID_WIDGET_ID { return false }
	if c.rect.w < p.min_size.x || c.rect.h < p.min_size.y { return false }

	plan.kind = .Fill
	plan.container = container
	plan.preview = c.rect
	return true
}

//* Plans a panel that takes the empty space of a container. It only
//* works when the panel fits in that space, when the container has
//* children that leave a gap, and when the pointer is in that gap: a
//* drop on a panel is a tab, not a fill.
plan_fill :: proc(g: ^GUI, plan: ^Dock_Plan, panel, container: Widget_ID, p: Vec2) -> bool {
	pw := Widget_Get(g, panel)
	c := Widget_Get(g, container)
	if pw == nil || c == nil { return false }
	if c.first_child == INVALID_WIDGET_ID { return false }

	//* Free space only exists in a layout box. A window or a tab host
	//* splits or takes tabs instead, so a drop never fills a gap inside a
	//* panel's own content.
	if c.type != .Split && c.type != .VBox && c.type != .HBox {
		return false
	}

	space, count := container_free_space(g, container)
	if count == 0 { return false }

	room := Rect{}
	for i in 0 ..< count {
		if rect_contains(space[i], p.x, p.y) {
			room = space[i]
			break
		}
	}
	if room.w <= 0 || room.h <= 0 { return false }

	if room.w < pw.min_size.x || room.h < pw.min_size.y { return false }

	plan.kind = .Fill
	plan.container = container
	plan.preview = room
	return true
}

//* == Planning ==

//* Works out what dropping `panel` on `container` would do. `p` is
//* where the pointer is, in the space of the container. The plan is
//* what the preview draws and what the drop applies.
dock_plan :: proc(
	g: ^GUI,
	panel, container: Widget_ID,
	zone: Dock_Zone,
	swap: bool,
	p: Vec2,
) -> Dock_Plan {
	plan := Dock_Plan{}
	pw := Widget_Get(g, panel)
	c := Widget_Get(g, container)
	if pw == nil || c == nil { return plan }
	if panel == container { return plan }
	//* A panel cannot be dropped into itself or into anything below it.
	if is_descendant(g, panel, container) { return plan }

	if plan_fill(g, &plan, panel, container, p) { return plan }

	//* The root is the dockspace itself: it cannot host a split or a
	//* tab, but it can hold a panel in its empty space.
	if container == g.root { return plan }

	switch zone {
	case .Left, .Right, .Top, .Bottom:
		plan_split(g, &plan, panel, container, zone)
	case .Center:
		if swap {
			if !plan_swap(g, &plan, panel, container) {
				//* A swap needs two panels that share a parent. When
				//* they do not, the drop falls back to a tab.
				plan = Dock_Plan{}
				plan_tabs(g, &plan, panel, container)
			}
		} else {
			plan_tabs(g, &plan, panel, container)
		}
	case .None:
		return plan
	}
	return plan
}

//* Plans a split drop: the container becomes a split along the axis
//* the zone names, and the panel joins it.
plan_split :: proc(g: ^GUI, plan: ^Dock_Plan, panel, container: Widget_ID, zone: Dock_Zone) {
	c := Widget_Get(g, container)
	p := Widget_Get(g, panel)
	if c == nil || p == nil { return }

	axis := Split_Direction.Vertical
	front := false
	#partial switch zone {
	case .Left:   axis = .Horizontal; front = true
	case .Right:  axis = .Horizontal
	case .Top:    axis = .Vertical;   front = true
	case .Bottom: axis = .Vertical
	case: return
	}

	plan.kind = .Split
	plan.axis = axis
	plan.container = container

	//* An empty container has all of its space free: the panel takes
	//* it, instead of sharing it with a container that holds nothing.
	if plan_fill_empty(g, plan, panel, container) { return }

	//* The children the container already has, without the panel: the
	//* panel is about to move.
	count := 0
	child := c.first_child
	for child != INVALID_WIDGET_ID && count < MAX_DOCK_SLOTS - 1 {
		ch := Widget_Get(g, child)
		if ch == nil { break }
		if child != panel {
			plan.children[count] = child
			plan.weights[count] = ch.weight
			count += 1
		}
		child = ch.next_sibling
	}

	if c.type == .Split && split_direction(c) == axis {
		//* The container already splits along that axis: the panel
		//* becomes one more slice of it.
		plan.create_split = false
		if front {
			for i := count; i > 0; i -= 1 {
				plan.children[i] = plan.children[i-1]
				plan.weights[i] = plan.weights[i-1]
			}
			plan.children[0] = panel
			plan.weights[0] = p.weight
			plan.panel_index = 0
		} else {
			plan.children[count] = panel
			plan.weights[count] = p.weight
			plan.panel_index = count
		}
		count += 1
	} else {
		//* The container is replaced by a new split that holds the
		//* container and the panel. The container keeps its own type
		//* and contents, so nothing inside it is rearranged.
		plan.create_split = true
		container_weight := f32(1)
		if c.weight == 0 { container_weight = 0 }
		if front {
			plan.children[0] = panel
			plan.weights[0] = p.weight
			plan.children[1] = container
			plan.weights[1] = container_weight
			plan.panel_index = 0
		} else {
			plan.children[0] = container
			plan.weights[0] = container_weight
			plan.children[1] = panel
			plan.weights[1] = p.weight
			plan.panel_index = 1
		}
		count = 2
	}
	plan.count = count

	plan_split_rects(g, plan, c.rect)
}

//* Fills in the rects the split's children would occupy. The maths is
//* the same as layout_split, so the preview is the result.
plan_split_rects :: proc(g: ^GUI, plan: ^Dock_Plan, rect: Rect) {
	horizontal := plan.axis == .Horizontal

	total_weight := f32(0)
	total_min := f32(0)
	for i in 0 ..< plan.count {
		ch := Widget_Get(g, plan.children[i])
		if ch == nil { continue }
		total_weight += plan.weights[i]
		total_min += horizontal ? ch.min_size.x : ch.min_size.y
	}
	if total_weight <= 0 { total_weight = 1 }
	available := (horizontal ? rect.w : rect.h) - total_min
	if available < 0 { available = 0 }

	offset := horizontal ? rect.x : rect.y
	for i in 0 ..< plan.count {
		ch := Widget_Get(g, plan.children[i])
		if ch == nil { continue }
		min_size := horizontal ? ch.min_size.x : ch.min_size.y
		size := min_size + available * (plan.weights[i] / total_weight)
		slot := Rect{x = rect.x, y = rect.y, w = rect.w, h = rect.h}
		if horizontal {
			slot = Rect{x = offset, y = rect.y, w = size, h = rect.h}
		} else {
			slot = Rect{x = rect.x, y = offset, w = rect.w, h = size}
		}
		offset += size
		if i == plan.panel_index {
			plan.preview = slot
		} else if plan.other_count < MAX_DOCK_SLOTS {
			plan.others[plan.other_count] = slot
			plan.other_count += 1
		}
	}
}

//* Plans a tab drop: the panel becomes a tab of the target. A target
//* that is already a tab host simply gains a tab; anything else is
//* replaced by a host whose first tab is the target itself.
plan_tabs :: proc(g: ^GUI, plan: ^Dock_Plan, panel, container: Widget_ID) {
	c := Widget_Get(g, container)
	p := Widget_Get(g, panel)
	if c == nil || p == nil { return }

	plan.kind = .Tabs
	plan.container = container

	if plan_fill_empty(g, plan, panel, container) { return }

	if c.type == .Tabs || c.type == .TabContainer {
		plan.create_tabs = false
		plan.tab_host = container
		plan.tab_bar = tab_bar_rect(c)
		plan.preview = tabs_content_rect(c)

		n := tab_button_rects(g, c, &plan.tab_buttons)
		plan.tab_button_count = n
		child := c.first_child
		for child != INVALID_WIDGET_ID && plan.tab_widget_count < MAX_TABS {
			ch := Widget_Get(g, child)
			if ch == nil { break }
			plan.tab_widgets[plan.tab_widget_count] = child
			plan.tab_widget_count += 1
			child = ch.next_sibling
		}

		//* The panel joins the end of the list, unless it is already
		//* a tab, in which case it keeps its place.
		already := false
		index := 0
		child = c.first_child
		for child != INVALID_WIDGET_ID {
			ch := Widget_Get(g, child)
			if ch == nil { break }
			if child == panel {
				already = true
				break
			}
			index += 1
			child = ch.next_sibling
		}
		if already {
			plan.tab_index = index
			if index < plan.tab_button_count {
				plan.tab_button = plan.tab_buttons[index]
			}
			return
		}

		plan.tab_index = plan.tab_widget_count
		if plan.tab_widget_count < MAX_TABS {
			width := tab_button_width(g, p)
			plan.tab_widgets[plan.tab_widget_count] = panel
			plan.tab_widget_count += 1
			plan.tab_buttons[plan.tab_button_count] = Rect{
				x = plan.tab_bar.x + tab_strip_width(g, c),
				y = plan.tab_bar.y,
				w = width,
				h = plan.tab_bar.h,
			}
			plan.tab_button = plan.tab_buttons[plan.tab_button_count]
			plan.tab_button_count += 1
		}
		return
	}

	//* The container becomes the first tab of a new host, which sits
	//* where the container was.
	plan.create_tabs = true
	plan.tab_host = container
	plan.tab_index = 1
	plan.tab_bar = Rect{x = c.rect.x, y = c.rect.y, w = c.rect.w, h = TAB_BAR_HEIGHT}
	first_width := tab_button_width(g, c)
	plan.tab_widgets[0] = container
	plan.tab_widget_count = 1
	plan.tab_buttons[0] = Rect{x = plan.tab_bar.x, y = plan.tab_bar.y, w = first_width, h = plan.tab_bar.h}
	plan.tab_widgets[1] = panel
	plan.tab_widget_count = 2
	plan.tab_buttons[1] = Rect{
		x = plan.tab_bar.x + first_width,
		y = plan.tab_bar.y,
		w = tab_button_width(g, p),
		h = plan.tab_bar.h,
	}
	plan.tab_button = plan.tab_buttons[1]
	plan.tab_button_count = 2
	plan.preview = Rect{
		x = c.rect.x,
		y = c.rect.y + TAB_BAR_HEIGHT,
		w = c.rect.w,
		h = c.rect.h - TAB_BAR_HEIGHT,
	}
	if plan.preview.h < 0 { plan.preview.h = 0 }
}

//* Plans a swap: the panel takes the target's slot and the target
//* takes the panel's. Only panels that share a parent can swap.
plan_swap :: proc(g: ^GUI, plan: ^Dock_Plan, panel, container: Widget_ID) -> bool {
	p := Widget_Get(g, panel)
	c := Widget_Get(g, container)
	if p == nil || c == nil { return false }
	if p.parent == INVALID_WIDGET_ID || p.parent != c.parent { return false }

	plan.kind = .Swap
	plan.container = container
	plan.swap_panel_parent = p.parent
	plan.swap_panel_index = Widget_Index_Of(g, p.parent, panel)
	plan.swap_host_parent = c.parent
	plan.swap_host_index = Widget_Index_Of(g, c.parent, container)

	plan.preview = c.rect
	if plan.other_count < MAX_DOCK_SLOTS {
		plan.others[plan.other_count] = p.rect
		plan.other_count += 1
	}
	return true
}

//* == Applying ==

//* Takes a widget out of a plan. A plan that names a widget that does
//* not exist any more cannot be applied, so the names of the widgets
//* that are gone are cleared.
dock_plan_forget :: proc(plan: ^Dock_Plan, id: Widget_ID) {
	if plan == nil { return }
	if plan.container == id { plan.container = INVALID_WIDGET_ID }
	if plan.tab_host == id { plan.tab_host = INVALID_WIDGET_ID }
	if plan.swap_panel_parent == id { plan.swap_panel_parent = INVALID_WIDGET_ID }
	if plan.swap_host_parent == id { plan.swap_host_parent = INVALID_WIDGET_ID }
	for &child in plan.children {
		if child == id { child = INVALID_WIDGET_ID }
	}
	for &tab in plan.tab_widgets {
		if tab == id { tab = INVALID_WIDGET_ID }
	}
}

Dock :: proc(g: ^GUI, panel, container: Widget_ID, zone: Dock_Zone) {
	dock_swap := false
	dock_with(g, panel, container, zone, dock_swap)
}

//* Docks `panel` into `container` at `zone`, optionally swapping the two
//* panels instead of making them tabs.
dock_with :: proc(g: ^GUI, panel, container: Widget_ID, zone: Dock_Zone, swap: bool) -> Dock_Plan {
	//* Without a pointer the drop is taken to be in the middle of the
	//* container.
	p := Vec2{}
	if c := Widget_Get(g, container); c != nil {
		p = Vec2{c.rect.x + c.rect.w * 0.5, c.rect.y + c.rect.h * 0.5}
	}
	plan := dock_plan(g, panel, container, zone, swap, p)
	dock_apply(g, panel, plan)
	return plan
}

dock_apply :: proc(g: ^GUI, panel: Widget_ID, plan: Dock_Plan) {
	switch plan.kind {
	case .Split:
		apply_split(g, panel, plan)
	case .Tabs:
		apply_tabs(g, panel, plan)
	case .Swap:
		apply_swap(g, panel, plan)
	case .Fill:
		apply_fill(g, panel, plan)
	case .None:
		return
	}
	invalidate_all(g, Dirty_Flags{.Measure, .Arrange, .Visual, .Hit})
}

apply_fill :: proc(g: ^GUI, panel: Widget_ID, plan: Dock_Plan) {
	container := plan.container
	c := Widget_Get(g, container)
	p := Widget_Get(g, panel)
	if c == nil || p == nil { return }
	space := plan.preview

	Widget_Detach(g, panel)

	//* A panel places its children where they are told to, so the
	//* panel can be put exactly in the empty space. A box or a split
	//* shares its space out among its children, and a child with a
	//* weight of its own takes all that is left over.
	if c.type == .Panel {
		//* The offsets are the edges of the space, measured from the
		//* corner of the container.
		p.anchors = Anchor{0, 0, 0, 0}
		p.offsets = Offset{
			space.x - c.rect.x,
			space.y - c.rect.y,
			space.x + space.w - c.rect.x,
			space.y + space.h - c.rect.y,
		}
		invalidate(g, p.id, Dirty_Flags{.Arrange, .Hit})
	}
	Widget_Attach(g, container, panel)
}

apply_split :: proc(g: ^GUI, panel: Widget_ID, plan: Dock_Plan) {
	container := plan.container
	c := Widget_Get(g, container)
	p := Widget_Get(g, panel)
	if c == nil || p == nil { return }

	if !plan.create_split {
		Widget_Insert_At(g, container, panel, plan.panel_index)
		p.weight = plan.weights[plan.panel_index]
		invalidate(g, p.id, Dirty_Flags{.Arrange})
		return
	}

	parent := c.parent
	anchors := c.anchors
	offsets := c.offsets
	min_size := c.min_size
	weight := c.weight
	grow_h := c.grow_h
	grow_v := c.grow_v
	separation := c.separation
	name := c.name

	//* The panel leaves its old slot first, so the place the container
	//* held is still known afterwards.
	Widget_Detach(g, panel)

	index := Widget_Index_Of(g, parent, container)

	split_id := New_Widget(g, .Split, INVALID_WIDGET_ID, Widget_Opts{name = name})
	split := Widget_Get(g, split_id)
	//* The split takes the container's place: the same layout, but no
	//* style of its own, so the panels keep theirs.
	split.anchors = anchors
	split.offsets = offsets
	split.min_size = min_size
	split.base_min_size = min_size
	split.weight = weight
	split.grow_h = grow_h
	split.grow_v = grow_v
	split.separation = separation
	split.data = Split_Data{direction = plan.axis}
	invalidate(g, split_id, DIRTY_ALL)

	if plan.panel_index == 0 {
		Widget_Attach(g, split_id, panel)
		Widget_Attach(g, split_id, container)
	} else {
		Widget_Attach(g, split_id, container)
		Widget_Attach(g, split_id, panel)
	}
	p.weight = plan.weights[plan.panel_index]
	c.weight = plan.weights[plan.panel_index == 0 ? 1 : 0]
	invalidate(g, p.id, Dirty_Flags{.Arrange})
	invalidate(g, c.id, Dirty_Flags{.Arrange})

	if parent != INVALID_WIDGET_ID {
		Widget_Insert_At(g, parent, split_id, index)
	}
}

apply_tabs :: proc(g: ^GUI, panel: Widget_ID, plan: Dock_Plan) {
	container := plan.container
	c := Widget_Get(g, container)
	p := Widget_Get(g, panel)
	if c == nil || p == nil { return }

	if !plan.create_tabs {
		Widget_Insert_At(g, container, panel, plan.tab_index)
		set_active_tab(g, container, panel)
		return
	}

	parent := c.parent
	anchors := c.anchors
	offsets := c.offsets
	min_size := c.min_size
	weight := c.weight
	grow_h := c.grow_h
	grow_v := c.grow_v
	separation := c.separation
	name := c.name

	Widget_Detach(g, panel)
	index := Widget_Index_Of(g, parent, container)

	host_id := New_Widget(g, .Tabs, INVALID_WIDGET_ID, Widget_Opts{name = name})
	host := Widget_Get(g, host_id)
	host.anchors = anchors
	host.offsets = offsets
	host.min_size = min_size
	host.base_min_size = min_size
	host.weight = weight
	host.grow_h = grow_h
	host.grow_v = grow_v
	host.separation = separation
	invalidate(g, host_id, DIRTY_ALL)

	Widget_Attach(g, host_id, container)
	Widget_Attach(g, host_id, panel)
	if parent != INVALID_WIDGET_ID {
		Widget_Insert_At(g, parent, host_id, index)
	}
	set_active_tab(g, host_id, panel)
}

apply_swap :: proc(g: ^GUI, panel: Widget_ID, plan: Dock_Plan) {
	container := plan.container
	Widget_Detach(g, panel)
	Widget_Detach(g, container)
	Widget_Insert_At(g, plan.swap_panel_parent, container, plan.swap_panel_index)
	Widget_Insert_At(g, plan.swap_host_parent, panel, plan.swap_host_index)
}

set_active_tab :: proc(g: ^GUI, tabs, tab: Widget_ID) {
	w := Widget_Get(g, tabs)
	if w == nil { return }
	if w.type != .Tabs && w.type != .TabContainer { return }

	index := 0
	child := w.first_child
	for child != INVALID_WIDGET_ID {
		c := Widget_Get(g, child)
		if c == nil { break }
		if child == tab {
			#partial switch &d in w.data {
			case Tabs_Data:
				d.active = index
			case Tab_Container_Data:
				d.active = index
			}
			//* Another tab is showing now: the one that was showing
			//* keeps no geometry, and the one that is showing now
			//* takes the place.
			invalidate(g, w.id, Dirty_Flags{.Measure, .Arrange, .Visual, .Hit})
			return
		}
		index += 1
		child = c.next_sibling
	}
}

//* == Finding the target ==

//* Containers that can take a dropped widget. A plain panel only does
//* when it is draggable: that makes it a window, the way a draggable
//* panel is a window in Dear ImGui. A panel that is only a box for
//* other widgets is left alone.
is_drop_container :: proc(w: ^Widget) -> bool {
	#partial switch w.type {
	case .Split, .Tabs, .TabContainer, .VBox, .HBox:
		return true
	case .Panel:
		return w.draggable
	}
	return false
}

//* Finds the deepest container under the pointer that could take the
//* dragged widget. The dragged widget and its subtree are ignored.
find_drop_target :: proc(g: ^GUI, dragged: Widget_ID, p: Vec2) -> Widget_ID {
	return drop_target_in(g, dragged, g.root, p)
}

drop_target_in :: proc(g: ^GUI, dragged, id: Widget_ID, p: Vec2) -> Widget_ID {
	w := Widget_Get(g, id)
	if w == nil { return INVALID_WIDGET_ID }
	if !(.Visible in w.state) { return INVALID_WIDGET_ID }
	if id == dragged || is_descendant(g, dragged, id) { return INVALID_WIDGET_ID }
	//* A tab is not a container: the host that holds it is the one that
	//* takes the drop.
	if is_tab_of_host(g, id) { return INVALID_WIDGET_ID }

	//* A draggable panel is a docking leaf: the panel as a whole is the
	//* target, and nothing inside it ever offers a zone. This keeps the
	//* drop zones on the panel instead of on whatever widget happens to be
	//* under the pointer.
	if w.type == .Panel && w.draggable {
		if rect_contains(w.rect, p.x, p.y) { return id }
		return INVALID_WIDGET_ID
	}

	// Children first: the deepest container wins.
	found := INVALID_WIDGET_ID
	child := w.first_child
	for child != INVALID_WIDGET_ID {
		c := Widget_Get(g, child)
		if c == nil { break }
		if hit := drop_target_in(g, dragged, child, p); hit != INVALID_WIDGET_ID {
			found = hit
		}
		child = c.next_sibling
	}
	if found != INVALID_WIDGET_ID { return found }

	if rect_contains(w.rect, p.x, p.y) && (is_drop_container(w) || id == g.root) {
		return id
	}
	return INVALID_WIDGET_ID
}

//* Finds the widget that would take the dragged panel as a tab: the
//* deepest leaf container under the pointer.
find_tab_host :: proc(g: ^GUI, dragged: Widget_ID, p: Vec2) -> Widget_ID {
	return tab_host_in(g, dragged, g.root, p)
}

tab_host_in :: proc(g: ^GUI, dragged, id: Widget_ID, p: Vec2) -> Widget_ID {
	w := Widget_Get(g, id)
	if w == nil { return INVALID_WIDGET_ID }
	if !(.Visible in w.state) { return INVALID_WIDGET_ID }
	if id == dragged || is_descendant(g, dragged, id) { return INVALID_WIDGET_ID }
	//* A tab is not a host: the host that holds it takes the panel as
	//* one more of its tabs.
	if is_tab_of_host(g, id) { return INVALID_WIDGET_ID }

	//* A draggable panel is a leaf: it can become a tab host itself, but
	//* nothing inside it is one. A tab child never reaches this point: the
	//* check above defers it to its host.
	if w.type == .Panel && w.draggable {
		if rect_contains(w.rect, p.x, p.y) { return id }
		return INVALID_WIDGET_ID
	}

	found := INVALID_WIDGET_ID
	child := w.first_child
	for child != INVALID_WIDGET_ID {
		c := Widget_Get(g, child)
		if c == nil { break }
		if hit := tab_host_in(g, dragged, child, p); hit != INVALID_WIDGET_ID {
			found = hit
		}
		child = c.next_sibling
	}
	if found != INVALID_WIDGET_ID { return found }

	if rect_contains(w.rect, p.x, p.y) {
		//* A tab host always takes tabs. A plain panel only does when
		//* it is draggable, which makes it a window.
		if w.type == .Tabs || w.type == .TabContainer { return id }
		if w.type == .Panel && w.draggable { return id }
	}
	return INVALID_WIDGET_ID
}

//* Finds the tab host whose strip the pointer is over.
find_tab_strip :: proc(g: ^GUI, id: Widget_ID, p: Vec2) -> Widget_ID {
	w := Widget_Get(g, id)
	if w == nil { return INVALID_WIDGET_ID }
	if !(.Visible in w.state) { return INVALID_WIDGET_ID }

	found := INVALID_WIDGET_ID
	child := w.first_child
	for child != INVALID_WIDGET_ID {
		c := Widget_Get(g, child)
		if c == nil { break }
		if hit := find_tab_strip(g, child, p); hit != INVALID_WIDGET_ID {
			found = hit
		}
		child = c.next_sibling
	}
	if found != INVALID_WIDGET_ID { return found }

	if (w.type == .Tabs || w.type == .TabContainer) &&
	   rect_contains(tab_bar_rect(w), p.x, p.y) {
		return id
	}
	return INVALID_WIDGET_ID
}

//* The tab under a point on the screen: the host whose strip it is
//* over and the tab whose button it is over. The floating panels are
//* on top of the tree, so they are looked at first.
tab_at :: proc(g: ^GUI, global: Vec2) -> (host, tab: Widget_ID, button: Rect) {
	for i := len(g.floats) - 1; i >= 0; i -= 1 {
		f := g.floats[i]
		local := Vec2{global.x - f.pos.x, global.y - f.pos.y}
		host, tab, button = tab_at_in(g, f.widget, local)
		if tab != INVALID_WIDGET_ID { return }
	}
	return tab_at_in(g, g.root, main_window_pos(g, global))
}

//* The tab under a point in the space of a widget's subtree.
tab_at_in :: proc(g: ^GUI, id: Widget_ID, p: Vec2) -> (host, tab: Widget_ID, button: Rect) {
	host = find_tab_strip(g, id, p)
	if host == INVALID_WIDGET_ID { return }
	w := Widget_Get(g, host)
	if w == nil { return }

	rects: [MAX_TABS]Rect
	n := tab_button_rects(g, w, &rects)
	child := w.first_child
	for i in 0 ..< n {
		if rect_contains(rects[i], p.x, p.y) {
			return host, child, rects[i]
		}
		c := Widget_Get(g, child)
		if c == nil { break }
		child = c.next_sibling
	}
	return host, INVALID_WIDGET_ID, {}
}

//* A panel that is torn out of the dock tree and becomes a window of its own.
//* It keeps its children, is drawn into a list of its own and lives in screen
//* coordinates, so it can be dragged anywhere. The platform gives it a native
//* window and keeps it in step with the position held here.
//* The index of no floating panel.
FLOAT_NONE :: -1

Make_Float_Panel :: proc(g: ^GUI, widget: Widget_ID, pos: Vec2, size: Vec2) -> int {
	w := Widget_Get(g, widget)
	if w == nil { return FLOAT_NONE }
	if size.x <= 0 || size.y <= 0 { return FLOAT_NONE }

	index := float_of(g, widget)
	if index != FLOAT_NONE {
		g.floats[index].pos = pos
		g.floats[index].size = size
		g.floats[index].title = w.name
		g.floats[index].raise = true
		invalidate(g, widget, DIRTY_ALL)
		return index
	}
	Widget_Detach(g, widget)

	f := Float_Panel{
		widget = widget,
		pos = pos,
		size = size,
		title = w.name,
	}
	append(&g.floats, f)
	//* The panel is a window of its own now, so it is laid out in its own space.
	invalidate(g, widget, DIRTY_ALL)
	return len(g.floats) - 1
}

Float_Raise :: proc(g: ^GUI, widget: Widget_ID) -> bool {
	index := float_of(g, widget)
	if index == FLOAT_NONE { return false }
	g.floats[index].raise = true
	return true
}

Widget_Close_Panel :: proc(g: ^GUI, id: Widget_ID) -> bool {
	if g == nil || id == INVALID_WIDGET_ID {return false}
	index := float_of(g, id)
	if index != FLOAT_NONE {
		unfloat_panel(g, index)
	}
	Widget_Set_Visible(g, id, false)
	return Widget_Alive(g, id)
}

//* Takes a floating panel out of the list and gives its widget back.
//* Returns the widget, which is still on its own.
unfloat_panel :: proc(g: ^GUI, index: int) -> Widget_ID {
	if index < 0 || index >= len(g.floats) { return INVALID_WIDGET_ID }
	f := g.floats[index]
	ordered_remove(&g.floats, index)
	draw_list_destroy(&f.draw)
	//* The panel is not a window of its own any more: it is laid out
	//* with the tree again, if it goes back into it.
	invalidate(g, f.widget, DIRTY_ALL)
	return f.widget
}

//* The floating panel a widget belongs to, or FLOAT_NONE.
float_of :: proc(g: ^GUI, id: Widget_ID) -> int {
	for i in 0 ..< len(g.floats) {
		if g.floats[i].widget == id { return i }
	}
	return FLOAT_NONE
}

//* The floating panel a widget is in, or FLOAT_NONE. A widget that is
//* under a floating panel is in that panel, and the panel itself is in
//* it as well.
float_index_of :: proc(g: ^GUI, id: Widget_ID) -> int {
	if id == INVALID_WIDGET_ID { return FLOAT_NONE }
	for i in 0 ..< len(g.floats) {
		if g.floats[i].widget == id { return i }
		if is_descendant(g, g.floats[i].widget, id) { return i }
	}
	return FLOAT_NONE
}

//* The bounds of the window a widget is in: the viewport of the main
//* window, or the size of the floating panel it is in. The bounds are
//* in the coordinates of that window.
widget_bounds :: proc(g: ^GUI, id: Widget_ID) -> Rect {
	index := float_index_of(g, id)
	if index == FLOAT_NONE { return g.viewport }
	f := g.floats[index]
	return Rect{x = 0, y = 0, w = f.size.x, h = f.size.y}
}

//* A point on the screen in the coordinates of the window a widget is
//* in.
window_local_pos :: proc(g: ^GUI, id: Widget_ID, global: Vec2) -> Vec2 {
	index := float_index_of(g, id)
	if index == FLOAT_NONE { return main_window_pos(g, global) }
	f := g.floats[index]
	return Vec2{global.x - f.pos.x, global.y - f.pos.y}
}

//* The place of a point on the screen in the main window.
main_window_pos :: proc(g: ^GUI, global: Vec2) -> Vec2 {
	return Vec2{global.x - g.window_rect.x, global.y - g.window_rect.y}
}

//* True when a point on the screen is outside of the main window.
outside_main_window :: proc(g: ^GUI, global: Vec2) -> bool {
	return !rect_contains(g.window_rect, global.x, global.y)
}
