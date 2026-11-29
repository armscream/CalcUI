//* Renders a scene through the shared software backend and checks the
//* pixels the SDF path is supposed to produce. No window, no GPU.
//*   odin run tools/shot_sdf -- out.ppm
//*   odin run tools/shot_sdf -- verify
//*   odin run tools/shot_sdf -- parity

package main

import "core:fmt"
import "core:log"
import "core:math"
import "core:os"
import "core:strings"
import Backend "../../src/Backend"
import GUI "../../src/GUI"

WIDTH :: 480
HEIGHT :: 420

FONT_DATA :: #load("../../assets/fonts/Roboto-Regular.ttf")

Rect_Check :: struct {
	rect:  GUI.Rect,
	label: string,
}

main :: proc() {
	context.logger = log.create_console_logger()
	defer log.destroy_console_logger(context.logger)

	mode := "shot"
	out := "bin/shot_sdf.ppm"
	for arg in os.args[1:] {
		if arg == "verify" || arg == "--verify" {
			mode = "verify"
		} else if arg == "parity" || arg == "--parity" {
			mode = "parity"
		} else if !strings.has_prefix(arg, "--") {
			out = arg
		}
	}

	switch mode {
	case "verify":
		os.exit(verify_scene())
	case "parity":
		os.exit(parity_scene())
	}

	state := render_once(true)
	defer Backend.software_destroy(state)
	log_stats("shot_sdf")
	if !Backend.software_write_ppm(state, out) {
		log.panicf("could not write %s", out)
	}
	log.infof("wrote %s (%dx%d)", out, state.width, state.height)
}

log_stats :: proc(label: string) {
	s := Backend.Stats_Get()
	log.infof(
		"%s: glass %d, captures %d, backdrop %d px, glass %d px, taps %d, passes %d",
		label,
		s.glass_commands,
		s.capture_points,
		s.backdrop_pixels,
		s.glass_pixels,
		s.glass_taps,
		s.draw_passes,
	)
}

make_backend :: proc(state: ^Backend.Software_State, shapes: bool) -> GUI.Backend {
	return GUI.Backend {
		ctx                    = cast(rawptr)state,
		create                 = Backend.software_create,
		destroy                = Backend.software_destroy,
		resize                 = Backend.software_resize,
		upload_texture         = Backend.software_upload_texture,
		upload_texture_regions = Backend.software_upload_texture_regions,
		destroy_texture        = Backend.software_destroy_texture,
		submit                 = Backend.software_submit,
		submit_target          = Backend.software_submit_target,
		supports_shapes        = shapes,
		supports_backdrop_blur = shapes,
	}
}

render_once :: proc(shapes: bool) -> ^Backend.Software_State {
	state := new(Backend.Software_State)
	backend := make_backend(state, shapes)
	if !GUI.Backend_Create(backend, nil, WIDTH, HEIGHT) {
		log.panic("the software backend could not be made")
	}

	g := GUI.Init_GUI(WIDTH, HEIGHT, backend)
	defer GUI.Shutdown_GUI(g)
	g.scale = 1

	family := GUI.Font_Family_Add(g, "Roboto", FONT_DATA)
	g.default_font_size = 14
	GUI.Font_Warmup(g, GUI.Font_At(g, family, 14))

	build_scene(g)

	GUI.Frame(g)
	GUI.Backend_Submit(backend, &g.draw)
	return state
}

build_scene :: proc(g: ^GUI.GUI) {
	root := GUI.Widget_Get(g, g.root)
	root_style := root.style
	root_style.box.bg_color = BACKGROUND
	GUI.Widget_Set_Style(g, g.root, root_style)

	GUI.Make_Panel(
		g,
		g.root,
		GUI.Panel_Opts {
			Base_Opts = GUI.Base_Opts {
				preset = .Top_Left,
				name = "fill",
				offsets = GUI.Offset{left = 20, top = 20, right = 220, bottom = 140},
				style = GUI.Style {
					box = GUI.StyleBox {
						bg_color = FILL_COLOUR,
						corner_radius = {24, 24, 24, 24},
					},
				},
			},
		},
	)

	GUI.Make_Panel(
		g,
		g.root,
		GUI.Panel_Opts {
			Base_Opts = GUI.Base_Opts {
				preset = .Top_Left,
				name = "border",
				offsets = GUI.Offset{left = 20, top = 160, right = 220, bottom = 280},
				style = GUI.Style {
					box = GUI.StyleBox {
						bg_color = BORDER_FILL,
						border_color = {BORDER_COLOUR, BORDER_COLOUR, BORDER_COLOUR, BORDER_COLOUR},
						border_width = {4, 4, 4, 4},
						corner_radius = {20, 20, 20, 20},
					},
				},
			},
		},
	)

	GUI.Make_Panel(
		g,
		g.root,
		GUI.Panel_Opts {
			Base_Opts = GUI.Base_Opts {
				preset = .Top_Left,
				name = "shadow",
				offsets = GUI.Offset{left = 260, top = 20, right = 460, bottom = 140},
				style = GUI.Style {
					box = GUI.StyleBox {
						bg_color = SHADOW_FILL,
						corner_radius = {18, 18, 18, 18},
						shadow_color = GUI.Colour{0, 0, 0, 0.6},
						shadow_size = 14,
						shadow_offset = {0, 4},
					},
				},
			},
		},
	)

	//* The stripes behind the glass make the blur visible.
	for i in 0 ..< 4 {
		GUI.Make_Panel(
			g,
			g.root,
			GUI.Panel_Opts {
				Base_Opts = GUI.Base_Opts {
				preset = .Top_Left,
					name = fmt.tprintf("stripe_%d", i),
					offsets = GUI.Offset {
						left = 260 + f32(i) * 52,
						top = 190,
						right = 260 + f32(i) * 52 + 26,
						bottom = 290,
					},
					style = GUI.Style {
						box = GUI.StyleBox{bg_color = i % 2 == 0 ? STRIPE_A : STRIPE_B},
					},
				},
			},
		)
	}

	GUI.Make_Panel(
		g,
		g.root,
		GUI.Panel_Opts {
			Base_Opts = GUI.Base_Opts {
				preset = .Top_Left,
				name = "glass",
				offsets = GUI.Offset{left = 300, top = 170, right = 440, bottom = 310},
				style = GUI.Style {
					box = GUI.StyleBox {
						bg_color = GLASS_TINT,
						border_color = {GLASS_BORDER, GLASS_BORDER, GLASS_BORDER, GLASS_BORDER},
						border_width = {1, 1, 1, 1},
						corner_radius = {24, 24, 24, 24},
						backdrop_blur = 12,
						optics = {refraction = 6, dispersion = 1.5, fresnel = 0.5, saturation = 1.15},
					},
				},
			},
		},
	)
	GUI.Make_Panel(
		g,
		g.root,
		GUI.Panel_Opts {
			Base_Opts = GUI.Base_Opts {
				preset = .Top_Left,
				name = "neo",
				offsets = GUI.Offset{left = 20, top = 300, right = 220, bottom = 340},
				style = GUI.Style {
					box = GUI.StyleBox {
						bg_color = NEO_FILL,
						border_width = {2, 2, 2, 2},
						border_color = {NEO_LIGHT, NEO_LIGHT, NEO_DARK, NEO_DARK},
						corner_radius = {20, 20, 20, 20},
					},
				},
			},
		},
	)

	pixels := make([]u8, 32 * 32 * 4)
	defer delete(pixels)
	for y in 0 ..< 32 {
		for x in 0 ..< 32 {
			at := (y * 32 + x) * 4
			colour := x < 16 ? IMAGE_RED : IMAGE_BLUE
			pixels[at + 0] = u8(colour.r * 255)
			pixels[at + 1] = u8(colour.g * 255)
			pixels[at + 2] = u8(colour.b * 255)
			pixels[at + 3] = 255
		}
	}
	texture := GUI.texture_from_pixels(g, pixels, 32, 32)

	GUI.Make_Texture_Rect(
		g,
		g.root,
		GUI.Texture_Rect_Opts {
			Base_Opts = GUI.Base_Opts {
				preset = .Top_Left,
				name = "image",
				offsets = GUI.Offset{left = 20, top = 360, right = 120, bottom = 410},
				style = GUI.Style {
					box = GUI.StyleBox{corner_radius = {16, 16, 16, 16}},
				},
			},
			texture = texture,
		},
	)

	clip_panel := GUI.Make_Panel(
		g,
		g.root,
		GUI.Panel_Opts {
			Base_Opts = GUI.Base_Opts {
				preset = .Top_Left,
				name = "clip_panel",
				clip_contents = .On,
				offsets = GUI.Offset{left = 150, top = 360, right = 210, bottom = 420},
				style = GUI.Style {
					box = GUI.StyleBox{corner_radius = {16, 16, 16, 16}},
				},
			},
		},
	)

	GUI.Make_Texture_Rect(
		g,
		clip_panel,
		GUI.Texture_Rect_Opts {
			Base_Opts = GUI.Base_Opts {
				preset = .Top_Left,
				name = "clipped_image",
				offsets = GUI.Offset{left = 0, top = 0, right = 60, bottom = 60},
			},
			texture = texture,
		},
	)

	GUI.Make_Panel(
		g,
		g.root,
		GUI.Panel_Opts {
			Base_Opts = GUI.Base_Opts {
				preset = .Top_Left,
				name = "spread_shadow",
				offsets = GUI.Offset{left = 230, top = 360, right = 330, bottom = 410},
				style = GUI.Style {
					box = GUI.StyleBox {
						bg_color      = SHADOW_FILL,
						corner_radius = {12, 12, 12, 12},
						shadow_color  = GUI.Colour{0, 0, 0, 0.65},
						shadow_size   = 8,
						shadow_offset = {0, 2},
						shadow_spread = 6,
					},
				},
			},
		},
	)

	GUI.Make_Panel(
		g,
		g.root,
		GUI.Panel_Opts {
			Base_Opts = GUI.Base_Opts {
				preset = .Top_Left,
				name = "inset_shadow",
				offsets = GUI.Offset{left = 340, top = 360, right = 440, bottom = 410},
				style = GUI.Style {
					box = GUI.StyleBox {
						bg_color      = INSET_FILL,
						border_color  = {INSET_BORDER, INSET_BORDER, INSET_BORDER, INSET_BORDER},
						border_width  = {2, 2, 2, 2},
						corner_radius = {12, 12, 12, 12},
						shadow_color  = GUI.Colour{0, 0, 0, 0.6},
						shadow_size   = 8,
						shadow_spread = 4,
						shadow_inset  = true,
					},
				},
			},
		},
	)
}

BACKGROUND :: GUI.Colour{0.07, 0.08, 0.10, 1}
FILL_COLOUR :: GUI.Colour{0.22, 0.55, 0.85, 1}
BORDER_FILL :: GUI.Colour{0.12, 0.13, 0.16, 1}
BORDER_COLOUR :: GUI.Colour{0.90, 0.45, 0.20, 1}
SHADOW_FILL :: GUI.Colour{0.20, 0.24, 0.30, 1}
STRIPE_A :: GUI.Colour{0.65, 0.20, 0.25, 1}
STRIPE_B :: GUI.Colour{0.15, 0.55, 0.45, 1}
GLASS_TINT :: GUI.Colour{0.85, 0.92, 1.0, 0.22}
GLASS_BORDER :: GUI.Colour{0.90, 0.96, 1.0, 0.45}
NEO_FILL :: GUI.Colour{0.32, 0.34, 0.38, 1}
NEO_LIGHT :: GUI.Colour{0.78, 0.80, 0.84, 1}
NEO_DARK :: GUI.Colour{0.10, 0.11, 0.13, 1}
IMAGE_RED :: GUI.Colour{0.78, 0.24, 0.24, 1}
IMAGE_BLUE :: GUI.Colour{0.24, 0.24, 0.78, 1}
INSET_FILL :: GUI.Colour{0.62, 0.65, 0.70, 1}
INSET_BORDER :: GUI.Colour{0.88, 0.90, 0.94, 1}

verify_scene :: proc() -> int {
	state := render_once(true)
	defer Backend.software_destroy(state)
	log_stats("shot_sdf verify")

	failures := 0

	failures += check_corner_is_background(state, {20, 20, 200, 120}, "rounded fill")
	failures += check_pixel(state, 120, 80, FILL_COLOUR, 0.03, "rounded fill centre")
	failures += check_corner_is_background(state, {20, 160, 200, 120}, "rounded border")
	failures += check_pixel(state, 22, 220, BORDER_COLOUR, 0.05, "rounded border edge")
	failures += check_pixel(state, 120, 220, BORDER_FILL, 0.03, "rounded border centre")
	failures += check_pixel(state, 247, 11, BACKGROUND, 0.03, "shadow quad corner")
	failures += check_darker_than(state, 360, 152, BACKGROUND, "shadow below panel")
	failures += check_corner_is_background(state, {300, 170, 140, 140}, "glass")
	failures += check_differs(state, 370, 240, STRIPE_A, 0.03, "glass centre")
	failures += check_corner_is_background(state, {20, 300, 200, 40}, "per-side rounded border")
	failures += check_pixel(state, 60, 301, NEO_LIGHT, 0.04, "per-side top border")
	failures += check_pixel(state, 21, 320, NEO_LIGHT, 0.04, "per-side left border")
	failures += check_pixel(state, 60, 339, NEO_DARK, 0.04, "per-side bottom border")
	failures += check_pixel(state, 219, 320, NEO_DARK, 0.04, "per-side right border")
	failures += check_corner_is_background(state, {20, 360, 100, 50}, "rounded image")
	failures += check_pixel(state, 55, 385, IMAGE_RED, 0.04, "rounded image UV")
	failures += check_corner_is_background(state, {150, 360, 60, 60}, "clipped image")
	failures += check_pixel(state, 170, 390, IMAGE_RED, 0.04, "clipped image UV")
	failures += check_pixel(state, 217, 349, BACKGROUND, 0.04, "spread shadow quad corner")
	failures += check_darker_than(state, 220, 385, BACKGROUND, "spread shadow beside panel")
	failures += check_pixel(state, 341, 385, INSET_BORDER, 0.05, "inset shadow border")
	failures += check_luma_less(state, 345, 385, 390, 385, "inset shadow inner edge")

	if failures == 0 {
		log.info("shot_sdf verify: all checks passed")
		return 0
	}
	log.errorf("shot_sdf verify: %d checks failed", failures)
	return 1
}

check_corner_is_background :: proc(state: ^Backend.Software_State, r: GUI.Rect, label: string) -> int {
	pixel := sample(state, int(r.x) + 2, int(r.y) + 2)
	return check_colour(pixel, BACKGROUND, 0.04, label)
}

check_pixel :: proc(
	state: ^Backend.Software_State,
	x, y: int,
	expected: GUI.Colour,
	tolerance: f32,
	label: string,
) -> int {
	pixel := sample(state, x, y)
	return check_colour(pixel, expected, tolerance, label)
}

check_darker_than :: proc(
	state: ^Backend.Software_State,
	x, y: int,
	reference: GUI.Colour,
	label: string,
) -> int {
	pixel := sample(state, x, y)
	luma := pixel[0] * 0.299 + pixel[1] * 0.587 + pixel[2] * 0.114
	ref := reference.r * 0.299 + reference.g * 0.587 + reference.b * 0.114
	if luma >= ref - 0.005 {
		log.errorf("%s: pixel (%d,%d) was not darker than the background", label, x, y)
		return 1
	}
	return 0
}

check_luma_less :: proc(
	state: ^Backend.Software_State,
	x, y: int,
	other_x, other_y: int,
	label: string,
) -> int {
	edge := sample(state, x, y)
	centre := sample(state, other_x, other_y)
	edge_luma := edge[0] * 0.299 + edge[1] * 0.587 + edge[2] * 0.114
	centre_luma := centre[0] * 0.299 + centre[1] * 0.587 + centre[2] * 0.114
	if edge_luma >= centre_luma - 0.02 {
		log.errorf("%s: pixel (%d,%d) was not darker than (%d,%d)", label, x, y, other_x, other_y)
		return 1
	}
	return 0
}

check_differs :: proc(
	state: ^Backend.Software_State,
	x, y: int,
	reference: GUI.Colour,
	tolerance: f32,
	label: string,
) -> int {
	pixel := sample(state, x, y)
	diff := max(
		abs(pixel[0] - reference.r),
		max(abs(pixel[1] - reference.g), abs(pixel[2] - reference.b)),
	)
	if diff <= tolerance {
		log.errorf("%s: pixel (%d,%d) did not differ from the backdrop", label, x, y)
		return 1
	}
	return 0
}

check_colour :: proc(pixel: [3]f32, expected: GUI.Colour, tolerance: f32, label: string) -> int {
	want := [3]f32{expected.r, expected.g, expected.b}
	if math.abs(pixel[0] - want[0]) > tolerance ||
	   math.abs(pixel[1] - want[1]) > tolerance ||
	   math.abs(pixel[2] - want[2]) > tolerance {
		log.errorf(
			"%s: pixel was %v, wanted %v",
			label,
			pixel,
			want,
		)
		return 1
	}
	return 0
}

sample :: proc(state: ^Backend.Software_State, x, y: int) -> [3]f32 {
	if x < 0 || y < 0 || x >= int(state.width) || y >= int(state.height) {
		return {0, 0, 0}
	}
	at := (y * int(state.width) + x) * 4
	return {
		f32(state.pixels[at + 0]) / 255,
		f32(state.pixels[at + 1]) / 255,
		f32(state.pixels[at + 2]) / 255,
	}
}

parity_scene :: proc() -> int {
	sdf := render_once(true)
	defer Backend.software_destroy(sdf)
	log_stats("shot_sdf parity (SDF)")
	cpu := render_once(false)
	defer Backend.software_destroy(cpu)
	log_stats("shot_sdf parity (CPU)")

	regions := []Rect_Check {
		{rect = {20, 20, 200, 120}, label = "rounded fill"},
		{rect = {20, 160, 200, 120}, label = "rounded border"},
	}

	total := f32(0)
	count := 0
	for region in regions {
		x0 := max(int(region.rect.x), 0)
		y0 := max(int(region.rect.y), 0)
		x1 := min(int(region.rect.x + region.rect.w), int(sdf.width))
		y1 := min(int(region.rect.y + region.rect.h), int(sdf.height))
		for y in y0 ..< y1 {
			for x in x0 ..< x1 {
				a := sample(sdf, x, y)
				b := sample(cpu, x, y)
				total += (math.abs(a[0] - b[0]) + math.abs(a[1] - b[1]) + math.abs(a[2] - b[2])) / 3
				count += 1
			}
		}
	}
	mae := count > 0 ? total / f32(count) : 1
	log.infof("shot_sdf parity: mean absolute error %.5f over %d pixels", mae, count)
	if mae > 0.02 {
		log.error("shot_sdf parity: the SDF and CPU paths differ too much")
		return 1
	}
	return 0
}
