//* Renders one frame of the GUI and writes it to a picture, so that the
//* result can be looked at without a screen.
//*   odin run tools/shot -- out.png
package main

import "core:log"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"
import Backend "../../src/Backend"
import GUI "../../src/GUI"

FONT_DATA :: #load("../../assets/fonts/Roboto-Regular.ttf")

main :: proc() {
	context.logger = log.create_console_logger()
	defer log.destroy_console_logger(context.logger)

	out := "shot.png"
	if len(os.args) > 1 { out = os.args[1] }

	dir := os.dir(out)
	if dir != "" && dir != "." {
		if err := os.make_directory_all(dir); err != nil {
			log.panicf("could not make %s: %v", dir, err)
		}
	}

	if !sdl.Init({.VIDEO}) {
		log.panicf("SDL init failed: %s", sdl.GetError())
	}
	defer sdl.Quit()

	w := i32(900)
	h := i32(620)

	//* A software renderer on a surface: no window and no screen, so
	//* the picture can be written out and looked at.
	surface := sdl.CreateSurface(w, h, sdl.PixelFormat.RGBA32)
	if surface == nil { log.panic("could not make the surface") }
	defer sdl.DestroySurface(surface)

	state := Backend.Renderer_State{}
	state.renderer = sdl.CreateSoftwareRenderer(surface)
	if state.renderer == nil { log.panic("could not make the renderer") }
	append(&state.textures, nil)

	backend := GUI.Backend{
		ctx = cast(rawptr)&state,
		resize = Backend.renderer_resize,
		upload_texture = Backend.renderer_upload_texture,
		upload_texture_regions = Backend.renderer_upload_texture_regions,
		destroy_texture = Backend.renderer_destroy_texture,
		submit = Backend.renderer_submit,
		submit_target = Backend.renderer_submit_target,
	}

	g := GUI.Init_GUI(w, h, backend)
	defer GUI.Shutdown_GUI(g)

	family := GUI.Font_Family_Add(g, "Roboto", FONT_DATA)
	g.default_font_size = 16
	GUI.Font_Warmup(g, GUI.Font_At(g, family, 16))

	build_scene(g, family)

	GUI.Frame(g)
	backend.submit(backend.ctx, &g.draw)

	pixels := sdl.RenderReadPixels(state.renderer, nil)
	if pixels == nil { log.panic("could not read the pixels back") }
	defer sdl.DestroySurface(pixels)

	if !sdl.SavePNG(pixels, strings.clone_to_cstring(out, context.temp_allocator)) {
		log.panicf("could not save %s: %s", out, sdl.GetError())
	}
	log.infof("wrote %s (%d draw commands)", out, len(g.draw.commands))
}

//* A scene with a bit of everything: boxes, a button, a label, a
//* slider and a list.
build_scene :: proc(g: ^GUI.GUI, family: GUI.Font_Family_ID) {
	GUI.Widget_Get(g, g.root).style.box.bg_color = GUI.RGBA(0.07, 0.08, 0.10, 1)

	box := GUI.Make_VBox(
		g,
		g.root,
		GUI.Box_Opts{
			Base_Opts = GUI.Base_Opts{
				name = "box",
				offsets = GUI.Offset{left = 20, top = 20, right = -20, bottom = -20},
				separation = 10,
				style = GUI.Style{
					box = GUI.StyleBox{
						bg_color = GUI.RGBA(0.11, 0.12, 0.15, 1),
						border_color = {
							GUI.RGBA(0.20, 0.22, 0.27, 1),
							GUI.RGBA(0.20, 0.22, 0.27, 1),
							GUI.RGBA(0.20, 0.22, 0.27, 1),
							GUI.RGBA(0.20, 0.22, 0.27, 1),
						},
						border_width = {1, 1, 1, 1},
						corner_radius = {12, 12, 12, 12},
						content_margin = {12, 12, 12, 12},
					},
				},
			},
		},
	)

	GUI.Make_Label(
		g,
		box,
		GUI.Label_Opts{
			Base_Opts = GUI.Base_Opts{name = "title"},
			text = "CalcUI",
		},
	)

	GUI.Make_Button(
		g,
		box,
		GUI.Button_Opts{
			Base_Opts = GUI.Base_Opts{name = "press"},
			text = "Press me",
		},
	)

	GUI.Make_Check_Box(
		g,
		box,
		GUI.Check_Box_Opts{
			Base_Opts = GUI.Base_Opts{name = "check"},
			text = "A check box",
			on = true,
		},
	)

	GUI.Make_H_Slider(
		g,
		box,
		GUI.Slider_Opts{
			Base_Opts = GUI.Base_Opts{name = "slider", min_size = GUI.Vec2{0, 24}},
			value = 40,
			min = 0,
			max = 100,
		},
	)

	GUI.Make_Progress_Bar(
		g,
		box,
		GUI.Progress_Bar_Opts{
			Base_Opts = GUI.Base_Opts{name = "progress", min_size = GUI.Vec2{0, 18}},
			value = 30,
			max = 100,
		},
	)

	list := GUI.Make_Item_List(
		g,
		box,
		GUI.Item_List_Opts{
			Base_Opts = GUI.Base_Opts{name = "list", min_size = GUI.Vec2{220, 110}},
			items = {"First", "Second", "Third"},
		},
	)
	GUI.item_list_select(g, list, 0)
}
