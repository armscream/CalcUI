package Widgets

import "core:math"

//* The 3D gizmo is the viewport counterpart of the 2D gizmo. It draws its
//* handles in screen space from a world transform and a camera
//* view-projection matrix, and edits that transform while a handle is dragged.
//*
//* The handle set follows Dear ImGuizmo:
//*
//*   Translate  three axis arrows, three plane pads and a screen pad
//*   Rotate     three axis rings and a screen ring
//*   Scale      three axis boxes and a uniform box
//*
//* Snapping is opt-in per drag: hold Ctrl to snap to `snap_translate`,
//* `snap_rotate` (radians) or `snap_scale`. Lines are hard-edged quads, the
//* same path ImGuizmo uses, so they stay crisp at any zoom.

GIZMO3D_AXIS_PIXELS    :: 92.0
GIZMO3D_RING_PIXELS    :: 84.0
GIZMO3D_AXIS_WIDTH     :: 3.0
GIZMO3D_RING_WIDTH     :: 2.0
GIZMO3D_HIT_TOLERANCE  :: 8.0
GIZMO3D_MIN_SCREEN_LEN :: 6.0
GIZMO3D_ARROW_PIXELS   :: 13.0
GIZMO3D_ARROW_HALF     :: 5.5
GIZMO3D_BOX_PIXELS     :: 9.0
GIZMO3D_CENTER_PIXELS  :: 12.0
GIZMO3D_PLANE_SCALE    :: 0.32
GIZMO3D_PLANE_HALF     :: 0.13
GIZMO3D_RING_SEGMENTS  :: 64
GIZMO3D_MIN_SCALE      :: 0.001
GIZMO3D_MAX_SCALE      :: 10000.0

// ============================================================================
// VECTOR / QUATERNION HELPERS
// ============================================================================

gizmo3d_vec3 :: proc(x, y, z: f32) -> Vec3 {
	return Vec3{x, y, z}
}

gizmo3d_add :: proc(a, b: Vec3) -> Vec3 {
	return Vec3{a.x + b.x, a.y + b.y, a.z + b.z}
}

gizmo3d_sub :: proc(a, b: Vec3) -> Vec3 {
	return Vec3{a.x - b.x, a.y - b.y, a.z - b.z}
}

gizmo3d_scale_vec :: proc(a: Vec3, s: f32) -> Vec3 {
	return Vec3{a.x * s, a.y * s, a.z * s}
}

gizmo3d_dot :: proc(a, b: Vec3) -> f32 {
	return a.x * b.x + a.y * b.y + a.z * b.z
}

gizmo3d_cross :: proc(a, b: Vec3) -> Vec3 {
	return Vec3{
		a.y * b.z - a.z * b.y,
		a.z * b.x - a.x * b.z,
		a.x * b.y - a.y * b.x,
	}
}

gizmo3d_length :: proc(a: Vec3) -> f32 {
	return math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z)
}

gizmo3d_normalize :: proc(a: Vec3) -> Vec3 {
	length := gizmo3d_length(a)
	if length <= 1e-8 {return Vec3{0, 0, 0}}
	return Vec3{a.x / length, a.y / length, a.z / length}
}

gizmo3d_normalize_rotation :: proc(rotation: quaternion128) -> quaternion128 {
	length := math.sqrt(
		rotation.x * rotation.x + rotation.y * rotation.y +
		rotation.z * rotation.z + rotation.w * rotation.w,
	)
	if length <= 1e-8 {return quaternion(w = 1, x = 0, y = 0, z = 0)}
	return quaternion(
		w = rotation.w / length,
		x = rotation.x / length,
		y = rotation.y / length,
		z = rotation.z / length,
	)
}

gizmo3d_quat_mul :: proc(a, b: quaternion128) -> quaternion128 {
	return quaternion(
		w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
		x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
		y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
		z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
	)
}

gizmo3d_quat_axis_angle :: proc(axis: Vec3, angle: f32) -> quaternion128 {
	n := gizmo3d_normalize(axis)
	half := angle * 0.5
	s := math.sin(half)
	return quaternion(w = math.cos(half), x = n.x * s, y = n.y * s, z = n.z * s)
}

gizmo3d_quat_rotate :: proc(rotation: quaternion128, v: Vec3) -> Vec3 {
	u := Vec3{rotation.x, rotation.y, rotation.z}
	t := gizmo3d_scale_vec(gizmo3d_cross(u, v), 2)
	return gizmo3d_add(
		gizmo3d_add(v, gizmo3d_scale_vec(t, rotation.w)),
		gizmo3d_cross(u, t),
	)
}

gizmo3d_wrap_angle :: proc(angle: f32) -> f32 {
	two_pi := f32(math.PI * 2)
	return angle - two_pi * math.floor((angle + f32(math.PI)) / two_pi)
}

gizmo3d_snap :: proc(value, step: f32) -> f32 {
	if step <= 0 {return value}
	return math.round(value / step) * step
}

gizmo3d_clamp_scale :: proc(value: f32) -> f32 {
	sign := value < 0 ? f32(-1) : f32(1)
	return sign * clamp(abs(value), f32(GIZMO3D_MIN_SCALE), f32(GIZMO3D_MAX_SCALE))
}

// ============================================================================
// CONSTRUCTION
// ============================================================================

Make_Gizmo3D :: proc(g: ^GUI, parent: Widget_ID, opts: Gizmo3D_Opts) -> Widget_ID {
	kind_register(g, .Gizmo3D, gizmo3d_kind())
	id := New_Widget(g, .Gizmo3D, parent, base_widget_opts(opts.Base_Opts))
	w := Widget_Get(g, id)
	if w == nil {return id}

	transform := opts.transform
	transform.rotation = gizmo3d_normalize_rotation(transform.rotation)
	if transform.scale.x == 0 && transform.scale.y == 0 && transform.scale.z == 0 {
		transform.scale = Vec3{1, 1, 1}
	}

	axis_pixels := opts.axis_pixels
	if axis_pixels <= 0 {axis_pixels = GIZMO3D_AXIS_PIXELS}
	ring_pixels := opts.ring_pixels
	if ring_pixels <= 0 {ring_pixels = GIZMO3D_RING_PIXELS}

	w.data = Gizmo3D_Data{
		transform       = transform,
		mode            = opts.mode,
		space           = opts.space,
		view_projection = opts.view_projection,
		camera_position = opts.camera_position,
		axis_pixels     = axis_pixels,
		ring_pixels     = ring_pixels,
		snap_translate  = max(opts.snap_translate, 0),
		snap_rotate     = max(opts.snap_rotate, 0),
		snap_scale      = max(opts.snap_scale, 0),
		on_changed      = opts.on_changed,
		on_begin        = opts.on_begin,
		on_end          = opts.on_end,
	}
	w.focus_mode = .All
	return id
}

gizmo3d_kind :: proc() -> Widget_Kind {
	return Widget_Kind{
		draw            = draw_gizmo3d,
		pointer         = pointer_gizmo3d,
		post_update     = post_update_gizmo3d,
		hit_test        = hit_test_gizmo3d,
		interactive     = true,
		theme_name      = "Gizmo3D",
		access_role     = .Custom,
	}
}

gizmo3d_data :: proc(g: ^GUI, id: Widget_ID) -> ^Gizmo3D_Data {
	w := Widget_Get(g, id)
	if w == nil {return nil}
	#partial switch &d in w.data {
	case Gizmo3D_Data:
		return &d
	}
	return nil
}

gizmo3d_transform :: proc(g: ^GUI, id: Widget_ID) -> Gizmo3D_Transform {
	d := gizmo3d_data(g, id)
	if d == nil {return Gizmo3D_Transform{scale = Vec3{1, 1, 1}}}
	return d.transform
}

// gizmo3d_apply_transform replaces the transform without firing on_changed.
// The host uses it to mirror the document back into the widget (undo, an
// inspector edit, a selection change) so the mirror cannot record a command.
gizmo3d_apply_transform :: proc(g: ^GUI, id: Widget_ID, transform: Gizmo3D_Transform) {
	d := gizmo3d_data(g, id)
	if d == nil {return}
	next := transform
	next.rotation = gizmo3d_normalize_rotation(next.rotation)
	next.scale = Vec3{
		gizmo3d_clamp_scale(next.scale.x),
		gizmo3d_clamp_scale(next.scale.y),
		gizmo3d_clamp_scale(next.scale.z),
	}
	if next == d.transform {return}
	d.transform = next
	invalidate(g, id, Dirty_Flags{.Visual})
}

gizmo3d_set_transform :: proc(g: ^GUI, id: Widget_ID, transform: Gizmo3D_Transform) {
	d := gizmo3d_data(g, id)
	if d == nil {return}
	before := d.transform
	gizmo3d_apply_transform(g, id, transform)
	if d.transform == before {return}
	if d.on_changed != nil {d.on_changed(g, id, d.transform)}
}

gizmo3d_set_view :: proc(g: ^GUI, id: Widget_ID, view_projection: [16]f32, camera_position: Vec3) {
	d := gizmo3d_data(g, id)
	if d == nil {return}
	if d.view_projection == view_projection && d.camera_position == camera_position {return}
	d.view_projection = view_projection
	d.camera_position = camera_position
	invalidate(g, id, Dirty_Flags{.Visual})
}

gizmo3d_mode :: proc(g: ^GUI, id: Widget_ID) -> Gizmo3D_Mode {
	d := gizmo3d_data(g, id)
	if d == nil {return .Translate}
	return d.mode
}

gizmo3d_set_mode :: proc(g: ^GUI, id: Widget_ID, mode: Gizmo3D_Mode) {
	d := gizmo3d_data(g, id)
	if d == nil || d.mode == mode {return}
	d.mode = mode
	d.hover = .None
	invalidate(g, id, Dirty_Flags{.Visual})
}

gizmo3d_space :: proc(g: ^GUI, id: Widget_ID) -> Gizmo3D_Space {
	d := gizmo3d_data(g, id)
	if d == nil {return .World}
	return d.space
}

gizmo3d_set_space :: proc(g: ^GUI, id: Widget_ID, space: Gizmo3D_Space) {
	d := gizmo3d_data(g, id)
	if d == nil || d.space == space {return}
	d.space = space
	d.hover = .None
	invalidate(g, id, Dirty_Flags{.Visual})
}

gizmo3d_is_active :: proc(g: ^GUI, id: Widget_ID) -> bool {
	d := gizmo3d_data(g, id)
	return d != nil && d.active != .None
}

// ============================================================================
// PROJECTION AND LAYOUT
// ============================================================================

Gizmo3D_Projected :: struct {
	screen: Vec2,
	depth:  f32,
	valid:  bool,
}

gizmo3d_project :: proc(d: ^Gizmo3D_Data, content: Rect, p: Vec3) -> Gizmo3D_Projected {
	m := d.view_projection
	x := m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12]
	y := m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13]
	z := m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14]
	w := m[3] * p.x + m[7] * p.y + m[11] * p.z + m[15]
	if w <= 1e-5 {return {}}
	return Gizmo3D_Projected{
		screen = Vec2{
			content.x + (x / w * 0.5 + 0.5) * content.w,
			content.y + (0.5 - y / w * 0.5) * content.h,
		},
		depth = z / w,
		valid = true,
	}
}

Gizmo3D_Layout :: struct {
	pivot:  Vec2,
	valid:  bool,
	axes:   [3]Vec3,
	shown:  [3]bool,
	ppi:    [3]f32,
	length: [3]f32,
	world:  [3]Vec3,
	tip:    [3]Vec2,
	dir:    [3]Vec2,
}

gizmo3d_layout :: proc(d: ^Gizmo3D_Data, content: Rect) -> (out: Gizmo3D_Layout) {
	pivot := gizmo3d_project(d, content, d.transform.position)
	if !pivot.valid {return}
	out.pivot = pivot.screen
	out.valid = true

	if d.space == .Local {
		out.axes = [3]Vec3{
			gizmo3d_quat_rotate(d.transform.rotation, Vec3{1, 0, 0}),
			gizmo3d_quat_rotate(d.transform.rotation, Vec3{0, 1, 0}),
			gizmo3d_quat_rotate(d.transform.rotation, Vec3{0, 0, 1}),
		}
	} else {
		out.axes = [3]Vec3{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}
	}

	for axis, i in out.axes {
		unit := gizmo3d_project(d, content, gizmo3d_add(d.transform.position, axis))
		if !unit.valid do continue
		ppi := vec2_length(vec2_sub(unit.screen, out.pivot))
		if ppi < 0.05 do continue
		out.ppi[i] = ppi
		out.length[i] = d.axis_pixels / ppi
		out.world[i] = gizmo3d_add(d.transform.position, gizmo3d_scale_vec(axis, out.length[i]))
		tip := gizmo3d_project(d, content, out.world[i])
		if !tip.valid do continue
		delta := vec2_sub(tip.screen, out.pivot)
		if vec2_length(delta) < GIZMO3D_MIN_SCREEN_LEN do continue
		out.shown[i] = true
		out.tip[i] = tip.screen
		out.dir[i] = vec2_scale(delta, 1 / vec2_length(delta))
	}
	return
}

// ============================================================================
// DRAW
// ============================================================================

gizmo3d_colour :: proc(g: ^GUI, w: ^Widget, name: string, fallback: Colour) -> Colour {
	colour := theme_color(g, w, name)
	if colour.a > 0 {return colour}
	return fallback
}

gizmo3d_highlight :: proc(colour: Colour) -> Colour {
	return RGBA(
		min(colour.r + 0.22, 1),
		min(colour.g + 0.22, 1),
		min(colour.b + 0.22, 1),
		colour.a,
	)
}

gizmo3d_handle_colour :: proc(
	base: Colour,
	d: ^Gizmo3D_Data,
	handle: Gizmo3D_Handle,
) -> Colour {
	if d.active == handle || d.hover == handle {return gizmo3d_highlight(base)}
	return base
}

gizmo3d_cursor :: proc(handle: Gizmo3D_Handle, active: bool) -> Cursor {
	if handle == .None {return .Default}
	return active ? .Grabbing : .Grab
}

gizmo3d_line :: proc(g: ^GUI, a, b: Vec2, width: f32, colour: Colour) {
	draw_thick_line(g.target, {a.x, a.y}, {b.x, b.y}, width, colour, g.atlas_texture)
}

gizmo3d_square :: proc(g: ^GUI, centre: Vec2, half: f32, colour: Colour) {
	draw_rect(
		g,
		Rect{x = centre.x - half, y = centre.y - half, w = half * 2, h = half * 2},
		colour,
		2,
	)
}

gizmo3d_arrow :: proc(g: ^GUI, tip, dir: Vec2, colour: Colour) {
	back := Vec2{
		x = tip.x - dir.x * GIZMO3D_ARROW_PIXELS,
		y = tip.y - dir.y * GIZMO3D_ARROW_PIXELS,
	}
	side := Vec2{
		x = -dir.y * GIZMO3D_ARROW_HALF,
		y = dir.x * GIZMO3D_ARROW_HALF,
	}
	draw_polygon(g.target, [][2]f32{
		{tip.x, tip.y},
		{back.x + side.x, back.y + side.y},
		{back.x - side.x, back.y - side.y},
	}, colour, g.atlas_texture)
}

gizmo3d_axis_colour :: proc(
	g: ^GUI,
	w: ^Widget,
	d: ^Gizmo3D_Data,
	axis: int,
) -> Colour {
	colour: Colour
	switch axis {
	case 0:
		colour = gizmo3d_colour(g, w, "x_axis", RGBA(0.92, 0.28, 0.32, 1))
	case 1:
		colour = gizmo3d_colour(g, w, "y_axis", RGBA(0.34, 0.82, 0.40, 1))
	case:
		colour = gizmo3d_colour(g, w, "z_axis", RGBA(0.34, 0.58, 0.96, 1))
	}

	handle := Gizmo3D_Handle.None
	switch d.mode {
	case .Translate:
		handles := [3]Gizmo3D_Handle{.Move_X, .Move_Y, .Move_Z}
		handle = handles[axis]
	case .Rotate:
		handles := [3]Gizmo3D_Handle{.Rotate_X, .Rotate_Y, .Rotate_Z}
		handle = handles[axis]
	case .Scale:
		handles := [3]Gizmo3D_Handle{.Scale_X, .Scale_Y, .Scale_Z}
		handle = handles[axis]
	}
	return gizmo3d_handle_colour(colour, d, handle)
}

draw_gizmo3d :: proc(g: ^GUI, id: Widget_ID, w: ^Widget, content: Rect) {
	d := gizmo3d_data(g, id)
	if d == nil || content.w <= 1 || content.h <= 1 {return}

	layout := gizmo3d_layout(d, content)
	if !layout.valid {return}

	switch d.mode {
	case .Translate:
		gizmo3d_draw_translate(g, w, d, content, layout)
	case .Rotate:
		gizmo3d_draw_rotate(g, w, d, content, layout)
	case .Scale:
		gizmo3d_draw_scale(g, w, d, layout)
	}

	// While a translate drag is live, draw the path the pivot has travelled:
	// a line from the drag-start origin to the current origin, capped with an
	// arrowhead, the same guide ImGuizmo shows.
	if d.mode == .Translate {
		#partial switch d.active {
		case .Move_X, .Move_Y, .Move_Z,
		     .Move_Plane_XY, .Move_Plane_XZ, .Move_Plane_YZ,
		     .Move_Screen:
			gizmo3d_draw_drag_guide(g, w, d, content)
		}
	}
}

@(private)
gizmo3d_draw_drag_guide :: proc(
	g: ^GUI,
	w: ^Widget,
	d: ^Gizmo3D_Data,
	content: Rect,
) {
	start := gizmo3d_project(d, content, d.drag_transform.position)
	now := gizmo3d_project(d, content, d.transform.position)
	if !start.valid || !now.valid {return}
	delta := vec2_sub(now.screen, start.screen)
	length := vec2_length(delta)
	if length < 2 {return}
	dir := vec2_scale(delta, 1 / length)

	axis := gizmo3d_axis_of(d.active)
	colour: Colour
	if axis >= 0 {
		colour = gizmo3d_axis_colour(g, w, d, axis)
	} else {
		colour = gizmo3d_colour(g, w, "drag_guide", RGBA(0.95, 0.95, 0.95, 0.9))
	}

	gizmo3d_line(g, start.screen, now.screen, 3, colour)
	gizmo3d_square(g, start.screen, 3, colour)
	gizmo3d_arrow(g, now.screen, dir, colour)
}

gizmo3d_draw_translate :: proc(
	g: ^GUI,
	w: ^Widget,
	d: ^Gizmo3D_Data,
	content: Rect,
	layout: Gizmo3D_Layout,
) {
	for i in 0 ..< 3 {
		if !layout.shown[i] do continue
		colour := gizmo3d_axis_colour(g, w, d, i)
		gizmo3d_line(g, layout.pivot, layout.tip[i], GIZMO3D_AXIS_WIDTH, colour)
		gizmo3d_arrow(g, layout.tip[i], layout.dir[i], colour)
	}

	plane := gizmo3d_colour(g, w, "plane", RGBA(0.72, 0.76, 0.84, 0.45))
	pairs := [3][2]int{{0, 1}, {0, 2}, {1, 2}}
	handles := [3]Gizmo3D_Handle{.Move_Plane_XY, .Move_Plane_XZ, .Move_Plane_YZ}
	for pair, p in pairs {
		if !layout.shown[pair[0]] || !layout.shown[pair[1]] do continue
		colour := gizmo3d_handle_colour(plane, d, handles[p])
		gizmo3d_draw_plane_pad(g, d, content, layout, pair[0], pair[1], colour)
	}

	screen := gizmo3d_handle_colour(
		gizmo3d_colour(g, w, "move", RGBA(0.92, 0.94, 0.98, 1)),
		d,
		.Move_Screen,
	)
	gizmo3d_square(g, layout.pivot, f32(GIZMO3D_CENTER_PIXELS * 0.5), screen)
}

gizmo3d_draw_plane_pad :: proc(
	g: ^GUI,
	d: ^Gizmo3D_Data,
	content: Rect,
	layout: Gizmo3D_Layout,
	a, b: int,
	colour: Colour,
) {
	axis_a := layout.axes[a]
	axis_b := layout.axes[b]
	half := max(layout.length[a], layout.length[b]) * GIZMO3D_PLANE_HALF
	centre := gizmo3d_add(
		d.transform.position,
		gizmo3d_add(
			gizmo3d_scale_vec(axis_a, layout.length[a] * GIZMO3D_PLANE_SCALE),
			gizmo3d_scale_vec(axis_b, layout.length[b] * GIZMO3D_PLANE_SCALE),
		),
	)

	points: [4][2]f32
	signs := [4][2]f32{{-1, -1}, {1, -1}, {1, 1}, {-1, 1}}
	for sign, i in signs {
		world := gizmo3d_add(
			centre,
			gizmo3d_add(
				gizmo3d_scale_vec(axis_a, sign[0] * half),
				gizmo3d_scale_vec(axis_b, sign[1] * half),
			),
		)
		p := gizmo3d_project(d, content, world)
		if !p.valid {return}
		points[i] = {p.screen.x, p.screen.y}
	}
	draw_polygon(g.target, points[:], colour, g.atlas_texture)
}

gizmo3d_draw_rotate :: proc(
	g: ^GUI,
	w: ^Widget,
	d: ^Gizmo3D_Data,
	content: Rect,
	layout: Gizmo3D_Layout,
) {
	handles := [3]Gizmo3D_Handle{.Rotate_X, .Rotate_Y, .Rotate_Z}
	for axis in 0 ..< 3 {
		ppi := max(layout.ppi[(axis + 1) % 3], layout.ppi[(axis + 2) % 3])
		if ppi <= 0.05 do continue
		radius := d.ring_pixels / ppi
		colour := gizmo3d_handle_colour(gizmo3d_axis_colour(g, w, d, axis), d, handles[axis])
		u := layout.axes[(axis + 1) % 3]
		v := layout.axes[(axis + 2) % 3]

		previous: Vec2
		previous_ok := false
		for i in 0 ..= GIZMO3D_RING_SEGMENTS {
			angle := 2 * f32(math.PI) * f32(i) / f32(GIZMO3D_RING_SEGMENTS)
			offset := gizmo3d_add(
				gizmo3d_scale_vec(u, math.cos(angle) * radius),
				gizmo3d_scale_vec(v, math.sin(angle) * radius),
			)
			p := gizmo3d_project(d, content, gizmo3d_add(d.transform.position, offset))
			if !p.valid {
				previous_ok = false
				continue
			}
			if previous_ok do gizmo3d_line(g, previous, p.screen, GIZMO3D_RING_WIDTH, colour)
			previous = p.screen
			previous_ok = true
		}
	}

	screen := gizmo3d_handle_colour(
		gizmo3d_colour(g, w, "rotate", RGBA(0.36, 0.64, 1, 1)),
		d,
		.Rotate_Screen,
	)
	previous: Vec2
	for i in 0 ..= GIZMO3D_RING_SEGMENTS {
		angle := 2 * f32(math.PI) * f32(i) / f32(GIZMO3D_RING_SEGMENTS)
		p := Vec2{
			x = layout.pivot.x + math.cos(angle) * d.ring_pixels,
			y = layout.pivot.y + math.sin(angle) * d.ring_pixels,
		}
		if i > 0 do gizmo3d_line(g, previous, p, GIZMO3D_RING_WIDTH, screen)
		previous = p
	}
}

gizmo3d_draw_scale :: proc(
	g: ^GUI,
	w: ^Widget,
	d: ^Gizmo3D_Data,
	layout: Gizmo3D_Layout,
) {
	for i in 0 ..< 3 {
		if !layout.shown[i] do continue
		colour := gizmo3d_axis_colour(g, w, d, i)
		gizmo3d_line(g, layout.pivot, layout.tip[i], GIZMO3D_AXIS_WIDTH, colour)
		gizmo3d_square(g, layout.tip[i], f32(GIZMO3D_BOX_PIXELS * 0.5), colour)
	}

	uniform := gizmo3d_handle_colour(
		gizmo3d_colour(g, w, "scale", RGBA(0.94, 0.76, 0.28, 1)),
		d,
		.Scale_Uniform,
	)
	gizmo3d_square(g, layout.pivot, f32(GIZMO3D_CENTER_PIXELS * 0.5), uniform)
}

// ============================================================================
// HIT TEST
// ============================================================================

gizmo3d_distance_to_segment :: proc(p, a, b: Vec2) -> f32 {
	ab := vec2_sub(b, a)
	length_sq := ab.x * ab.x + ab.y * ab.y
	if length_sq <= 1e-8 {return vec2_length(vec2_sub(p, a))}
	t := clamp(((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / length_sq, 0, 1)
	closest := Vec2{a.x + ab.x * t, a.y + ab.y * t}
	return vec2_length(vec2_sub(p, closest))
}

gizmo3d_cross_2d :: proc(p, a, b: Vec2) -> f32 {
	return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
}

gizmo3d_point_in_quad :: proc(p, a, b, c, d: Vec2) -> bool {
	c1 := gizmo3d_cross_2d(p, a, b)
	c2 := gizmo3d_cross_2d(p, b, c)
	c3 := gizmo3d_cross_2d(p, c, d)
	c4 := gizmo3d_cross_2d(p, d, a)
	negative := c1 < 0 || c2 < 0 || c3 < 0 || c4 < 0
	positive := c1 > 0 || c2 > 0 || c3 > 0 || c4 > 0
	return !(negative && positive)
}

gizmo3d_plane_pad_points :: proc(
	d: ^Gizmo3D_Data,
	content: Rect,
	layout: Gizmo3D_Layout,
	a, b: int,
) -> (points: [4][2]f32, ok: bool) {
	axis_a := layout.axes[a]
	axis_b := layout.axes[b]
	half := max(layout.length[a], layout.length[b]) * GIZMO3D_PLANE_HALF
	centre := gizmo3d_add(
		d.transform.position,
		gizmo3d_add(
			gizmo3d_scale_vec(axis_a, layout.length[a] * GIZMO3D_PLANE_SCALE),
			gizmo3d_scale_vec(axis_b, layout.length[b] * GIZMO3D_PLANE_SCALE),
		),
	)
	signs := [4][2]f32{{-1, -1}, {1, -1}, {1, 1}, {-1, 1}}
	for sign, i in signs {
		world := gizmo3d_add(
			centre,
			gizmo3d_add(
				gizmo3d_scale_vec(axis_a, sign[0] * half),
				gizmo3d_scale_vec(axis_b, sign[1] * half),
			),
		)
		p := gizmo3d_project(d, content, world)
		if !p.valid do return points, false
		points[i] = {p.screen.x, p.screen.y}
	}
	return points, true
}

gizmo3d_ring_hit :: proc(
	d: ^Gizmo3D_Data,
	content: Rect,
	layout: Gizmo3D_Layout,
	axis: int,
	pos: Vec2,
) -> bool {
	ppi := max(layout.ppi[(axis + 1) % 3], layout.ppi[(axis + 2) % 3])
	if ppi <= 0.05 {return false}
	radius := d.ring_pixels / ppi
	u := layout.axes[(axis + 1) % 3]
	v := layout.axes[(axis + 2) % 3]

	previous: Vec2
	previous_ok := false
	for i in 0 ..= GIZMO3D_RING_SEGMENTS {
		angle := 2 * f32(math.PI) * f32(i) / f32(GIZMO3D_RING_SEGMENTS)
		offset := gizmo3d_add(
			gizmo3d_scale_vec(u, math.cos(angle) * radius),
			gizmo3d_scale_vec(v, math.sin(angle) * radius),
		)
		p := gizmo3d_project(d, content, gizmo3d_add(d.transform.position, offset))
		if !p.valid {
			previous_ok = false
			continue
		}
		if previous_ok && gizmo3d_distance_to_segment(pos, previous, p.screen) <= GIZMO3D_HIT_TOLERANCE {
			return true
		}
		previous = p.screen
		previous_ok = true
	}
	return false
}

gizmo3d_handle_at :: proc(
	d: ^Gizmo3D_Data,
	content: Rect,
	pos: Vec2,
) -> Gizmo3D_Handle {
	layout := gizmo3d_layout(d, content)
	if !layout.valid {return .None}

	centre := f32(GIZMO3D_CENTER_PIXELS * 0.5) + GIZMO3D_HIT_TOLERANCE * 0.25

	switch d.mode {
	case .Translate:
		if abs(pos.x - layout.pivot.x) <= centre && abs(pos.y - layout.pivot.y) <= centre {
			return .Move_Screen
		}
		handles := [3]Gizmo3D_Handle{.Move_X, .Move_Y, .Move_Z}

		plane_pairs := [3][2]int{{0, 1}, {0, 2}, {1, 2}}
		plane_handles := [3]Gizmo3D_Handle{.Move_Plane_XY, .Move_Plane_XZ, .Move_Plane_YZ}
		for pair, i in plane_pairs {
			if points, ok := gizmo3d_plane_pad_points(d, content, layout, pair[0], pair[1]);
			   ok && gizmo3d_point_in_quad(
				pos,
				Vec2{points[0][0], points[0][1]},
				Vec2{points[1][0], points[1][1]},
				Vec2{points[2][0], points[2][1]},
				Vec2{points[3][0], points[3][1]},
			) {
				return plane_handles[i]
			}
		}

		for i in 0 ..< 3 {
			if !layout.shown[i] do continue
			if gizmo3d_distance_to_segment(pos, layout.pivot, layout.tip[i]) <= GIZMO3D_HIT_TOLERANCE {
				return handles[i]
			}
		}

	case .Rotate:
		if abs(vec2_length(vec2_sub(pos, layout.pivot)) - d.ring_pixels) <= GIZMO3D_HIT_TOLERANCE {
			return .Rotate_Screen
		}
		handles := [3]Gizmo3D_Handle{.Rotate_X, .Rotate_Y, .Rotate_Z}
		for axis in 0 ..< 3 {
			if gizmo3d_ring_hit(d, content, layout, axis, pos) {
				return handles[axis]
			}
		}

	case .Scale:
		if abs(pos.x - layout.pivot.x) <= centre && abs(pos.y - layout.pivot.y) <= centre {
			return .Scale_Uniform
		}
		handles := [3]Gizmo3D_Handle{.Scale_X, .Scale_Y, .Scale_Z}
		for i in 0 ..< 3 {
			if !layout.shown[i] do continue
			if gizmo3d_distance_to_segment(pos, layout.pivot, layout.tip[i]) <= GIZMO3D_HIT_TOLERANCE {
				return handles[i]
			}
		}
	}
	return .None
}

// ============================================================================
// DRAG
// ============================================================================

gizmo3d_solve_screen :: proc(a, b, delta: Vec2) -> (u, v: f32, ok: bool) {
	det := a.x * b.y - a.y * b.x
	if abs(det) <= 1e-6 {return 0, 0, false}
	return (delta.x * b.y - delta.y * b.x) / det, (a.x * delta.y - a.y * delta.x) / det, true
}

gizmo3d_axis_of :: proc(handle: Gizmo3D_Handle) -> int {
	#partial switch handle {
	case .Move_X, .Rotate_X, .Scale_X:
		return 0
	case .Move_Y, .Rotate_Y, .Scale_Y:
		return 1
	case .Move_Z, .Rotate_Z, .Scale_Z:
		return 2
	case:
		return -1
	}
}

gizmo3d_drag :: proc(
	g: ^GUI,
	id: Widget_ID,
	w: ^Widget,
	d: ^Gizmo3D_Data,
	pos: Vec2,
) {
	_ = w
	next := d.transform
	delta := Vec2{pos.x - d.drag_start.x, pos.y - d.drag_start.y}

	#partial switch d.active {
	case .Move_X, .Move_Y, .Move_Z:
		axis_index := gizmo3d_axis_of(d.active)
		if axis_index >= 0 && d.drag_ppi[axis_index] > 0.05 {
			axis := d.drag_axes[axis_index]
			dir := d.drag_dir[axis_index]
			units := (delta.x * dir.x + delta.y * dir.y) / d.drag_ppi[axis_index]
			if d.snap_translate > 0 && .Ctrl in g.mods {
				units = gizmo3d_snap(units, d.snap_translate)
			}
			// Drag from the transform captured at pointer-down so the total
			// pointer delta maps to the total move (not the per-frame delta
			// stacked on the previous result), and from the basis captured
			// with it so the mapping stays linear as the object moves.
			next.position = gizmo3d_add(d.drag_transform.position, gizmo3d_scale_vec(axis, units))
		}

	case .Move_Plane_XY, .Move_Plane_XZ, .Move_Plane_YZ:
		pair: [2]int
		#partial switch d.active {
		case .Move_Plane_XY: pair = {0, 1}
		case .Move_Plane_XZ: pair = {0, 2}
		case .Move_Plane_YZ: pair = {1, 2}
		}
		a := d.drag_axes[pair[0]]
		b := d.drag_axes[pair[1]]
		if d.drag_ppi[pair[0]] > 0.05 && d.drag_ppi[pair[1]] > 0.05 {
			sa := vec2_scale(d.drag_dir[pair[0]], d.drag_ppi[pair[0]])
			sb := vec2_scale(d.drag_dir[pair[1]], d.drag_ppi[pair[1]])
			if u, v, ok := gizmo3d_solve_screen(sa, sb, delta); ok {
				if d.snap_translate > 0 && .Ctrl in g.mods {
					u = gizmo3d_snap(u, d.snap_translate)
					v = gizmo3d_snap(v, d.snap_translate)
				}
				next.position = gizmo3d_add(
					d.drag_transform.position,
					gizmo3d_add(gizmo3d_scale_vec(a, u), gizmo3d_scale_vec(b, v)),
				)
			}
		}

	case .Move_Screen:
		// Move on the pair of world axes with the widest screen spread.
		best_a, best_b := 0, 1
		best := f32(0)
		for i in 0 ..< 3 {
			for j in i + 1 ..< 3 {
				if d.drag_ppi[i] <= 0.05 || d.drag_ppi[j] <= 0.05 do continue
				a := vec2_scale(d.drag_dir[i], d.drag_ppi[i])
				b := vec2_scale(d.drag_dir[j], d.drag_ppi[j])
				det := abs(a.x * b.y - a.y * b.x)
				if det > best {
					best = det
					best_a = i
					best_b = j
				}
			}
		}
		a := vec2_scale(d.drag_dir[best_a], d.drag_ppi[best_a])
		b := vec2_scale(d.drag_dir[best_b], d.drag_ppi[best_b])
		if u, v, ok := gizmo3d_solve_screen(a, b, delta); ok {
			next.position = gizmo3d_add(
				d.drag_transform.position,
				gizmo3d_add(
					gizmo3d_scale_vec(d.drag_axes[best_a], u),
					gizmo3d_scale_vec(d.drag_axes[best_b], v),
				),
			)
		}

	case .Rotate_X, .Rotate_Y, .Rotate_Z:
		axis_index := gizmo3d_axis_of(d.active)
		if axis_index < 0 {return}
		axis := d.drag_axes[axis_index]
		start := Vec2{
			x = d.drag_start.x - d.drag_pivot.x,
			y = d.drag_start.y - d.drag_pivot.y,
		}
		now := Vec2{x = pos.x - d.drag_pivot.x, y = pos.y - d.drag_pivot.y}
		if vec2_length(start) <= 1e-3 || vec2_length(now) <= 1e-3 {return}

		angle := gizmo3d_wrap_angle(math.atan2(now.y, now.x) - math.atan2(start.y, start.x))
		to_camera := gizmo3d_sub(d.camera_position, d.drag_transform.position)
		if gizmo3d_dot(axis, to_camera) < 0 do angle = -angle
		if d.snap_rotate > 0 && .Ctrl in g.mods {
			angle = gizmo3d_snap(angle, d.snap_rotate)
		}
		rotation := gizmo3d_quat_axis_angle(axis, angle)
		if d.space == .Local {
			next.rotation = gizmo3d_quat_mul(d.drag_transform.rotation, rotation)
		} else {
			next.rotation = gizmo3d_quat_mul(rotation, d.drag_transform.rotation)
		}

	case .Rotate_Screen:
		start := Vec2{
			x = d.drag_start.x - d.drag_pivot.x,
			y = d.drag_start.y - d.drag_pivot.y,
		}
		now := Vec2{x = pos.x - d.drag_pivot.x, y = pos.y - d.drag_pivot.y}
		if vec2_length(start) <= 1e-3 || vec2_length(now) <= 1e-3 {return}
		angle := gizmo3d_wrap_angle(math.atan2(now.y, now.x) - math.atan2(start.y, start.x))
		if d.snap_rotate > 0 && .Ctrl in g.mods {
			angle = gizmo3d_snap(angle, d.snap_rotate)
		}
		forward := gizmo3d_sub(d.drag_transform.position, d.camera_position)
		rotation := gizmo3d_quat_axis_angle(forward, angle)
		next.rotation = gizmo3d_quat_mul(rotation, d.drag_transform.rotation)

	case .Scale_X, .Scale_Y, .Scale_Z:
		axis_index := gizmo3d_axis_of(d.active)
		if axis_index < 0 || d.drag_ppi[axis_index] <= 0.05 {return}
		dir := d.drag_dir[axis_index]
		start := Vec2{
			x = d.drag_start.x - d.drag_pivot.x,
			y = d.drag_start.y - d.drag_pivot.y,
		}
		now := Vec2{x = pos.x - d.drag_pivot.x, y = pos.y - d.drag_pivot.y}
		start_units := (start.x * dir.x + start.y * dir.y) / d.drag_ppi[axis_index]
		now_units := (now.x * dir.x + now.y * dir.y) / d.drag_ppi[axis_index]
		if abs(start_units) <= 1e-4 {return}
		factor := now_units / start_units
		if d.snap_scale > 0 && .Ctrl in g.mods {
			factor = gizmo3d_snap(factor, d.snap_scale)
		}
		#partial switch d.active {
		case .Scale_X: next.scale.x = d.drag_transform.scale.x * factor
		case .Scale_Y: next.scale.y = d.drag_transform.scale.y * factor
		case .Scale_Z: next.scale.z = d.drag_transform.scale.z * factor
		}

	case .Scale_Uniform:
		start := vec2_length(Vec2{
			x = d.drag_start.x - d.drag_pivot.x,
			y = d.drag_start.y - d.drag_pivot.y,
		})
		now := vec2_length(Vec2{x = pos.x - d.drag_pivot.x, y = pos.y - d.drag_pivot.y})
		if start <= 1e-4 {return}
		factor := now / start
		if d.snap_scale > 0 && .Ctrl in g.mods {
			factor = gizmo3d_snap(factor, d.snap_scale)
		}
		next.scale = Vec3{
			d.drag_transform.scale.x * factor,
			d.drag_transform.scale.y * factor,
			d.drag_transform.scale.z * factor,
		}

	case .None:
		return
	}

	next.rotation = gizmo3d_normalize_rotation(next.rotation)
	next.scale = Vec3{
		gizmo3d_clamp_scale(next.scale.x),
		gizmo3d_clamp_scale(next.scale.y),
		gizmo3d_clamp_scale(next.scale.z),
	}
	if next == d.transform {return}
	d.transform = next
	invalidate(g, id, Dirty_Flags{.Visual})
	if d.on_changed != nil {d.on_changed(g, id, d.transform)}
}

// ============================================================================
// WIDGET HOOKS
// ============================================================================

pointer_gizmo3d :: proc(g: ^GUI, id: Widget_ID, w: ^Widget, e: Pointer_Event) {
	d := gizmo3d_data(g, id)
	if d == nil {return}
	if e.kind == .Down && e.button != .Left {return}

	switch e.kind {
	case .Down:
		content := content_rect(g, w)
		handle := gizmo3d_handle_at(d, content, e.pos)
		if handle == .None {return}
		d.active = handle
		d.hover = handle
		d.drag_start = e.pos
		d.drag_transform = d.transform
		// Freeze the screen-space basis: ppi (pixels per world unit), axis
		// directions and the pivot. Using the live transform mid-drag feeds
		// the object's own motion back into the mapping and feels uneven.
		if layout := gizmo3d_layout(d, content); layout.valid {
			d.drag_pivot = layout.pivot
			d.drag_axes = layout.axes
			d.drag_ppi = layout.ppi
			d.drag_dir = layout.dir
		}
		Widget_Capture_Pointer(g, id)
		Focus_Set(g, id)
		invalidate(g, id, Dirty_Flags{.Visual})
		Event_Handled(g)
		if d.on_begin != nil {d.on_begin(g, id, handle)}

	case .Move:
		if d.active == .None {
			content := content_rect(g, w)
			handle := gizmo3d_handle_at(d, content, e.pos)
			if handle != d.hover {
				d.hover = handle
				invalidate(g, id, Dirty_Flags{.Visual})
			}
			return
		}
		gizmo3d_drag(g, id, w, d, e.pos)

	case .Up:
		if d.active == .None {return}
		handle := d.active
		d.active = .None
		d.hover = .None
		Widget_Release_Pointer(g)
		invalidate(g, id, Dirty_Flags{.Visual})
		if d.on_end != nil {d.on_end(g, id, handle)}

	case .Wheel:
	}
}

hit_test_gizmo3d :: proc(g: ^GUI, id: Widget_ID, w: ^Widget, pos: Vec2) -> bool {
	d := gizmo3d_data(g, id)
	if d == nil {return false}
	if d.active != .None {return true}
	return gizmo3d_handle_at(d, content_rect(g, w), pos) != .None
}

post_update_gizmo3d :: proc(g: ^GUI, id: Widget_ID, w: ^Widget, dt: f32) {
	_ = dt
	d := gizmo3d_data(g, id)
	if d == nil {return}

	if d.active != .None {
		g.cursor = gizmo3d_cursor(d.active, true)
		return
	}

	if !g.pointer_known {return}
	pointer := window_local_pos(g, id, g.global_pointer)
	handle := Gizmo3D_Handle.None
	if rect_contains(w.rect, pointer.x, pointer.y) {
		handle = gizmo3d_handle_at(d, content_rect(g, w), pointer)
	}
	if handle == d.hover {
		if handle != .None {g.cursor = gizmo3d_cursor(handle, false)}
		return
	}
	d.hover = handle
	invalidate(g, id, Dirty_Flags{.Visual})
	if handle != .None {g.cursor = gizmo3d_cursor(handle, false)}
}
