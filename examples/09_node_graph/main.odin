package main

import "core:fmt"
import "core:log"
import "core:strconv"
import "core:strings"
import App "../../src/App"
import GUI "../../src/GUI"
import NodeGraph "../../src/GUI/NodeGraph"
import bp "blueprint"
import _ "features"


g: ^GUI.GUI
graph: GUI.Widget_ID
inspector_panel: GUI.Widget_ID
inspector_node: GUI.Widget_ID
status: GUI.Widget_ID
last_selected: NodeGraph.Graph_Node_ID
last_revision: u64
grid_on := true
snap_on := false
did_fit := false
runtime: bp.Runtime
runtime_ready := false

main :: proc() {
	defer bp.Runtime_Free(&runtime)
	App.Run("CalcUI - Node Graph", 1180, 720, setup, update)
	log.info("the node graph example is done")
}

setup :: proc(app: ^App.App) {
	g = app.gui
	GUI.Default_Theme_Use(g, true)
	bp.Register_Kind(bp.Kind_Def{
		name = "Blueprint",
		type = NodeGraph.Graph_Kind_Desc{
			name = "Blueprint",
			description = "Blueprint execution graph",
			execution = true,
		},
	})
	make_toolbar()
	make_canvas()
	populate_sample()
	make_inspector()
	state := NodeGraph.node_graph_model(g, graph)
	if state != nil {
		runtime = bp.Runtime_Init(state)
		runtime.log_prints = false
		runtime_ready = true
	}
}

make_toolbar :: proc() {
	Buttons := []struct {
		name: string,
		text: string,
		left: f32,
		width: f32,
		action: proc(g: ^GUI.GUI, id: GUI.Widget_ID),
	}{
		{"add", "Add node", 12, 88, on_add},
		{"delete", "Delete", 108, 70, on_delete},
		{"copy", "Copy", 186, 58, on_copy},
		{"paste", "Paste", 250, 58, on_paste},
		{"duplicate", "Duplicate", 314, 82, on_duplicate},
		{"undo", "Undo", 404, 56, on_undo},
		{"redo", "Redo", 466, 56, on_redo},
		{"fit", "Fit", 530, 46, on_fit},
		{"reset", "Reset", 582, 56, on_reset},
		{"grid", "Grid", 646, 48, on_grid},
		{"snap", "Snap", 700, 48, on_snap},
		{"save", "Save", 756, 52, on_save_graph},
		{"load", "Load", 814, 52, on_load_graph},
		{"scene", "Save scene", 872, 88, on_save_scene},
		{"inspector", "Inspector", 968, 84, on_open_inspector},
	}
	for button in Buttons {
		GUI.Make_Button(g, g.root, GUI.Button_Opts{
			Base_Opts = GUI.Base_Opts{preset = .Custom, size_flags_h = {.Fill}, size_flags_v = {.Fill},
				name = button.name,
				anchors = {0, 0, 0, 0},
				offsets = {left = button.left, top = 10, right = button.left + button.width, bottom = 40},
				use_theme = true,
			},
			text = button.text,
			on_pressed = button.action,
		})
	}
	status = GUI.Make_Label(g, g.root, GUI.Label_Opts{
		Base_Opts = GUI.Base_Opts{preset = .Custom, size_flags_h = {.Fill}, size_flags_v = {.Fill},
			name = "status",
			anchors = {0, 0, 1, 0},
			offsets = {left = 1060, top = 12, right = -12, bottom = 38},
			style = GUI.Style{text = GUI.Text_Style{
				colour = GUI.RGBA(0.55, 0.62, 0.72, 1),
				align = .Right,
				valign = .Center,
			}},
		},
		text = "Right click to add a node.",
	})
}

make_canvas :: proc() {
	graph = NodeGraph.Make_Node_Graph(g, g.root, GUI.Node_Graph_Opts{
		Base_Opts = GUI.Base_Opts{preset = .Custom, size_flags_h = {.Fill}, size_flags_v = {.Fill},
			name = "graph",
			anchors = {0, 0, 1, 1},
			offsets = {left = 12, top = 48, right = -12, bottom = -12},
			use_theme = true,
		},
		grid_size = 20,
		grid_major = 4,
	})
	state := NodeGraph.node_graph_model(g, graph)
	bp.Set_Connection_Policy(state)
	bp.Register_Defs_In_Graph(state)
	bp.Register_Kinds_In_Graph(state)
	NodeGraph.node_graph_set_kind(g, graph, "Blueprint")
	bp.Set_Type_Colours(state)
	NodeGraph.node_graph_set_grid(g, graph, true, 20, 4)
	NodeGraph.node_graph_set_style(g, graph, NodeGraph.Graph_Style{
		port_spacing = 18,
		pin_font_size = 10,
		lod_compact_zoom = 0.45,
	})
	NodeGraph.node_graph_set_callbacks(g, graph, NodeGraph.Graph_Callbacks{
		node_double_click = on_node_double_click,
		wire_double_click = on_wire_double_click,
		wire_connect_failed = on_wire_connect_failed,
	})
}

populate_sample :: proc() {
	entry := NodeGraph.node_graph_add_typed_node(g, graph, "Entry", {40, 220})
	source := NodeGraph.node_graph_add_typed_node(g, graph, "Float Input", {40, 60})
	add := NodeGraph.node_graph_add_typed_node(g, graph, "Add", {260, 60})
	multiply := NodeGraph.node_graph_add_typed_node(g, graph, "Multiply", {480, 60})
	output := NodeGraph.node_graph_add_typed_node(g, graph, "Output", {700, 60})
	state := NodeGraph.node_graph_model(g, graph)
	bp.Configure_Node(state, output)

	NodeGraph.node_graph_connect(g, graph, source, find_port(state, source, "Value", .Output), add, find_port(state, add, "A", .Input))
	NodeGraph.node_graph_connect(g, graph, source, find_port(state, source, "Value", .Output), add, find_port(state, add, "B", .Input))
	NodeGraph.node_graph_connect(g, graph, add, find_port(state, add, "Result", .Output), multiply, find_port(state, multiply, "A", .Input))
	NodeGraph.node_graph_connect(g, graph, source, find_port(state, source, "Value", .Output), multiply, find_port(state, multiply, "B", .Input))
	NodeGraph.node_graph_connect(g, graph, multiply, find_port(state, multiply, "Result", .Output), output, find_port(state, output, "Value", .Input))
	NodeGraph.node_graph_connect(g, graph, entry, find_port(state, entry, "Exec", .Output), output, find_port(state, output, "Exec", .Input))
	NodeGraph.node_graph_set_config_value(g, graph, source, "value", NodeGraph.Graph_Value(f32(2.5)))
	NodeGraph.node_graph_select_node(g, graph, multiply, false)
}

find_port :: proc(state: ^NodeGraph.Node_Graph, node_id: NodeGraph.Graph_Node_ID, name: string, direction: NodeGraph.Graph_Port_Direction) -> NodeGraph.Graph_Port_ID {
	node := NodeGraph.node_graph_node_of(state, node_id)
	if node == nil {return NodeGraph.INVALID_GRAPH_PORT_ID}
	for port in node.ports {
		if port.alive && port.name == name && (port.direction == direction || port.direction == .Both) {return port.id}
	}
	return NodeGraph.INVALID_GRAPH_PORT_ID
}

make_inspector :: proc() {
	inspector_panel = GUI.Make_Panel(g, g.root, GUI.Panel_Opts{
		Base_Opts = GUI.Base_Opts{preset = .Custom,
			name = "Inspector",
			draggable = true,
			offsets = {left = 300, top = 48, right = 652, bottom = 668},
			style = GUI.Style{box = GUI.StyleBox{content_margin = {4, 30, 4, 4}}},
			use_theme = true,
		},
	})
	panel := inspector_panel
	GUI.Make_Button(g, panel, GUI.Button_Opts{
		Base_Opts = GUI.Base_Opts{preset = .Custom,
			name = "close_inspector",
			anchors = {1, 0, 1, 0},
			offsets = {left = -38, top = 4, right = -8, bottom = 28},
			use_theme = true,
		},
		text = "X",
		on_pressed = on_close_inspector,
	})
	inspector_view = NodeGraph.Make_Node_Graph_Inspector(g, panel, NodeGraph.Node_Graph_Inspector_Opts{
		Base_Opts = GUI.Base_Opts{preset = .Custom, size_flags_h = {.Fill}, size_flags_v = {.Fill},
			name = "inspector_view",
			anchors = {0, 0, 1, 1},
			offsets = {left = 6, top = 32, right = -6, bottom = -6},
		},
		graph = graph,
		show_header = true,
		show_tabs = true,
	})
	GUI.Widget_Detach(g, inspector_panel)
	GUI.Widget_Set_Visible(g, inspector_panel, false)
}

refresh_inspector :: proc(node: NodeGraph.Graph_Node_ID) {
	if inspector_view == GUI.INVALID_WIDGET_ID {return}
	inspector_rebuild()
}

selected_node :: proc() -> NodeGraph.Graph_Node_ID {
	state := NodeGraph.node_graph_model(g, graph)
	if state == nil {return NodeGraph.INVALID_GRAPH_NODE_ID}
	for node in state.nodes {
		if node.alive && node.selected {return node.id}
	}
	return NodeGraph.INVALID_GRAPH_NODE_ID
}

update :: proc(app: ^App.App) {
	if !did_fit {
		if w := GUI.Widget_Get(g, graph); w != nil && w.rect.w > 0 {
			NodeGraph.node_graph_fit_view(g, graph)
			did_fit = true
		}
	}
	node := selected_node()
	revision := NodeGraph.node_graph_revision(g, graph)
	if runtime_ready {
		bp.Runtime_Run_Auto(&runtime, revision)
	}
	if node != last_selected || revision != last_revision {
		last_selected = node
		last_revision = revision
		refresh_inspector(node)
	}
}

text_of :: proc(id: GUI.Widget_ID) -> string {
	w := GUI.Widget_Get(g, id)
	if w == nil {return ""}
	#partial switch d in w.data {
	case GUI.Text_Box_Data:
		return d.text
	}
	return ""
}

set_status :: proc(text: string) {
	if status != GUI.INVALID_WIDGET_ID {GUI.Widget_Set_Text(g, status, text)}
}

on_add :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	state := NodeGraph.node_graph_model(gui, graph)
	if w := GUI.Widget_Get(gui, graph); w != nil && state != nil {
		content := GUI.content_rect(gui, w)
		state.menu_pos = NodeGraph.node_graph_graph_pos(state, content, {
			content.x + content.w * 0.5,
			content.y + content.h * 0.35,
		})
	}
	NodeGraph.node_graph_open_create_menu(gui, graph)
	set_status("Choose a node type.")
}

on_delete :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	NodeGraph.node_graph_delete_selection(gui, graph)
	set_status("The selection is deleted.")
}

on_copy :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	NodeGraph.node_graph_copy(gui, graph)
	set_status("The selection is copied.")
}

on_paste :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	NodeGraph.node_graph_paste(gui, graph)
	set_status("The selection is pasted at the pointer.")
}

on_duplicate :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	NodeGraph.node_graph_duplicate(gui, graph)
	set_status("The selection is duplicated.")
}

on_undo :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	if NodeGraph.node_graph_undo(gui, graph) {set_status("The last edit is undone.")}
}

on_redo :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	if NodeGraph.node_graph_redo(gui, graph) {set_status("The last edit is redone.")}
}

on_fit :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	NodeGraph.node_graph_fit_view(gui, graph)
}

on_reset :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	NodeGraph.node_graph_reset_view(gui, graph)
}

on_grid :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	grid_on = !grid_on
	NodeGraph.node_graph_set_grid(gui, graph, grid_on, 20, 4)
	set_status(grid_on ? "The grid is on." : "The grid is off.")
}

on_snap :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	snap_on = !snap_on
	NodeGraph.node_graph_set_snap(gui, graph, snap_on)
	set_status(snap_on ? "Snapping is on." : "Snapping is off.")
}

on_save_graph :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	if NodeGraph.node_graph_save_file(gui, graph, "node_graph.txt") {
		set_status("The graph is written to node_graph.txt.")
	} else {
		set_status("The graph could not be written.")
	}
}

on_load_graph :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	if NodeGraph.node_graph_load_file(gui, graph, "node_graph.txt") {
		set_status("The graph is loaded from node_graph.txt.")
	} else {
		set_status("The graph could not be loaded.")
	}
}

on_save_scene :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	if GUI.Scene_Save_File(gui, gui.root, "node_graph_scene.txt") {
		set_status("The scene is written to node_graph_scene.txt.")
	} else {
		set_status("The scene could not be written.")
	}
}

graph_node_kind_name :: proc(kind: NodeGraph.Graph_Node_Kind) -> string {
	switch kind {
	case .Normal:
		return "Node"
	case .Reroute_Dot:
		return "Reroute"
	case .Reroute_Convert:
		return "Conversion"
	}
	return "Node"
}

open_inspector :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	if inspector_panel == GUI.INVALID_WIDGET_ID {return}
	if GUI.float_of(gui, inspector_panel) == GUI.FLOAT_NONE {
		w := GUI.Widget_Get(gui, inspector_panel)
		if w != nil && w.parent == GUI.INVALID_WIDGET_ID {
			//* The pointer is in window coordinates; the float lives on the
			//* screen, so its first place comes from the global pointer.
			pos := GUI.Vec2{gui.global_pointer.x + 24, gui.global_pointer.y + 24}
			if GUI.Make_Float_Panel(gui, inspector_panel, pos, GUI.Vec2{352, 620}) == GUI.FLOAT_NONE {
				set_status("The inspector could not be floated.")
				return
			}
		}
	} else {
		GUI.Float_Raise(gui, inspector_panel)
	}
	GUI.Widget_Set_Visible(gui, inspector_panel, true)
	refresh_inspector(selected_node())
}

on_open_inspector :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	node := selected_node()
	if node.index == 0 {
		set_status("Select a node before opening the inspector.")
		return
	}
	open_inspector(gui, id)
}

on_close_inspector :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID) {
	GUI.Widget_Close_Panel(gui, inspector_panel)
}

on_node_double_click :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID, node: NodeGraph.Graph_Node_ID) {
	last_selected = node
	open_inspector(gui, id)
}

on_wire_double_click :: proc(gui: ^GUI.GUI, id: GUI.Widget_ID, wire: NodeGraph.Graph_Wire_ID, position: GUI.Vec2) {
	if NodeGraph.node_graph_insert_reroute_on_wire(gui, id, wire, position).index != 0 {
		set_status("A reroute is inserted into the wire.")
	}
}

on_wire_connect_failed :: proc(
	gui: ^GUI.GUI,
	id: GUI.Widget_ID,
	from_node: NodeGraph.Graph_Node_ID,
	from_port: NodeGraph.Graph_Port_ID,
	to_node: NodeGraph.Graph_Node_ID,
	to_port: NodeGraph.Graph_Port_ID,
) {
	set_status("That connection is not allowed.")
}
