package main

import GUI "../../src/GUI"
import NodeGraph "../../src/GUI/NodeGraph"

//* The view that draws the fields of the selection.
inspector_view: GUI.Widget_ID

//* == Building ==

//* Puts the fields of the selection into the inspector.
inspector_rebuild :: proc() {
	if inspector_view == GUI.INVALID_WIDGET_ID {return}
	NodeGraph.node_graph_inspector_refresh(g, inspector_view)
}
