# Node Graph

The node graph is a retained, renderer-independent editor for nodes, ports and wires. The model, editor state and presentation are separate, so an evaluator can use the model without the widget.

The implementation lives in `src/NodeGraph` (model, geometry, styles, policies, rerouting, serialization) and `src/GUI/Widgets/widget_node_graph*.odin` (editing, input, drawing). `tools/shot_node_graph` captures the editor headlessly.

## Handles

```odin
Graph_Node_ID :: struct { index, generation: u32 }
Graph_Port_ID :: struct { index, generation: u32 }
Graph_Wire_ID :: struct { index, generation: u32 }
```

A slot is reused only with a new generation, so a stale handle fails lookup instead of naming a new object. `node_graph_node_of`, `_port_of` and `_wire_of` return nil for a stale handle. Removing a node removes its wires, then its ports; removing a port removes its wires.

## Node types and kinds

`Graph_Node_Type_Desc` describes a type's appearance, size limits, ports, configuration and an optional configure callback. `node_graph_register_type` copies it (an existing name updates it), `node_graph_add_typed_node` creates one from the registry, and `node_graph_rebuild_ports` runs the configure callback for dynamic ports.

Typed nodes are resizable and collapsible. The `resizable` and `collapsible` fields remain for source compatibility but no longer opt a node out. A collapsed node keeps its title bar, collapse button and connections; the body and pins are hidden.

A graph kind (`Graph_Kind_Desc`) names the graph's purpose, marks it execution or data, and can restrict node types. Register with `node_graph_register_kind`, select with `_set_kind`, and query with `_kind_name` and `_kind_allows`. An empty allow-list permits every type. A non-execution kind rejects exec wires and hides exec types from the creation menu.

## Ports and connections

A port has a direction, a data or exec kind, a type name, a capacity, a colour, a default value, a tooltip and a visibility flag.

- A connection runs from an output or both-way port to an input or both-way port.
- Data ports connect only to data ports; exec ports only to exec ports.
- Types match when the names are equal, when either name is empty, or when `Graph_Connection_Policy.type_compatible` says so.
- Capacity: `-1` is unlimited, `0` refuses, a positive value is the maximum. Inputs default to 1, outputs to `-1`.
- A single-capacity input replaces its existing wire. An exec input holds one predecessor. A full multi-capacity data input is rejected.
- A wire with the same endpoints as an existing one is rejected.
- `validate` runs after the core checks. Cycles are allowed unless `allow_cycles = false`, which rejects a connection that reaches its source.

A transparent port colour resolves from the port type. The built-in palette covers exec, bool, int, float, vec2, vec3, string, object and wildcard; unknown types get a stable palette. `node_graph_set_type_colour` overrides it per graph, and an explicit port or wire colour always wins.

Wire geometry is computed live from port positions, so moving or resizing anything updates the wires. Drawing, arrow placement and hit testing share one path.

## Reroutes and conversions

`node_graph_insert_reroute_on_wire` splits a wire into a compact dot with one unlimited both-way data port. Its type comes from the upstream wire, and it can fan out to compatible targets.

`node_graph_set_reroute_conversion` turns the dot into a conversion with one input and one unlimited output. It changes the graph only when every attached wire fits the requested types. `node_graph_set_reroute_conversion_types` takes a list of input types and one output type. Conversion pins need exact types, so there is no implicit widening. `node_graph_clear_reroute_conversion` reverts it when all attached wires share a type.

`node_graph_set_port_properties` renames or retypes a normal port, but rejects the change when an attached wire would no longer match.

## Dynamic ports and values

A `Graph_Port_Policy` on a node type permits extra inputs or outputs and limits their counts, types and names. The policy is applied by `node_graph_can_add_port`, `_add_node_port`, `_remove_last_port`, `_can_remove_port` and `_remove_port`. A generated port inherits the kind and type of the last alive port in its direction.

Read-only configuration entries take `node_graph_set_derived_value`, which skips the undo record and the revision bump. `node_graph_revision` counts committed edits only; selection, hover and view changes leave it alone.

`node_graph_set_callbacks` installs node and wire double-click callbacks and an optional `wire_connect_failed` callback.

## View and editing

The canvas keeps a scroll origin and a zoom factor. `node_graph_screen_pos` and `_graph_pos` convert between graph and widget coordinates. The wheel zooms around the pointer, the middle button pans, and `node_graph_fit_view` frames all nodes. `node_graph_set_grid` and `_set_snap` configure the grid and snapping.

While focused, `W`/`A`/`S`/`D` pan (Shift faster), `F` frames the selection and `Shift+F` frames everything. Arrow keys move the selection by one unit, Shift by one grid step and Ctrl by ten; each press is its own undo record.

Left click selects, Shift or Ctrl adds, dragging empty canvas marquees, and dragging a selected node moves the whole selection. The bottom-right handle resizes within the type limits, and the header button collapses. Dragging from a port creates a temporary wire; a valid drop connects it, and dropping on empty canvas opens the creation menu.

`Graph_LOD_Of` maps zoom to Full, Compact or Dots. Full draws text, shadows, glow and arrowheads; Compact keeps titles and pin types; Dots draws no text and simplifies pins, wires and the grid.

Regions are comment boxes: `node_graph_add_region`, `_add_region_around_selection` and `_remove_region`. The header takes the pointer and the body passes it through. Dragging the header moves the region and, with `move_contained`, every node fully inside it. Edit one with `_set_region_title`, `_set_region_colour` and `_set_region_move_contained`.

`node_graph_inspector_desc` returns a `Graph_Inspector_Desc`: a selection summary plus tabs of fields. Free it with `node_graph_inspector_free`. `Make_Node_Graph_Inspector` builds the standard view; `node_graph_inspector_refresh` is safe to call every frame. Actions register with `node_graph_register_inspector_action` and run with `_action_invoke`. `node_graph_align_selection` and `_distribute_selection` work without the inspector.

## Clipboard and undo

The clipboard is graph-local. Copy stores the selected nodes, their ports and configuration, and the wires with both ends selected. Paste remaps handles, keeps configuration and places the copy at the pointer or at a `+24` offset. Cut is copy plus delete; duplicate is copy plus paste.

Undo uses graph-local snapshots: the text before and after each edit plus a label. Up to 100 records are kept. A drag or resize is one record from pointer down to up; `node_graph_undo_begin` and `_undo_commit` coalesce app-driven edits. The view and selection are not restored.

## Creation menu

The creation menu reuses the command palette. A right click opens it at the pointer. Dropping a wire on empty canvas opens it filtered to types with an opposite-direction, compatible port and connects the first match when chosen. Labels are `category / name`. The active graph kind filters the types. A wire menu also offers `Reroute` for a data pin.

## Serialization

`node_graph_save` returns versioned, line-oriented text; `_save_file` and `_load_file` wrap files. `node_graph_load` parses into a temporary graph and commits only on success. Metadata is a graph-owned string map read and written with `node_graph_get_metadata` and `_set_metadata`.

```text
graph version=1 kind="Data" zoom=1 pan=0,0 grid=1 grid_size=20 grid_major=4 snap=0
node id=1 type="Math / Add" title="Add" pos=10,20 size=140,80
```

Serialization uses sequential local IDs; loading remaps them. Values include bool, int, float, vec2, vec3, colour and string. A missing kind or type is a warning, and a wire that names a missing node or port is skipped. Type callbacks are not serialized, so re-register types after a load. Regions are saved; selection, view, inspector and clipboard state are not. A `NodeGraph` scene node stores the graph in its `text` property.

## Blueprint runtime

`examples/09_node_graph/blueprint` is a headless execution runtime that imports the model rather than the GUI widgets. `Node_Def` plus `Register_Def` build a type library, and `Kind_Def` plus `Register_Kind` do the same for graph kinds.

`Runtime_Init`, `_Run`, `_Run_Auto`, `_Reset`, `_Cancel` and `_Free` drive it. It starts every Entry node, follows exec outputs deterministically, detects pure-data cycles, caches values for one run and allows 10,000 steps by default. Flow nodes include Entry, Branch, Sequence, Do Once, Gate, Flip Flop, Multi Gate, For Loop and While Loop. Variables live in graph-local storage, Print String logs a line, and Output writes a read-only derived value. Optional feature packages under `examples/09_node_graph/features` add math, vector and logic nodes.

## Limits

- Property editing happens in the inspector; widgets are not embedded in nodes.
- The core graph package has no material system, procedural generator or scripting runtime.
- The clipboard is graph-local and does not use the system clipboard.
- Z-order follows slot order; there is no bring-to-front command.
- Type callbacks are not serialized.
- Cycles are allowed by default.
- Pointer pan is middle-button only.
- Text is scaled and quantized at extreme zoom levels.

## Performance

The draw pass culls nodes and wires against the visible rectangle, and wire geometry is computed live. Undo snapshots happen only at interaction boundaries. The test suite includes draw and drag benchmarks; see [`benchmarks.md`](benchmarks.md).
