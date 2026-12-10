package Widgets

import "core:log"
import virt "core:mem/virtual"

//* The asset grid is the Asset Browser's icon view, the counterpart of a
//* content browser's tile grid: a wrapping grid of file tiles, each a document
//* glyph with a type-coloured badge plus the name underneath.
//*
//* The grid owns its selection and wheel scroll, so the editor polls
//* `asset_grid_selected` instead of pooling a button per row. Entries are
//* borrowed from the caller and must stay alive until `asset_grid_clear`.

ASSET_GRID_TILE_W :: 92
ASSET_GRID_TILE_H :: 80
ASSET_GRID_ICON_W :: 38
ASSET_GRID_ICON_H :: 46
ASSET_GRID_BADGE_H :: 13
ASSET_GRID_PAD :: 8
ASSET_GRID_GAP :: 6
ASSET_GRID_NAME_H :: 16
ASSET_GRID_WHEEL_TILES :: 3

ASSET_KIND_BADGES := [Asset_Kind]string {
	.File     = "FILE",
	.Model    = "MDL",
	.Mesh     = "MSH",
	.Texture  = "TEX",
	.Material = "MAT",
	.Scene    = "GLTF",
	.Script   = "LUA",
	.Folder   = "DIR",
}

//* The tile accent, authored in sRGB like every other UI colour.
asset_kind_colour :: proc(kind: Asset_Kind) -> Colour {
	switch kind {
	case .Model:    return RGBA(0.35, 0.62, 1.00, 1)
	case .Mesh:     return RGBA(0.30, 0.80, 0.72, 1)
	case .Texture:  return RGBA(0.95, 0.62, 0.25, 1)
	case .Material: return RGBA(0.72, 0.48, 0.95, 1)
	case .Scene:    return RGBA(0.45, 0.85, 0.40, 1)
	case .Script:   return RGBA(0.95, 0.85, 0.30, 1)
	case .Folder:   return RGBA(0.85, 0.72, 0.35, 1)
	case .File:
	}
	return RGBA(0.55, 0.58, 0.64, 1)
}

Make_Asset_Grid :: proc(g: ^GUI, parent: Widget_ID, opts: Asset_Grid_Opts) -> Widget_ID {
	kind_register(g, .AssetGrid, asset_grid_kind())
	id := New_Widget(g, .AssetGrid, parent, base_widget_opts(opts.Base_Opts))
	w := Widget_Get(g, id)

	state, err := virt.new(&g.arena, Asset_Grid_State)
	if err != nil {
		log.panicf("the state of the asset grid could not be made: %v", err)
	}
	state^ = Asset_Grid_State{}
	state.entries = make([dynamic]Asset_Grid_Entry, 0, 32, virt.arena_allocator(&g.arena))
	state.selected = -1
	w.data = Asset_Grid_Data{state = state}
	return id
}

asset_grid_kind :: proc() -> Widget_Kind {
	return Widget_Kind {
		draw = draw_asset_grid,
		click = click_asset_grid,
		pointer = pointer_asset_grid,
		style = Style {
			box = StyleBox {
				bg_color = RGBA(0, 0, 0, 0),
			},
		},
		theme_name = "AssetGrid",
	}
}

asset_grid_data :: proc(g: ^GUI, id: Widget_ID) -> ^Asset_Grid_Data {
	w := Widget_Get(g, id)
	if w == nil {return nil}
	#partial switch &d in w.data {
	case Asset_Grid_Data:
		return &d
	}
	return nil
}

asset_grid_clear :: proc(g: ^GUI, id: Widget_ID) {
	d := asset_grid_data(g, id)
	if d == nil || d.state == nil {return}
	clear(&d.state.entries)
	d.state.selected = -1
	d.state.scroll = 0
	invalidate(g, id, Dirty_Flags{.Visual})
}

asset_grid_add :: proc(g: ^GUI, id: Widget_ID, name: string, kind: Asset_Kind) {
	d := asset_grid_data(g, id)
	if d == nil || d.state == nil {return}
	append(&d.state.entries, Asset_Grid_Entry{name = name, kind = kind})
	invalidate(g, id, Dirty_Flags{.Visual})
}

asset_grid_count :: proc(g: ^GUI, id: Widget_ID) -> int {
	d := asset_grid_data(g, id)
	if d == nil || d.state == nil {return 0}
	return len(d.state.entries)
}

asset_grid_selected :: proc(g: ^GUI, id: Widget_ID) -> int {
	d := asset_grid_data(g, id)
	if d == nil || d.state == nil {return -1}
	return d.state.selected
}

// asset_grid_hit returns the entry index under a point in the widget's
// coordinate space, or -1. Drag-and-drop uses it to start a place from the
// tile that was pressed, even before the grid's click selects it.
asset_grid_hit :: proc(g: ^GUI, id: Widget_ID, p: Vec2) -> int {
	d := asset_grid_data(g, id)
	if d == nil || d.state == nil {return -1}
	w := Widget_Get(g, id)
	if w == nil {return -1}
	content := asset_grid_content(g, w)
	cols := asset_grid_columns(content)
	return asset_grid_index_at(content, cols, d.state.scroll, p, len(d.state.entries))
}

asset_grid_set_selected :: proc(g: ^GUI, id: Widget_ID, index: int) {
	d := asset_grid_data(g, id)
	if d == nil || d.state == nil {return}
	if index < 0 || index >= len(d.state.entries) {
		d.state.selected = -1
	} else {
		d.state.selected = index
	}
	invalidate(g, id, Dirty_Flags{.Visual})
}

//* Scrolls the smallest amount that brings `index` fully into view.
asset_grid_scroll_to :: proc(g: ^GUI, id: Widget_ID, index: int) {
	d := asset_grid_data(g, id)
	if d == nil || d.state == nil {return}
	w := Widget_Get(g, id)
	if w == nil {return}
	if index < 0 || index >= len(d.state.entries) {return}

	content := asset_grid_content(g, w)
	cols := asset_grid_columns(content)
	if cols < 1 {return}
	row := index / cols
	top := f32(row) * f32(ASSET_GRID_TILE_H + ASSET_GRID_GAP)
	bottom := top + f32(ASSET_GRID_TILE_H)
	if top < d.state.scroll {
		d.state.scroll = top
	} else if bottom > d.state.scroll + content.h {
		d.state.scroll = bottom - content.h
	}
	invalidate(g, id, Dirty_Flags{.Visual})
}

asset_grid_content :: proc(g: ^GUI, w: ^Widget) -> Rect {
	return content_rect_with(w.rect, resolved_style(g, w).box.content_margin)
}

asset_grid_columns :: proc(content: Rect) -> int {
	step := f32(ASSET_GRID_TILE_W + ASSET_GRID_GAP)
	if step <= 0 || content.w <= 0 {return 1}
	cols := int((content.w + f32(ASSET_GRID_GAP)) / step)
	return max(cols, 1)
}

asset_grid_tile :: proc(content: Rect, cols, index: int, scroll: f32) -> Rect {
	col := index % cols
	row := index / cols
	return Rect {
		x = content.x + f32(col) * f32(ASSET_GRID_TILE_W + ASSET_GRID_GAP),
		y = content.y - scroll + f32(row) * f32(ASSET_GRID_TILE_H + ASSET_GRID_GAP),
		w = f32(ASSET_GRID_TILE_W),
		h = f32(ASSET_GRID_TILE_H),
	}
}

asset_grid_index_at :: proc(content: Rect, cols: int, scroll: f32, p: Vec2, count: int) -> int {
	if cols < 1 || p.x < content.x || p.y < content.y - scroll {return -1}
	step_x := f32(ASSET_GRID_TILE_W + ASSET_GRID_GAP)
	step_y := f32(ASSET_GRID_TILE_H + ASSET_GRID_GAP)
	local_x := p.x - content.x
	local_y := p.y - (content.y - scroll)
	col := int(local_x / step_x)
	row := int(local_y / step_y)
	if col < 0 || col >= cols || row < 0 {return -1}
	// A press in the gutter between two tiles selects nothing.
	if local_x - f32(col) * step_x > f32(ASSET_GRID_TILE_W) {return -1}
	if local_y - f32(row) * step_y > f32(ASSET_GRID_TILE_H) {return -1}
	index := row * cols + col
	if index < 0 || index >= count {return -1}
	return index
}

click_asset_grid :: proc(g: ^GUI, id: Widget_ID, w: ^Widget) {
	d := asset_grid_data(g, id)
	if d == nil || d.state == nil {return}

	content := asset_grid_content(g, w)
	cols := asset_grid_columns(content)
	index := asset_grid_index_at(content, cols, d.state.scroll, g.pointer, len(d.state.entries))
	if index < 0 {return}
	d.state.selected = index
	signal_item_selected(g, id, index)
	invalidate(g, id, Dirty_Flags{.Visual})
}

pointer_asset_grid :: proc(g: ^GUI, id: Widget_ID, w: ^Widget, e: Pointer_Event) {
	if e.kind != .Wheel {return}
	d := asset_grid_data(g, id)
	if d == nil || d.state == nil {return}

	content := asset_grid_content(g, w)
	cols := asset_grid_columns(content)
	rows := (len(d.state.entries) + cols - 1) / cols
	total := f32(rows) * f32(ASSET_GRID_TILE_H + ASSET_GRID_GAP) - f32(ASSET_GRID_GAP)
	delta := e.amount * f32(ASSET_GRID_TILE_H + ASSET_GRID_GAP) * f32(ASSET_GRID_WHEEL_TILES)
	if !wheel_scroll(&d.state.scroll, delta, total, content.h) {return}

	invalidate(g, id, Dirty_Flags{.Visual})
	Event_Handled(g)
}

draw_asset_grid :: proc(g: ^GUI, id: Widget_ID, w: ^Widget, content: Rect) {
	d := asset_grid_data(g, id)
	if d == nil || d.state == nil {return}

	st := d.state
	style := resolved_style(g, w)
	colour := resolved_text_colour(g, id, w)
	cols := asset_grid_columns(content)
	if cols < 1 {return}

	draw_push_clip(g.target, content)
	for entry, i in st.entries {
		tile := asset_grid_tile(content, cols, i, st.scroll)
		if tile.y >= content.y + content.h {break}
		if tile.y + tile.h <= content.y {continue}

		if i == st.selected {
			draw_rect(g, tile, RGBA(0.20, 0.48, 0.92, 0.35), 4)
		} else if .Hovered in w.state {
			draw_rect(g, tile, RGBA(1, 1, 1, 0.06), 4)
		}
		draw_asset_tile(g, style, entry, tile, colour)
	}
	draw_pop_clip(g.target)
}

draw_asset_tile :: proc(g: ^GUI, style: ^Style, entry: Asset_Grid_Entry, tile: Rect, colour: Colour) {
	icon_x := tile.x + (tile.w - f32(ASSET_GRID_ICON_W)) * 0.5
	icon_y := tile.y + f32(ASSET_GRID_PAD)
	page := Rect{x = icon_x, y = icon_y, w = f32(ASSET_GRID_ICON_W), h = f32(ASSET_GRID_ICON_H)}
	draw_rect(g, page, RGBA(0.88, 0.90, 0.94, 1), 3)

	accent := asset_kind_colour(entry.kind)
	banner := Rect {
		x = page.x + 3,
		y = page.y + page.h - f32(ASSET_GRID_BADGE_H) - 3,
		w = page.w - 6,
		h = f32(ASSET_GRID_BADGE_H),
	}
	draw_rect(g, banner, accent, 2)

	badge_style := style.text
	badge_style.size = 10
	badge_style.align = .Center
	badge_style.valign = .Center
	badge_style.overrun = .Ellipsis
	badge_style.clip = true
	draw_text(g, badge_style, ASSET_KIND_BADGES[entry.kind], banner, RGBA(1, 1, 1, 1))

	name_style := style.text
	name_style.align = .Center
	name_style.valign = .Center
	name_style.overrun = .Ellipsis
	name_style.clip = true
	name_rect := Rect {
		x = tile.x,
		y = page.y + page.h + 2,
		w = tile.w,
		h = f32(ASSET_GRID_NAME_H),
	}
	draw_text(g, name_style, entry.name, name_rect, colour)
}
