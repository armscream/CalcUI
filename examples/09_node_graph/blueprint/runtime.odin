package blueprint

import Core "../../../src/GUI/Core"
import NG "../../../src/GUI/NodeGraph"
import "core:fmt"
import "core:log"
import "core:strings"

Runtime_Error_Kind :: enum {
	None,
	Invalid_Graph,
	Unknown_Node_Type,
	Data_Cycle,
	Step_Budget_Exceeded,
	Missing_Value,
	Type_Mismatch,
	Depth_Exceeded,
}

Runtime_Error :: struct {
	kind:      Runtime_Error_Kind,
	node:      NG.Graph_Node_ID,
	port:      NG.Graph_Port_ID,
	message:   string,
	node_type: string,
}

Runtime_Error_Free :: proc(err: ^Runtime_Error) {
	if len(err.node_type) > 0 {delete(err.node_type)}
	err.node_type = ""
}

Node_State :: struct {
	fired:   bool,
	counter: int,
	index:   i32,
	gates:   u32,
}

Variable :: struct {
	name:  string,
	value: NG.Graph_Value,
}

Node_Output :: struct {
	node:  NG.Graph_Node_ID,
	value: NG.Graph_Value,
}

Run_Result :: struct {
	ok:      bool,
	steps:   int,
	errors:  [dynamic]Runtime_Error,
	prints:  [dynamic]string,
	outputs: [dynamic]Node_Output,
}

Run_Result_Free :: proc(result: ^Run_Result) {
	if result == nil {return}
	for &err in result.errors {Runtime_Error_Free(&err)}
	delete(result.errors)
	for text in result.prints {delete(text)}
	delete(result.prints)
	for &out in result.outputs {NG.Graph_Value_Free(out.value)}
	delete(result.outputs)
	result^ = Run_Result{}
}

Run_Result_Error_Count :: proc(result: ^Run_Result) -> int {
	if result == nil {return 0}
	return len(result.errors)
}

Run_Result_Print_Count :: proc(result: ^Run_Result) -> int {
	if result == nil {return 0}
	return len(result.prints)
}

Run_Result_Print :: proc(result: ^Run_Result, index: int) -> string {
	if result == nil || index < 0 || index >= len(result.prints) {return ""}
	return result.prints[index]
}

Run_Result_Output_Count :: proc(result: ^Run_Result) -> int {
	if result == nil {return 0}
	return len(result.outputs)
}

Run_Result_Output :: proc(result: ^Run_Result, index: int) -> (Node_Output, bool) {
	if result == nil || index < 0 || index >= len(result.outputs) {return Node_Output{}, false}
	return result.outputs[index], true
}

Runtime :: struct {
	graph:         ^NG.Node_Graph,
	step_budget:   int,
	log_prints:    bool,
	states:        [dynamic]Node_State,
	variables:     [dynamic]Variable,
	last_result:   Run_Result,
	last_revision: u64,
	has_result:    bool,
}

Runtime_Init :: proc(graph: ^NG.Node_Graph) -> Runtime {
	return Runtime{
		graph = graph,
		step_budget = DEFAULT_STEP_BUDGET,
		log_prints = true,
	}
}

Runtime_Free :: proc(runtime: ^Runtime) {
	if runtime == nil {return}
	Runtime_Reset(runtime)
	delete(runtime.states)
	delete(runtime.variables)
	runtime.states = nil
	runtime.variables = nil
}

Runtime_Reset :: proc(runtime: ^Runtime) {
	if runtime == nil {return}
	clear(&runtime.states)
	for &variable in runtime.variables {
		if len(variable.name) > 0 {delete(variable.name)}
		NG.Graph_Value_Free(variable.value)
	}
	clear(&runtime.variables)
	Run_Result_Free(&runtime.last_result)
	runtime.has_result = false
	runtime.last_revision = 0
}

Runtime_Set_Step_Budget :: proc(runtime: ^Runtime, budget: int) {
	if runtime == nil {return}
	if budget <= 0 {
		runtime.step_budget = DEFAULT_STEP_BUDGET
		return
	}
	runtime.step_budget = budget
}

Runtime_Step_Budget :: proc(runtime: ^Runtime) -> int {
	if runtime == nil {return 0}
	return runtime.step_budget
}

Runtime_Variable_Set :: proc(runtime: ^Runtime, name: string, value: NG.Graph_Value) {
	if runtime == nil || name == "" {return}
	for &variable in runtime.variables {
		if variable.name == name {
			NG.Graph_Value_Free(variable.value)
			variable.value = NG.Graph_Value_Clone(value)
			return
		}
	}
	append(&runtime.variables, Variable{name = strings.clone(name), value = NG.Graph_Value_Clone(value)})
}

Runtime_Variable_Get :: proc(runtime: ^Runtime, name: string) -> (NG.Graph_Value, bool) {
	if runtime == nil {return nil, false}
	for variable in runtime.variables {
		if variable.name == name {return variable.value, true}
	}
	return nil, false
}

Runtime_Variable_Count :: proc(runtime: ^Runtime) -> int {
	if runtime == nil {return 0}
	return len(runtime.variables)
}

Runtime_Run :: proc(runtime: ^Runtime) -> Run_Result {
	result: Run_Result
	result.ok = true
	if runtime == nil || runtime.graph == nil {
		result.ok = false
		append(&result.errors, Runtime_Error{kind = .Invalid_Graph, message = "the runtime has no graph"})
		return result
	}
	rs: run_state
	rs.runtime = runtime
	rs.graph = runtime.graph
	rs.result = &result
	rs.budget = runtime.step_budget
	if rs.budget <= 0 {rs.budget = DEFAULT_STEP_BUDGET}
	for &node in runtime.graph.nodes {
		if !node.alive {continue}
		def := Find_Def(node.type_name)
		if def == nil || def.flow != .Entry {continue}
		exec_node(&rs, node.id, NG.INVALID_GRAPH_PORT_ID)
		if rs.aborted {break}
	}
	cache_clear(&rs)
	delete(rs.cache)
	delete(rs.stack)
	result.steps = rs.steps
	result.ok = len(result.errors) == 0
	return result
}

Runtime_Run_Auto :: proc(runtime: ^Runtime, revision: u64) -> bool {
	if runtime == nil {return false}
	if runtime.has_result && runtime.last_revision == revision {return false}
	result := Runtime_Run(runtime)
	Run_Result_Free(&runtime.last_result)
	runtime.last_result = result
	runtime.has_result = true
	runtime.last_revision = revision
	return true
}

Runtime_Last_Result :: proc(runtime: ^Runtime) -> ^Run_Result {
	if runtime == nil || !runtime.has_result {return nil}
	return &runtime.last_result
}

Runtime_Node_State :: proc(runtime: ^Runtime, node_id: NG.Graph_Node_ID) -> (Node_State, bool) {
	state := state_ptr(runtime, node_id)
	if state == nil {return Node_State{}, false}
	return state^, true
}

cache_key :: struct {
	node: NG.Graph_Node_ID,
	port: NG.Graph_Port_ID,
}

cache_entry :: struct {
	key:   cache_key,
	value: NG.Graph_Value,
}

run_state :: struct {
	runtime: ^Runtime,
	graph:   ^NG.Node_Graph,
	result:  ^Run_Result,
	budget:  int,
	steps:   int,
	depth:   int,
	cache:   [dynamic]cache_entry,
	stack:   [dynamic]cache_key,
	aborted: bool,
}

state_ptr :: proc(runtime: ^Runtime, node_id: NG.Graph_Node_ID) -> ^Node_State {
	if runtime == nil {return nil}
	index := int(node_id.index) - 1
	if index < 0 {return nil}
	for len(runtime.states) <= index {append(&runtime.states, Node_State{})}
	return &runtime.states[index]
}

rs_add_error :: proc(
	rs: ^run_state,
	kind: Runtime_Error_Kind,
	message: string,
	node: NG.Graph_Node_ID,
	port: NG.Graph_Port_ID,
	node_type: string,
) {
	err: Runtime_Error
	err.kind = kind
	err.node = node
	err.port = port
	err.message = message
	if len(node_type) > 0 {err.node_type = strings.clone(node_type)}
	append(&rs.result.errors, err)
}

rs_step :: proc(rs: ^run_state) -> bool {
	if rs.steps >= rs.budget {
		if !rs.aborted {
			rs.aborted = true
			rs_add_error(rs, .Step_Budget_Exceeded, "the step budget is exceeded", NG.INVALID_GRAPH_NODE_ID, NG.INVALID_GRAPH_PORT_ID, "")
		}
		return false
	}
	rs.steps += 1
	return true
}

cache_find :: proc(rs: ^run_state, key: cache_key) -> (NG.Graph_Value, bool) {
	for &entry in rs.cache {
		if entry.key.node == key.node && entry.key.port == key.port {return entry.value, true}
	}
	return nil, false
}

cache_store :: proc(rs: ^run_state, key: cache_key, value: NG.Graph_Value) {
	for &entry in rs.cache {
		if entry.key.node == key.node && entry.key.port == key.port {
			NG.Graph_Value_Free(entry.value)
			entry.value = NG.Graph_Value_Clone(value)
			return
		}
	}
	append(&rs.cache, cache_entry{key = key, value = NG.Graph_Value_Clone(value)})
}

cache_clear :: proc(rs: ^run_state) {
	for &entry in rs.cache {NG.Graph_Value_Free(entry.value)}
	clear(&rs.cache)
}

rs_type_name :: proc(rs: ^run_state, node_id: NG.Graph_Node_ID) -> string {
	node := NG.Node_Graph_Node_Of(rs.graph, node_id)
	if node == nil {return ""}
	return node.type_name
}

default_port_value :: proc(graph: ^NG.Node_Graph, node_id: NG.Graph_Node_ID, port_id: NG.Graph_Port_ID) -> NG.Graph_Value {
	port := NG.Node_Graph_Port_Of(graph, node_id, port_id)
	if port == nil {return NG.Graph_Value(f32(0))}
	if port.default_value != nil {return port.default_value}
	return Value_Of_Type(port.type)
}

first_data_input :: proc(graph: ^NG.Node_Graph, node_id: NG.Graph_Node_ID) -> NG.Graph_Port_ID {
	node := NG.Node_Graph_Node_Of(graph, node_id)
	if node == nil {return NG.INVALID_GRAPH_PORT_ID}
	for port in node.ports {
		if !port.alive || port.port_kind != .Data {continue}
		//* A reroute dot has one both-way port, which is its input too.
		if port.direction == .Input || port.direction == .Both {return port.id}
	}
	return NG.INVALID_GRAPH_PORT_ID
}

nth_data_input :: proc(graph: ^NG.Node_Graph, node_id: NG.Graph_Node_ID, index: int) -> NG.Graph_Port_ID {
	node := NG.Node_Graph_Node_Of(graph, node_id)
	if node == nil {return NG.INVALID_GRAPH_PORT_ID}
	count := 0
	for port in node.ports {
		if !port.alive || port.direction != .Input || port.port_kind != .Data {continue}
		count += 1
		if count == index {return port.id}
	}
	return NG.INVALID_GRAPH_PORT_ID
}

exec_output_by_name :: proc(graph: ^NG.Node_Graph, node_id: NG.Graph_Node_ID, name: string) -> NG.Graph_Port_ID {
	node := NG.Node_Graph_Node_Of(graph, node_id)
	if node == nil {return NG.INVALID_GRAPH_PORT_ID}
	for port in node.ports {
		if port.alive && port.direction == .Output && port.port_kind == .Exec && port.name == name {return port.id}
	}
	return NG.INVALID_GRAPH_PORT_ID
}

rs_input_value :: proc(rs: ^run_state, node_id: NG.Graph_Node_ID, port_id: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	port := NG.Node_Graph_Port_Of(rs.graph, node_id, port_id)
	if port == nil {return nil, false}
	key := cache_key{node = node_id, port = port_id}
	if value, found := cache_find(rs, key); found {return value, true}
	for wire in rs.graph.wires {
		if !wire.alive {continue}
		if wire.to_node != node_id || wire.to_port != port_id {continue}
		source, found := resolve_value(rs, wire.from_node, wire.from_port)
		if !found {return nil, false}
		if port.type == "" {
			cache_store(rs, key, source)
			return source, true
		}
		converted, ok := Convert_Value(source, port.type)
		if !ok {
			rs_add_error(rs, .Type_Mismatch, "the value cannot be converted to the port type", node_id, port_id, rs_type_name(rs, node_id))
			return nil, false
		}
		cache_store(rs, key, converted)
		return converted, true
	}
	value := default_port_value(rs.graph, node_id, port_id)
	cache_store(rs, key, value)
	return value, true
}

rs_input_by_name :: proc(rs: ^run_state, node_id: NG.Graph_Node_ID, name: string) -> (NG.Graph_Value, bool) {
	node := NG.Node_Graph_Node_Of(rs.graph, node_id)
	if node == nil {return nil, false}
	for port in node.ports {
		if !port.alive || port.direction != .Input || port.port_kind != .Data {continue}
		if port.name != name {continue}
		return rs_input_value(rs, node_id, port.id)
	}
	return nil, false
}

rs_config_text :: proc(rs: ^run_state, node_id: NG.Graph_Node_ID, key: string) -> string {
	value, found := NG.Graph_Get_Config_Value(rs.graph, node_id, key)
	if !found {return ""}
	text, ok := Value_As_String(value)
	if !ok {return ""}
	return text
}

eval_input_value :: proc(ctx: ^Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	rs := (^run_state)(ctx.state)
	if rs == nil {return nil, false}
	return rs_input_value(rs, ctx.node, port)
}

eval_config_value :: proc(ctx: ^Eval_Context, key: string) -> (NG.Graph_Value, bool) {
	if ctx == nil {return nil, false}
	return NG.Graph_Get_Config_Value(ctx.graph, ctx.node, key)
}

resolve_value :: proc(rs: ^run_state, node_id: NG.Graph_Node_ID, port_id: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	if rs.aborted {return nil, false}
	key := cache_key{node = node_id, port = port_id}
	if value, found := cache_find(rs, key); found {return value, true}
	for entry in rs.stack {
		if entry.node == key.node && entry.port == key.port {
			rs_add_error(rs, .Data_Cycle, "the data flow contains a cycle", node_id, port_id, rs_type_name(rs, node_id))
			return nil, false
		}
	}
	if !rs_step(rs) {return nil, false}
	append(&rs.stack, key)
	value, found := resolve_value_inner(rs, node_id, port_id)
	resize(&rs.stack, len(rs.stack) - 1)
	if !found {return nil, false}
	cache_store(rs, key, value)
	return value, true
}

resolve_value_inner :: proc(rs: ^run_state, node_id: NG.Graph_Node_ID, port_id: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	node := NG.Node_Graph_Node_Of(rs.graph, node_id)
	port := NG.Node_Graph_Port_Of(rs.graph, node_id, port_id)
	if node == nil || port == nil {
		rs_add_error(rs, .Invalid_Graph, "the node or the port does not exist", node_id, port_id, "")
		return nil, false
	}
	//* A reroute forwards the value of its input. A conversion reroute
	//* changes that value to the type of its output, so a wire can carry a
	//* different type on either side without an implicit widening.
	if node.kind != .Normal {
		input_id := first_data_input(rs.graph, node_id)
		if input_id.index == 0 {return default_port_value(rs.graph, node_id, port_id), true}
		value, found := rs_input_value(rs, node_id, input_id)
		if !found {return nil, false}
		if node.kind == .Reroute_Convert {
			target := node.reroute_output_type
			if target == "" {target = port.type}
			converted, ok := Convert_Value(value, target)
			if !ok {
				rs_add_error(
					rs,
					.Type_Mismatch,
					"the value cannot be converted to the output type",
					node_id,
					port_id,
					rs_type_name(rs, node_id),
				)
				return default_port_value(rs.graph, node_id, port_id), true
			}
			return converted, true
		}
		return value, true
	}
	def := Find_Def(node.type_name)
	if def == nil {
		rs_add_error(rs, .Unknown_Node_Type, "the node type is not registered", node_id, port_id, node.type_name)
		return default_port_value(rs.graph, node_id, port_id), true
	}
	if def.flow == .Pass_Through {
		input_id := first_data_input(rs.graph, node_id)
		if input_id.index != 0 {
			if value, found := rs_input_value(rs, node_id, input_id); found {return value, true}
		}
		return default_port_value(rs.graph, node_id, port_id), true
	}
	if def.evaluate != nil {
		ctx: Eval_Context
		ctx.graph = rs.graph
		ctx.node = node_id
		ctx.def = def
		ctx.state = rawptr(rs)
		ctx.input_value = eval_input_value
		ctx.config_value = eval_config_value
		value, ok := def.evaluate(&ctx, port_id)
		if !ok {
			rs_add_error(rs, .Missing_Value, "the node did not produce a value", node_id, port_id, node.type_name)
			return default_port_value(rs.graph, node_id, port_id), true
		}
		return value, true
	}
	return default_port_value(rs.graph, node_id, port_id), true
}

exec_follow :: proc(rs: ^run_state, node_id: NG.Graph_Node_ID, port_id: NG.Graph_Port_ID) {
	for wire in rs.graph.wires {
		if !wire.alive {continue}
		if wire.from_node != node_id || wire.from_port != port_id {continue}
		exec_node(rs, wire.to_node, wire.to_port)
		if rs.aborted {return}
	}
}

exec_follow_all :: proc(rs: ^run_state, node: ^NG.Graph_Node) {
	for port in node.ports {
		if !port.alive || port.direction != .Output || port.port_kind != .Exec {continue}
		exec_follow(rs, node.id, port.id)
		if rs.aborted {return}
	}
}

format_value :: proc(value: NG.Graph_Value) -> (text: string, owned: bool) {
	#partial switch v in value {
	case string:
		return v, false
	case bool:
		if v {return "true", false}
		return "false", false
	case i32:
		return fmt.aprintf("%d", v), true
	case f32:
		return fmt.aprintf("%g", v), true
	case Core.Vec2:
		return fmt.aprintf("(%g, %g)", v.x, v.y), true
	case Core.Vec3:
		return fmt.aprintf("(%g, %g, %g)", v.x, v.y, v.z), true
	}
	return "", false
}

rs_add_print :: proc(rs: ^run_state, text: string) {
	append(&rs.result.prints, strings.clone(text))
	if rs.runtime != nil && rs.runtime.log_prints {
		log.info("%s", text)
	}
}

exec_node :: proc(rs: ^run_state, node_id: NG.Graph_Node_ID, in_port_id: NG.Graph_Port_ID) -> bool {
	if rs.aborted {return false}
	if !rs_step(rs) {return false}
	node := NG.Node_Graph_Node_Of(rs.graph, node_id)
	if node == nil {return false}
	def := Find_Def(node.type_name)
	if def == nil {
		rs_add_error(rs, .Unknown_Node_Type, "the node type is not registered", node_id, in_port_id, node.type_name)
		return false
	}
	if rs.depth >= MAX_EXEC_DEPTH {
		rs_add_error(rs, .Depth_Exceeded, "the execution depth limit is reached", node_id, in_port_id, node.type_name)
		return false
	}
	rs.depth += 1
	defer rs.depth -= 1
	switch def.flow {
	case .Entry:
		exec_follow_all(rs, node)
	case .Branch:
		condition := false
		if value, found := rs_input_by_name(rs, node_id, "Condition"); found {
			condition, _ = Value_As_Bool(value)
		}
		name := "False"
		if condition {name = "True"}
		port_id := exec_output_by_name(rs.graph, node_id, name)
		if port_id.index != 0 {exec_follow(rs, node_id, port_id)}
	case .Sequence:
		exec_follow_all(rs, node)
	case .Do_Once:
		state := state_ptr(rs.runtime, node_id)
		if state == nil {break}
		if state.fired {break}
		state.fired = true
		exec_follow_all(rs, node)
	case .Gate:
		open := false
		if value, found := rs_input_by_name(rs, node_id, "Open"); found {
			open, _ = Value_As_Bool(value)
		}
		if !open {break}
		exec_follow_all(rs, node)
	case .Flip_Flop:
		state := state_ptr(rs.runtime, node_id)
		if state == nil {break}
		state.counter += 1
		name := "A"
		if state.counter % 2 == 0 {name = "B"}
		port_id := exec_output_by_name(rs.graph, node_id, name)
		if port_id.index != 0 {exec_follow(rs, node_id, port_id)}
	case .Multi_Gate:
		state := state_ptr(rs.runtime, node_id)
		gate := 0
		for port in node.ports {
			if !port.alive || port.direction != .Output || port.port_kind != .Exec {continue}
			gate += 1
			open := false
			input_id := nth_data_input(rs.graph, node_id, gate)
			if input_id.index != 0 {
				if value, found := rs_input_value(rs, node_id, input_id); found {
					open, _ = Value_As_Bool(value)
				}
			}
			bit := u32(1) << u32(gate - 1)
			if open && state != nil {state.gates |= bit}
			if state != nil && state.gates & bit != 0 {exec_follow(rs, node_id, port.id)}
			if rs.aborted {break}
		}
	case .For_Loop:
		start := i32(0)
		end := i32(0)
		if value, found := rs_input_by_name(rs, node_id, "Start"); found {
			start, _ = Value_As_Int(value)
		}
		if value, found := rs_input_by_name(rs, node_id, "End"); found {
			end, _ = Value_As_Int(value)
		}
		state := state_ptr(rs.runtime, node_id)
		body := exec_output_by_name(rs.graph, node_id, "Body")
		completed := exec_output_by_name(rs.graph, node_id, "Completed")
		index := start
		for index < end {
			if !rs_step(rs) {break}
			if state != nil {state.index = index}
			cache_clear(rs)
			if body.index != 0 {exec_follow(rs, node_id, body)}
			if rs.aborted {break}
			index += 1
		}
		if completed.index != 0 {exec_follow(rs, node_id, completed)}
	case .While_Loop:
		body := exec_output_by_name(rs.graph, node_id, "Body")
		completed := exec_output_by_name(rs.graph, node_id, "Completed")
		for {
			if !rs_step(rs) {break}
			condition := false
			if value, found := rs_input_by_name(rs, node_id, "Condition"); found {
				condition, _ = Value_As_Bool(value)
			}
			if !condition {break}
			cache_clear(rs)
			if body.index != 0 {exec_follow(rs, node_id, body)}
			if rs.aborted {break}
		}
		if completed.index != 0 {exec_follow(rs, node_id, completed)}
	case .Set_Variable:
		name := rs_config_text(rs, node_id, "name")
		if value, found := rs_input_by_name(rs, node_id, "Value"); found {
			Runtime_Variable_Set(rs.runtime, name, value)
			cache_clear(rs)
		}
		exec_follow_all(rs, node)
	case .Print:
		text := ""
		owned := false
		if value, found := rs_input_by_name(rs, node_id, "Value"); found {
			text, owned = format_value(value)
		}
		rs_add_print(rs, text)
		if owned {delete(text)}
		exec_follow_all(rs, node)
	case .Output:
		if value, found := rs_input_by_name(rs, node_id, "Value"); found {
			NG.Graph_Set_Derived_Value(rs.graph, node_id, "result", value)
			append(&rs.result.outputs, Node_Output{node = node_id, value = NG.Graph_Value_Clone(value)})
		}
		exec_follow_all(rs, node)
	case .Pure, .Get_Variable, .Pass_Through:
	}
	return !rs.aborted
}
