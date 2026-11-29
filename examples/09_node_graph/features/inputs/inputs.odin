#+feature global-context
package inputs

import bp "../../blueprint"
import Core "../../../../src/GUI/Core"
import NG "../../../../src/GUI/NodeGraph"

@(init)
register :: proc() {
	input_def("Float Input", "A constant float value", bp.TYPE_FLOAT, NG.Graph_Value(f32(0)), float_input)
	input_def("Integer Input", "A constant integer value", bp.TYPE_INT, NG.Graph_Value(i32(0)), integer_input)
	input_def("Boolean Input", "A constant boolean value", bp.TYPE_BOOL, NG.Graph_Value(false), boolean_input)
	input_def("Vector2 Input", "A constant two-dimensional vector", bp.TYPE_VEC2, NG.Graph_Value(Core.Vec2{}), vector2_input)
	input_def("Vector3 Input", "A constant three-dimensional vector", bp.TYPE_VEC3, NG.Graph_Value(Core.Vec3{}), vector3_input)
	input_def("String Input", "A constant text value", bp.TYPE_STRING, NG.Graph_Value(""), string_input)
}

input_def :: proc(
	name, description, type_name: string,
	default_value: NG.Graph_Value,
	evaluate: bp.Evaluate_Callback,
) {
	bp.Register_Def(bp.Node_Def{
		name = name,
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = name,
			category = "Input",
			description = description,
			colour = bp.DEFAULT_NODE_COLOUR,
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Value", type_name)},
			config = []NG.Graph_Config_Entry{{key = "value", value = default_value}},
		},
		evaluate = evaluate,
	})
}

float_input :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, found := ctx.config_value(ctx, "value")
	if !found {return NG.Graph_Value(f32(0)), true}
	return value, true
}

integer_input :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, found := ctx.config_value(ctx, "value")
	if !found {return NG.Graph_Value(i32(0)), true}
	return value, true
}

boolean_input :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, found := ctx.config_value(ctx, "value")
	if !found {return NG.Graph_Value(false), true}
	return value, true
}

vector2_input :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, found := ctx.config_value(ctx, "value")
	if !found {return NG.Graph_Value(Core.Vec2{}), true}
	return value, true
}

vector3_input :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, found := ctx.config_value(ctx, "value")
	if !found {return NG.Graph_Value(Core.Vec3{}), true}
	return value, true
}

string_input :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, found := ctx.config_value(ctx, "value")
	if !found {return NG.Graph_Value(""), true}
	return value, true
}
