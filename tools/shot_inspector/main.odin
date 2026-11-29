//* Renders the inspector of the node graph to a picture.
//*   odin run tools/shot_inspector -- bin/shot_inspector.png
package main

import "core:log"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"
import Backend "../../src/Backend"
import GUI "../../src/GUI"
import NodeGraph "../../src/GUI/NodeGraph"

FONT_DATA :: #load("../../assets/fonts/Roboto-Regular.ttf")

main :: proc() {
	context.logger = log.create_console_logger()
	defer log.destroy_console_logger(context.logger)

	out := "shot_inspector.png"
	if len(os.args) > 1 {out = os.args[1]}

	if !sdl.Init({.VIDEO}) {
		log.panicf("SDL init failed: %s", sdl.GetError())
	}
	defer sdl.Quit()

	w := i32(900)
	h := i32(600)

	surface := sdl.CreateSurface(w, h, sdl.PixelFormat.RGBA32)
	if surface == nil {log.panic("could not make the surface")}
	defer sdl.DestroySurface(surface)

	state := Backend.Renderer_State{}
	state.renderer = sdl.CreateSoftwareRenderer(surface)
	if state.renderer == nil {log.panic("could not make the renderer")}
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
	GUI.Default_Theme_Use(g, true)
	if g.theme != nil {GUI.Theme_Set_Family(g.theme, family)}

	view := build_scene(g, len(os.args) > 2 && os.args[2] == "actions")
	//* The first frame lays the inspector out, the second uses the width the
	//* inspector told its body it has.
	GUI.Frame(g)
	GUI.Frame(g)

	if wv := GUI.Widget_Get(g, view); wv != nil {
		log.infof("inspector: rect=%v", wv.rect)
	}
	backend.submit(backend.ctx, &g.draw)
	pixels := sdl.RenderReadPixels(state.renderer, nil)
	if pixels == nil {log.panic("could not read the pixels back")}
	defer sdl.DestroySurface(pixels)

	if !sdl.SavePNG(pixels, strings.clone_to_cstring(out, context.temp_allocator)) {
		log.panicf("could not save %s: %s", out, sdl.GetError())
	}
	log.infof("wrote %s (%d commands, %d vertices, %d indices)", out, len(g.draw.commands), len(g.draw.vertices), len(g.draw.indices))
}

build_scene :: proc(g: ^GUI.GUI, multi: bool) -> GUI.Widget_ID {
	graph := NodeGraph.Make_Node_Graph(g, g.root, GUI.Node_Graph_Opts{
		Base_Opts = GUI.Base_Opts{preset = .Custom,
			name = "graph",
			anchors = {0, 0, 0.58, 1},
			offsets = {left = 16, top = 16, right = -8, bottom = -16},
		},
	})
	NodeGraph.node_graph_register_type(g, graph, NodeGraph.Graph_Node_Type_Desc{
		name = "Variable Input",
		category = "Input",
		description = "A named value",
		colour = GUI.RGBA(0.20, 0.24, 0.36, 1),
		collapsible = true,
		outputs = []NodeGraph.Graph_Port_Desc{
			{name = "Value", direction = .Output, type = "float", capacity = -1, visible = true},
		},
		config = []NodeGraph.Graph_Config_Entry{
			{key = "name", value = NodeGraph.Graph_Value("speed")},
			{key = "type", value = NodeGraph.Graph_Value("float")},
			{key = "value", value = NodeGraph.Graph_Value(f32(2.5))},
		},
	})
	NodeGraph.node_graph_register_type(g, graph, NodeGraph.Graph_Node_Type_Desc{
		name = "Multiply",
		short_title = "x",
		category = "Math",
		description = "Multiplies two values",
		colour = GUI.RGBA(0.22, 0.20, 0.34, 1),
		inputs = []NodeGraph.Graph_Port_Desc{
			{name = "A", direction = .Input, type = "float", capacity = 1, visible = true},
			{name = "B", direction = .Input, type = "float", capacity = 1, visible = true},
		},
		outputs = []NodeGraph.Graph_Port_Desc{
			{name = "Result", direction = .Output, type = "float", capacity = -1, visible = true},
		},
	})
	source := NodeGraph.node_graph_add_typed_node(g, graph, "Variable Input", {60, 80})
	multiply := NodeGraph.node_graph_add_typed_node(g, graph, "Multiply", {320, 80})
	state := NodeGraph.node_graph_model(g, graph)
	source_node := NodeGraph.node_graph_node_of(state, source)
	multiply_node := NodeGraph.node_graph_node_of(state, multiply)
	NodeGraph.node_graph_connect(g, graph, source, source_node.ports[0].id, multiply, multiply_node.ports[0].id)
	NodeGraph.node_graph_select_node(g, graph, source, false)
	if multi {NodeGraph.node_graph_select_node(g, graph, multiply, true)}

	view := NodeGraph.Make_Node_Graph_Inspector(g, g.root, NodeGraph.Node_Graph_Inspector_Opts{
		Base_Opts = GUI.Base_Opts{preset = .Custom,
			name = "inspector",
			anchors = {0.58, 0, 1, 1},
			offsets = {left = 8, top = 16, right = -16, bottom = -16},
			style = GUI.Style{box = GUI.StyleBox{bg_color = GUI.RGBA(0.11, 0.13, 0.17, 1),
				corner_radius = {8, 8, 8, 8}, content_margin = {4, 4, 4, 4}}},
		},
		graph = graph,
		content_width = 330,
		show_header = true,
		show_tabs = true,
	})
	NodeGraph.node_graph_inspector_refresh(g, view)
	return view
}

