#+feature global-context
package feature_math

import bp "../../blueprint"
import NG "../../../../src/GUI/NodeGraph"
import "core:math"

@(init)
register :: proc() {
	unary("Square Root", "The square root of a value", sqrt_value, "sqrt")
	unary("Absolute", "The absolute value", abs_value, "abs")
	unary("Negate", "The negated value", negate_value, "-")
	unary("Floor", "The value rounded down", floor_value)
	unary("Ceil", "The value rounded up", ceil_value)
	unary("Round", "The nearest integer value", round_value)
	unary("Sign", "The sign of the value", sign_value)
	unary("Fraction", "The fractional part of the value", fraction_value)
	unary("One Minus", "One minus the value", one_minus_value)
	unary("Saturate", "The value clamped to zero and one", saturate_value)
	unary("Sin", "The sine of an angle", sin_value)
	unary("Cos", "The cosine of an angle", cos_value)
	unary("Tan", "The tangent of an angle", tan_value)
	binary("Add", "Adds two values", add_value, NG.Graph_Port_Policy{
		add_inputs = true,
		max_inputs = 8,
		input_prefix = "Input",
	}, "+")
	binary("Subtract", "Subtracts the second value from the first", subtract_value, {}, "-")
	binary("Multiply", "Multiplies two values", multiply_value, {}, "x")
	binary("Divide", "Divides the first value by the second", divide_value, {}, "/")
	binary("Modulo", "The remainder of a division", modulo_value, {}, "%")
	binary("Power", "The first value raised to the second", power_value, {}, "^")
	binary("Minimum", "The smaller of two values", minimum_value, {}, "min")
	binary("Maximum", "The larger of two values", maximum_value, {}, "max")
	binary("Atan2", "The angle of a two-dimensional vector", atan2_value)
	ternary("Clamp", "Clamps a value to a range", clamp_value)
	ternary("Lerp", "Interpolates between two values", lerp_value)
}

unary :: proc(name, description: string, evaluate: bp.Evaluate_Callback, short := "") {
	bp.Register_Def(bp.Node_Def{
		name = name,
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = name,
			short_title = short,
			category = "Math",
			description = description,
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{bp.Data_Input("Value", bp.TYPE_FLOAT)},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_FLOAT)},
		},
		evaluate = evaluate,
	})
}

binary :: proc(
	name, description: string,
	evaluate: bp.Evaluate_Callback,
	policy: NG.Graph_Port_Policy = {},
	short := "",
) {
	bp.Register_Def(bp.Node_Def{
		name = name,
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = name,
			short_title = short,
			category = "Math",
			description = description,
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{
				bp.Data_Input("A", bp.TYPE_FLOAT),
				bp.Data_Input("B", bp.TYPE_FLOAT),
			},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_FLOAT)},
			policy = policy,
		},
		evaluate = evaluate,
	})
}

ternary :: proc(name, description: string, evaluate: bp.Evaluate_Callback) {
	bp.Register_Def(bp.Node_Def{
		name = name,
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = name,
			category = "Math",
			description = description,
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{
				bp.Data_Input("A", bp.TYPE_FLOAT),
				bp.Data_Input("B", bp.TYPE_FLOAT),
				bp.Data_Input("C", bp.TYPE_FLOAT),
			},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_FLOAT)},
		},
		evaluate = evaluate,
	})
}

sqrt_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok || value < 0 {return nil, false}
	return NG.Graph_Value(f32(math.sqrt(value))), true
}

abs_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(f32(math.abs(value))), true
}

negate_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(-value), true
}

floor_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(f32(math.floor(value))), true
}

ceil_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(f32(math.ceil(value))), true
}

round_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(f32(math.round(value))), true
}

sign_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	if value > 0 {return NG.Graph_Value(f32(1)), true}
	if value < 0 {return NG.Graph_Value(f32(-1)), true}
	return NG.Graph_Value(f32(0)), true
}

fraction_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(value - f32(math.floor(value))), true
}

one_minus_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(f32(1) - value), true
}

saturate_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(clamp(value, 0, 1)), true
}

sin_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(f32(math.sin(value))), true
}

cos_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(f32(math.cos(value))), true
}

tan_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Float(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(f32(math.tan(value))), true
}

add_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	if ctx == nil || ctx.input_value == nil {return nil, false}
	node := NG.Node_Graph_Node_Of(ctx.graph, ctx.node)
	if node == nil {return nil, false}
	sum: f32 = 0
	for input in node.ports {
		if !input.alive || input.direction != .Input || input.port_kind != .Data {continue}
		value, found := ctx.input_value(ctx, input.id)
		if !found {continue}
		number, is_number := bp.Value_As_Float(value)
		if !is_number {continue}
		sum += number
	}
	return NG.Graph_Value(sum), true
}

subtract_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(a - b), true
}

multiply_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(a * b), true
}

divide_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b || b == 0 {return nil, false}
	return NG.Graph_Value(a / b), true
}

modulo_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b || b == 0 {return nil, false}
	return NG.Graph_Value(f32(math.mod(a, b))), true
}

power_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(f32(math.pow(a, b))), true
}

minimum_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(min(a, b)), true
}

maximum_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(max(a, b)), true
}

atan2_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(f32(math.atan2(a, b))), true
}

clamp_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok_value := bp.Ctx_Float(ctx, "A")
	low, ok_low := bp.Ctx_Float(ctx, "B")
	high, ok_high := bp.Ctx_Float(ctx, "C")
	if !ok_value || !ok_low || !ok_high {return nil, false}
	return NG.Graph_Value(clamp(value, low, high)), true
}

lerp_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	t, ok_t := bp.Ctx_Float(ctx, "C")
	if !ok_a || !ok_b || !ok_t {return nil, false}
	return NG.Graph_Value(a + (b - a) * t), true
}
