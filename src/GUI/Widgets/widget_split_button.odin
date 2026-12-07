//* A button split into a primary region and a menu region by a seam. The
//* primary region shows the label and fires on_pressed (or opens the menu when
//* there is none); the menu region always opens the popup of items. The box is
//* drawn once by the core, so the outline is a single theme-shaped pill and the
//* seam reuses the theme's border colour, whatever the theme.

package Widgets

SPLIT_BUTTON_MENU_W :: f32(16)
SPLIT_BUTTON_MIN_H  :: f32(18)

Make_Split_Button :: proc(g: ^GUI, parent: Widget_ID, opts: Split_Button_Opts) -> Widget_ID {
	kind_register(g, .SplitButton, split_button_kind())
	widget_opts := base_widget_opts(opts.Base_Opts)
	widget_opts.text = opts.text
	id := New_Widget(g, .SplitButton, parent, widget_opts)
	w := Widget_Get(g, id)
	if w == nil do return id

	// The list is a themed popup, so a preset's palette (and its ink) reaches
	// the Play / View dropdowns instead of the toolkit's fixed dark style.
	popup := Make_Popup_Menu(g, g.root, Popup_Menu_Opts {
		Base_Opts = Base_Opts{use_theme = true},
		items     = opts.items,
	})
	if pw := Widget_Get(g, popup); pw != nil {
		Popup_Attach_To_Root(g, popup)
		if s := Widget_Signals(g, popup); s != nil {
			s.on_item_selected = split_button_popup_selected
		}
		#partial switch &pd in pw.data {
		case Popup_Menu_Data:
			pd.owner = id
			pd.checkable = true
			for i in 0 ..< min(len(pd.items), len(opts.disabled)) {
				if opts.disabled[i] do pd.items[i].disabled = true
			}
			for i in 0 ..< len(pd.items) do pd.items[i].checked = i == opts.selected
		}
	}

	data := Split_Button_Data {
		text       = opts.text,
		selected   = opts.selected,
		popup      = popup,
		on_pressed = opts.on_pressed,
	}
	for text in opts.items do append(&data.items, text)
	w.data = data
	w.focus_mode = .All
	w.base_min_size.y = max(w.base_min_size.y, SPLIT_BUTTON_MIN_H)
	w.min_size.y = w.base_min_size.y
	return id
}

split_button_kind :: proc() -> Widget_Kind {
	return Widget_Kind{
		draw       = draw_split_button,
		click      = click_split_button,
		measure    = measure_split_button,
		destroy    = destroy_split_button,
		theme_name = "SplitButton",
		style      = Style{text = Text_Style{align = .Center, valign = .Center}},
	}
}

split_button_kind_register :: proc(g: ^GUI) {
	if g != nil do kind_register(g, .SplitButton, split_button_kind())
}

split_button_data :: proc(g: ^GUI, id: Widget_ID) -> ^Split_Button_Data {
	w := Widget_Get(g, id)
	if w == nil do return nil
	#partial switch &d in w.data {
	case Split_Button_Data:
		return &d
	}
	return nil
}

//* The row the menu opens on, or -1.
split_button_selected :: proc(g: ^GUI, id: Widget_ID) -> int {
	d := split_button_data(g, id)
	if d == nil do return -1
	return d.selected
}

// split_button_sync_checks ticks the popup row that matches the selection, so
// the menu reads as a single-select checklist.
split_button_sync_checks :: proc(g: ^GUI, d: ^Split_Button_Data) {
	if d == nil || d.popup == INVALID_WIDGET_ID do return
	pw := Widget_Get(g, d.popup)
	if pw == nil do return
	#partial switch &pd in pw.data {
	case Popup_Menu_Data:
		for i in 0 ..< len(pd.items) do pd.items[i].checked = i == d.selected
	}
}

split_button_select :: proc(g: ^GUI, id: Widget_ID, index: int) {
	d := split_button_data(g, id)
	if d == nil || index < -1 do return
	d.selected = index
	if d.popup != INVALID_WIDGET_ID {
		if pw := Widget_Get(g, d.popup); pw != nil {
			#partial switch &pd in pw.data {
			case Popup_Menu_Data:
				pd.selected = index
			}
		}
	}
	split_button_sync_checks(g, d)
	invalidate(g, id, Dirty_Flags{.Visual})
}

split_button_is_open :: proc(g: ^GUI, id: Widget_ID) -> bool {
	d := split_button_data(g, id)
	if d == nil || d.popup == INVALID_WIDGET_ID do return false
	return Popup_Is_Open(g, d.popup)
}

split_button_open :: proc(g: ^GUI, id: Widget_ID) {
	d := split_button_data(g, id)
	if d == nil || d.popup == INVALID_WIDGET_ID do return
	w := Widget_Get(g, id)
	if w == nil do return

	host := g.root
	if fi := float_index_of(g, id); fi != FLOAT_NONE do host = g.floats[fi].widget
	if pw := Widget_Get(g, d.popup); pw != nil && pw.parent != host {
		Widget_Attach(g, host, d.popup)
	}
	popup_menu_place(g, d.popup, w.rect)
	if pw := Widget_Get(g, d.popup); pw != nil {
		#partial switch &pd in pw.data {
		case Popup_Menu_Data:
			pd.selected = d.selected
		}
	}
	split_button_sync_checks(g, d)
	Popup_Menu_Open(g, d.popup)
	d.open = true
	invalidate(g, id, Dirty_Flags{.Visual})
}

split_button_close :: proc(g: ^GUI, id: Widget_ID) {
	d := split_button_data(g, id)
	if d == nil do return
	if d.popup != INVALID_WIDGET_ID do Popup_Menu_Close(g, d.popup)
	if !d.open do return
	d.open = false
	invalidate(g, id, Dirty_Flags{.Visual})
}

split_button_popup_owner :: proc(g: ^GUI, popup: Widget_ID) -> Widget_ID {
	pw := Widget_Get(g, popup)
	if pw == nil do return INVALID_WIDGET_ID
	#partial switch d in pw.data {
	case Popup_Menu_Data:
		return d.owner
	}
	return INVALID_WIDGET_ID
}

split_button_popup_selected :: proc(g: ^GUI, popup: Widget_ID, index: int) {
	owner := split_button_popup_owner(g, popup)
	if owner == INVALID_WIDGET_ID do return
	d := split_button_data(g, owner)
	if d == nil || index < 0 || index >= len(d.items) do return
	d.selected = index
	d.open = false
	split_button_sync_checks(g, d)
	invalidate(g, owner, Dirty_Flags{.Visual})
}

destroy_split_button :: proc(g: ^GUI, id: Widget_ID, w: ^Widget) {
	d := split_button_data(g, id)
	if d == nil || d.popup == INVALID_WIDGET_ID do return
	if Widget_Alive(g, d.popup) do Widget_Free(g, d.popup)
	d.popup = INVALID_WIDGET_ID
}

measure_split_button :: proc(g: ^GUI, id: Widget_ID, w: ^Widget) -> Vec2 {
	d := split_button_data(g, id)
	if d == nil do return Vec2{}
	style := resolved_style(g, w)
	margin := style.box.content_margin
	size := text_measure(g, style.text, d.text, 0)
	return Vec2{
		size.x + SPLIT_BUTTON_MENU_W + margin[0] + margin[2] + 8,
		max(size.y, SPLIT_BUTTON_MIN_H) + margin[1] + margin[3],
	}
}

// split_button_menu_rect is the menu region on the right of the button.
split_button_menu_rect :: proc(g: ^GUI, w: ^Widget) -> Rect {
	style := resolved_style(g, w)
	border := style.box.border_width[2]
	width := SPLIT_BUTTON_MENU_W + border
	return Rect{x = w.rect.x + w.rect.w - width, y = w.rect.y, w = width, h = w.rect.h}
}

click_split_button :: proc(g: ^GUI, id: Widget_ID, w: ^Widget) {
	d := split_button_data(g, id)
	if d == nil do return
	if split_button_is_open(g, id) {
		split_button_close(g, id)
		return
	}
	if rect_contains(split_button_menu_rect(g, w), g.pointer.x, g.pointer.y) {
		split_button_open(g, id)
		return
	}
	if d.on_pressed != nil {
		d.on_pressed(g, id)
		return
	}
	split_button_open(g, id)
}

draw_split_button :: proc(g: ^GUI, id: Widget_ID, w: ^Widget, content: Rect) {
	_ = content
	#partial switch d in w.data {
	case Split_Button_Data:
		style := resolved_style(g, w)
		ink := resolved_text_colour(g, id, w)
		rect := w.rect
		border := style.box.border_width

		menu := split_button_menu_rect(g, w)
		seam_x := menu.x

		// The seam sits on the theme border colour so it reads as the same
		// line weight and colour as the outline in every theme.
		seam := style.box.border_color[0]
		if seam.a <= 0 do seam = Scale_Colour(ink, 0.35)
		seam_h := max(0, rect.h - border[1] - border[3])
		draw_rect(g, Rect{x = seam_x, y = rect.y + border[1], w = 1, h = seam_h}, seam, 0)

		label := Rect {
			x = rect.x + border[0],
			y = rect.y,
			w = max(0, seam_x - (rect.x + border[0])),
			h = rect.h,
		}
		draw_text(g, style.text, d.text, label, ink)

		split_button_draw_glyph(g, menu, ink)
	}
}

split_button_draw_glyph :: proc(g: ^GUI, rect: Rect, colour: Colour) {
	cx := rect.x + rect.w * 0.5
	cy := rect.y + rect.h * 0.5
	dot := f32(1.6)
	gap := f32(3.2)
	for k in -1 ..= 1 {
		draw_rect(
			g,
			Rect{x = cx - dot * 0.5, y = cy + f32(k) * gap - dot * 0.5, w = dot, h = dot},
			colour,
			0,
		)
	}
}
