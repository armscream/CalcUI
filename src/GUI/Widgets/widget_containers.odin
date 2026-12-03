//* Containers lay out their children.

package Widgets
import virt "core:mem/virtual"

//* == Grid ==



Make_Grid_Container :: proc(g: ^GUI, parent: Widget_ID, opts: Grid_Opts) -> Widget_ID {
	kind_register(g, .GridContainer, grid_container_kind())
	id := New_Widget(g, .GridContainer, parent, base_widget_opts(opts.Base_Opts))
	w := Widget_Get(g, id)

	h_sep := opts.h_separation
	v_sep := opts.v_separation
	if h_sep <= 0 { h_sep = opts.Base_Opts.separation }
	if v_sep <= 0 { v_sep = opts.Base_Opts.separation }

	w.data = Grid_Data{
		columns       = opts.columns,
		h_separation  = h_sep,
		v_separation  = v_sep,
		margin        = opts.margin,
		show_lines    = opts.show_lines,
		line_colour   = opts.line_colour,
		column_tracks = grid_tracks_clone(g, opts.column_tracks),
		row_tracks    = grid_tracks_clone(g, opts.row_tracks),
	}
	return id
}

grid_container_kind :: proc() -> Widget_Kind {
	return Widget_Kind{draw = draw_grid_container, theme_name = "GridContainer"}
}



draw_grid_container :: proc(g: ^GUI, id: Widget_ID, w: ^Widget, content: Rect) {
	#partial switch d in w.data {
	case Grid_Data:
		if d.show_lines { draw_grid_lines(g, w, d) }
	}
}

draw_grid_lines :: proc(g: ^GUI, w: ^Widget, d: Grid_Data) {
	cells := d.cells[:d.cell_count]
	columns := len(d.column_tracks)
	if columns <= 0 { columns = max(d.columns, 1) }
	if len(cells) < columns { return }
	rows := len(cells) / columns

	colour := d.line_colour
	if colour.a <= 0 { colour = theme_color(g, w, "line_color") }
	if colour.a <= 0 { colour = RGBA(0.25, 0.27, 0.33, 1) }

	bottom := cells[(rows - 1) * columns].y + cells[(rows - 1) * columns].h

	for col in 0 ..< columns - 1 {
		a := cells[col]
		b := cells[col + 1]
		x := a.x < b.x ? a.x + a.w : b.x + b.w
		draw_rect(g, Rect{x = x, y = a.y, w = 1, h = bottom - a.y}, colour, 0)
	}
	for row in 0 ..< rows - 1 {
		first := cells[row * columns]
		last := cells[row * columns + columns - 1]
		left := min(first.x, last.x)
		right := max(first.x + first.w, last.x + last.w)
		draw_rect(g, Rect{
			x = left,
			y = first.y + first.h,
			w = right - left,
			h = 1,
		}, colour, 0)
	}
}

//* == Margin ==



Make_Margin_Container :: proc(g: ^GUI, parent: Widget_ID, opts: Margin_Opts) -> Widget_ID {
	id := New_Widget(g, .MarginContainer, parent, base_widget_opts(opts.Base_Opts))
	Widget_Get(g, id).data = Margin_Data{margin = opts.margin}
	return id
}

//* == Center ==


Make_Center_Container :: proc(g: ^GUI, parent: Widget_ID, opts: Center_Opts) -> Widget_ID {
	return New_Widget(g, .CenterContainer, parent, base_widget_opts(opts.Base_Opts))
}

//* == Panel ==


Make_Panel_Container :: proc(g: ^GUI, parent: Widget_ID, opts: Panel_Container_Opts) -> Widget_ID {
	return New_Widget(g, .PanelContainer, parent, base_widget_opts(opts.Base_Opts))
}

//* == Scroll ==




SCROLL_WHEEL_STEP :: 60

Make_Scroll_Container :: proc(g: ^GUI, parent: Widget_ID, opts: Scroll_Container_Opts) -> Widget_ID {
	kind_register(g, .ScrollContainer, scroll_container_kind())
	return make_scroll_container(g, parent, opts, .ScrollContainer)
}

Make_Scroll_Area :: proc(g: ^GUI, parent: Widget_ID, opts: Scroll_Container_Opts) -> Widget_ID {
	kind_register(g, .ScrollArea, scroll_area_kind())
	return make_scroll_container(g, parent, opts, .ScrollArea)
}

make_scroll_container :: proc(
	g: ^GUI,
	parent: Widget_ID,
	opts: Scroll_Container_Opts,
	widget_type: Widget_Type,
) -> Widget_ID {
	id := New_Widget(g, widget_type, parent, base_widget_opts(opts.Base_Opts))
	Widget_Get(g, id).clip_contents = opts.Base_Opts.clip_contents != .Off
	Widget_Get(g, id).data = Scroll_Data{
		offset = Vec2{},
		bar    = opts.scroll_bar,
		bar_id = INVALID_WIDGET_ID,
	}

	bar := make_scroll_bar(g, id)
	if d := scroll_data(g, id); d != nil {
		d.bar_id = bar
	}
	return id
}

scroll_container_kind :: proc() -> Widget_Kind {
	return Widget_Kind{draw = draw_scroll_container, pointer = pointer_scroll_container, theme_name = "ScrollContainer"}
}

scroll_area_kind :: proc() -> Widget_Kind {
	return Widget_Kind{draw = draw_scroll_container, pointer = pointer_scroll_container, theme_name = "ScrollArea"}
}





scroll_bar_sync :: proc(g: ^GUI, id: Widget_ID) {
	bar := scroll_bar_id(g, id)
	if bar == INVALID_WIDGET_ID { return }
	d := scroll_bar_data(g, bar)
	if d == nil { return }

	container := scroll_data(g, id)
	if container == nil { return }
	d.idle_until = g.time + SCROLL_BAR_FADE_DELAY
	d.offset = container.offset.y if d.vertical else container.offset.x
}

Scroll_Container_Set_Offset :: proc(g: ^GUI, id: Widget_ID, offset: Vec2) {
	w := Widget_Get(g, id)
	d := scroll_data(g, id)
	if w == nil || d == nil { return }

	viewport := scroll_viewport(g, w)
	content := scroll_content_size(g, w)
	d.offset.x = clamp(offset.x, 0, scroll_maximum(content.x, viewport.w))
	d.offset.y = clamp(offset.y, 0, scroll_maximum(content.y, viewport.h))
	invalidate(g, id, Dirty_Flags{.Arrange, .Hit, .Visual})
	scroll_bar_sync(g, id)
}

Scroll_Container_Set_Bar :: proc(g: ^GUI, id: Widget_ID, side: Scroll_Bar_Side) {
	d := scroll_data(g, id)
	if d == nil || d.bar == side { return }
	d.bar = side
	invalidate(g, id, Dirty_Flags{.Arrange, .Hit, .Visual})
}

draw_scroll_container :: proc(g: ^GUI, id: Widget_ID, w: ^Widget, content: Rect) {
}

pointer_scroll_container :: proc(g: ^GUI, id: Widget_ID, w: ^Widget, e: Pointer_Event) {
	if e.kind != .Wheel { return }
	d := scroll_data(g, id)
	if d == nil { return }

	viewport := scroll_viewport(g, w)
	content := scroll_content_size(g, w)
	next := d.offset
	step := e.amount * SCROLL_WHEEL_STEP

	if content.y > viewport.h {
		next.y -= step
	} else if content.x > viewport.w {
		next.x -= step
	} else {
		return
	}

	before := d.offset
	Scroll_Container_Set_Offset(g, id, next)
	if d.offset != before { Event_Handled(g) }
}

//* == Flow ==


Make_Flow_Container :: proc(g: ^GUI, parent: Widget_ID, opts: Flow_Container_Opts) -> Widget_ID {
	return New_Widget(g, .FlowContainer, parent, base_widget_opts(opts.Base_Opts))
}

//* == Aspect ratio ==



Make_Aspect_Container :: proc(g: ^GUI, parent: Widget_ID, opts: Aspect_Container_Opts) -> Widget_ID {
	id := New_Widget(g, .AspectRatioContainer, parent, base_widget_opts(opts.Base_Opts))
	ratio := opts.ratio
	if ratio <= 0 { ratio = 1 }
	Widget_Get(g, id).data = Aspect_Data{ratio = ratio}
	return id
}

//* == Tabs ==



Make_Tab_Container :: proc(g: ^GUI, parent: Widget_ID, opts: Tab_Container_Opts) -> Widget_ID {
	id := New_Widget(g, .TabContainer, parent, base_widget_opts(opts.Base_Opts))
	Widget_Get(g, id).clip_contents = opts.Base_Opts.clip_contents != .Off
	Widget_Get(g, id).data = Tab_Container_Data{active = 0, close_requested = -1}
	return id
}


tab_container_set_active :: proc(g: ^GUI, id: Widget_ID, index: int) {
	w := Widget_Get(g, id)
	if w == nil { return }
	#partial switch &d in w.data {
	case Tab_Container_Data:
		d.active = index
	}
	invalidate(g, id, Dirty_Flags{.Measure, .Arrange, .Visual, .Hit})
}

//* == Tab bar ==

