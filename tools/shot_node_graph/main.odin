//* Renders one frame of the node graph editor to a picture.
//*   odin run tools/shot_node_graph -- bin/shot_node_graph.png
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

	out := "shot_node_graph.png"
	if len(os.args) > 1 {out = os.args[1]}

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

	w := i32(1100)
	h := i32(720)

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

	build_scene(g)
	GUI.Frame(g)
	backend.submit(backend.ctx, &g.draw)

	pixels := sdl.RenderReadPixels(state.renderer, nil)
	if pixels == nil {log.panic("could not read the pixels back")}
	defer sdl.DestroySurface(pixels)

	if !sdl.SavePNG(pixels, strings.clone_to_cstring(out, context.temp_allocator)) {
		log.panicf("could not save %s: %s", out, sdl.GetError())
	}
	log.infof("wrote %s (%d draw commands)", out, len(g.draw.commands))
}

build_scene :: proc(g: ^GUI.GUI) {
	graph := NodeGraph.Make_Node_Graph(g, g.root, GUI.Node_Graph_Opts{
		Base_Opts = GUI.Base_Opts{preset = .Custom,
			name = "graph",
			anchors = {0, 0, 1, 1},
			offsets = {left = 16, top = 16, right = -16, bottom = -16},
		},
	})

	NodeGraph.node_graph_register_type(g, graph, NodeGraph.Graph_Node_Type_Desc{
		name = "Int Output",
		category = "Output",
		description = "The integer graph result",
		colour = GUI.RGBA(0.30, 0.18, 0.18, 1),
		resizable = true,
		collapsible = true,
		inputs = []NodeGraph.Graph_Port_Desc{port("Value", .Input, "int")},
	})
	NodeGraph.node_graph_register_type(g, graph, NodeGraph.Graph_Node_Type_Desc{
		name = "Float Sink",
		category = "Output",
		description = "A float result",
		colour = GUI.RGBA(0.22, 0.18, 0.30, 1),
		resizable = true,
		collapsible = true,
		inputs = []NodeGraph.Graph_Port_Desc{port("Value", .Input, "float")},
	})
	NodeGraph.node_graph_register_type(g, graph, NodeGraph.Graph_Node_Type_Desc{
		name = "Float Input",
		category = "Input",
		description = "A constant value",
		colour = GUI.RGBA(0.16, 0.24, 0.30, 1),
		resizable = true,
		collapsible = true,
		outputs = []NodeGraph.Graph_Port_Desc{port("Value", .Output, "float")},
		config = []NodeGraph.Graph_Config_Entry{{key = "amount", value = NodeGraph.Graph_Value(f32(2.5))}},
	})
	NodeGraph.node_graph_register_type(g, graph, NodeGraph.Graph_Node_Type_Desc{
		name = "Add",
		short_title = "+",
		category = "Math",
		description = "Adds two values",
		colour = GUI.RGBA(0.20, 0.23, 0.34, 1),
		resizable = true,
		collapsible = true,
		inputs = []NodeGraph.Graph_Port_Desc{
			port("A", .Input, "float"),
			port("B", .Input, "float"),
		},
		outputs = []NodeGraph.Graph_Port_Desc{port("Sum", .Output, "float")},
	})
	NodeGraph.node_graph_register_type(g, graph, NodeGraph.Graph_Node_Type_Desc{
		name = "Multiply",
		short_title = "x",
		category = "Math",
		description = "Multiplies two values",
		colour = GUI.RGBA(0.22, 0.20, 0.34, 1),
		resizable = true,
		collapsible = true,
		inputs = []NodeGraph.Graph_Port_Desc{
			port("A", .Input, "float"),
			port("B", .Input, "float"),
		},
		outputs = []NodeGraph.Graph_Port_Desc{port("Product", .Output, "float")},
	})
	NodeGraph.node_graph_register_type(g, graph, NodeGraph.Graph_Node_Type_Desc{
		name = "Output",
		category = "Output",
		description = "The graph result",
		colour = GUI.RGBA(0.30, 0.18, 0.18, 1),
		resizable = true,
		collapsible = true,
		inputs = []NodeGraph.Graph_Port_Desc{port("Value", .Input, "float")},
	})

	source := NodeGraph.node_graph_add_typed_node(g, graph, "Float Input", {80, 120})
	add := NodeGraph.node_graph_add_typed_node(g, graph, "Add", {360, 120})
	multiply := NodeGraph.node_graph_add_typed_node(g, graph, "Multiply", {640, 120})
	output := NodeGraph.node_graph_add_typed_node(g, graph, "Output", {900, 120})
	state := NodeGraph.node_graph_model(g, graph)
	source_node := NodeGraph.node_graph_node_of(state, source)
	add_node := NodeGraph.node_graph_node_of(state, add)
	multiply_node := NodeGraph.node_graph_node_of(state, multiply)
	output_node := NodeGraph.node_graph_node_of(state, output)
	NodeGraph.node_graph_connect(g, graph, source, source_node.ports[0].id, add, add_node.ports[0].id)
	NodeGraph.node_graph_connect(g, graph, source, source_node.ports[0].id, add, add_node.ports[1].id)
	NodeGraph.node_graph_connect(g, graph, add, add_node.ports[2].id, multiply, multiply_node.ports[0].id)
	wire := NodeGraph.node_graph_connect(g, graph, multiply, multiply_node.ports[2].id, output, output_node.ports[0].id)
	NodeGraph.node_graph_insert_reroute_on_wire(g, graph, wire, {800, 250})

	int_output := NodeGraph.node_graph_add_typed_node(g, graph, "Int Output", {700, 350})
	state = NodeGraph.node_graph_model(g, graph)
	multiply_node = NodeGraph.node_graph_node_of(state, multiply)
	int_output_node := NodeGraph.node_graph_node_of(state, int_output)
	conversion := NodeGraph.Graph_Add_Reroute_Dot(state, {500, 350})
	NodeGraph.Graph_Set_Reroute_Conversion(state, conversion, "float", "int")
	state = NodeGraph.node_graph_model(g, graph)
	conversion_node := NodeGraph.node_graph_node_of(state, conversion)
	NodeGraph.node_graph_connect(g, graph, multiply, multiply_node.ports[2].id, conversion, conversion_node.ports[0].id)
	NodeGraph.node_graph_connect(g, graph, conversion, conversion_node.ports[1].id, int_output, int_output_node.ports[0].id)

	//* An input node stays on the left of the canvas it feeds.
	back_source := NodeGraph.node_graph_add_typed_node(g, graph, "Float Input", {80, 520})
	back_sink := NodeGraph.node_graph_add_typed_node(g, graph, "Float Sink", {820, 520})
	state = NodeGraph.node_graph_model(g, graph)
	back_source_node := NodeGraph.node_graph_node_of(state, back_source)
	back_sink_node := NodeGraph.node_graph_node_of(state, back_sink)
	NodeGraph.node_graph_connect(g, graph, back_source, back_source_node.ports[0].id, back_sink, back_sink_node.ports[0].id)
	region := NodeGraph.node_graph_add_region(g, graph, "Arithmetic", {320, 60}, {520, 240})
	NodeGraph.node_graph_set_region_colour(g, graph, region, NodeGraph.GRAPH_REGION_COLOURS[0])
	//* The Add node is collapsed, so the picture shows the title of a
	//* collapsed node and the symbol an operator falls back to.
	if added := NodeGraph.node_graph_node_of(NodeGraph.node_graph_model(g, graph), add); added != nil {
		added.collapsed = true
	}
	NodeGraph.Graph_Geometry_Invalidate(NodeGraph.node_graph_model(g, graph))
	NodeGraph.node_graph_select_node(g, graph, multiply)
	NodeGraph.node_graph_set_grid(g, graph, true, 20, 4)
	GUI.layout_pass(g)
	NodeGraph.node_graph_fit_view(g, graph)
}

port :: proc(
	name: string,
	direction: NodeGraph.Graph_Port_Direction,
	type_name: string,
) -> NodeGraph.Graph_Port_Desc {
	return NodeGraph.Graph_Port_Desc{
		name = name,
		direction = direction,
		type = type_name,
		capacity = direction == .Input ? 1 : -1,
		visible = true,
	}
}
