#+feature global-context
package logic

import bp "../../blueprint"
import NG "../../../../src/GUI/NodeGraph"

@(init)
register :: proc() {
	register_simple("And", "True when both inputs are true", []NG.Graph_Port_Desc{
		bp.Data_Input("A", bp.TYPE_BOOL),
		bp.Data_Input("B", bp.TYPE_BOOL),
	}, and_value)
	register_simple("Or", "True when either input is true", []NG.Graph_Port_Desc{
		bp.Data_Input("A", bp.TYPE_BOOL),
		bp.Data_Input("B", bp.TYPE_BOOL),
	}, or_value)
	bp.Register_Def(bp.Node_Def{
		name = "Not",
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = "Not",
			category = "Logic",
			description = "Inverts a boolean",
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{bp.Data_Input("Value", bp.TYPE_BOOL)},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_BOOL)},
		},
		evaluate = not_value,
	})
	register_simple("Equal", "True when both values are equal", []NG.Graph_Port_Desc{
		bp.Data_Input("A", bp.TYPE_FLOAT),
		bp.Data_Input("B", bp.TYPE_FLOAT),
	}, equal_value)
	register_simple("Not Equal", "True when the values differ", []NG.Graph_Port_Desc{
		bp.Data_Input("A", bp.TYPE_FLOAT),
		bp.Data_Input("B", bp.TYPE_FLOAT),
	}, not_equal_value)
	register_simple("Less", "True when A is less than B", []NG.Graph_Port_Desc{
		bp.Data_Input("A", bp.TYPE_FLOAT),
		bp.Data_Input("B", bp.TYPE_FLOAT),
	}, less_value)
	register_simple("Less Equal", "True when A is less than or equal to B", []NG.Graph_Port_Desc{
		bp.Data_Input("A", bp.TYPE_FLOAT),
		bp.Data_Input("B", bp.TYPE_FLOAT),
	}, less_equal_value)
	register_simple("Greater", "True when A is greater than B", []NG.Graph_Port_Desc{
		bp.Data_Input("A", bp.TYPE_FLOAT),
		bp.Data_Input("B", bp.TYPE_FLOAT),
	}, greater_value)
	register_simple("Greater Equal", "True when A is greater than or equal to B", []NG.Graph_Port_Desc{
		bp.Data_Input("A", bp.TYPE_FLOAT),
		bp.Data_Input("B", bp.TYPE_FLOAT),
	}, greater_equal_value)
	bp.Register_Def(bp.Node_Def{
		name = "Select",
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = "Select",
			category = "Logic",
			description = "Chooses one of two values",
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{
				bp.Data_Input("Condition", bp.TYPE_BOOL),
				bp.Data_Input("True", bp.TYPE_FLOAT),
				bp.Data_Input("False", bp.TYPE_FLOAT),
			},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_FLOAT)},
		},
		evaluate = select_value,
	})
}

register_simple :: proc(name, description: string, inputs: []NG.Graph_Port_Desc, evaluate: bp.Evaluate_Callback) {
	bp.Register_Def(bp.Node_Def{
		name = name,
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = name,
			category = "Logic",
			description = description,
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = inputs,
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_BOOL)},
		},
		evaluate = evaluate,
	})
}

and_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Bool(ctx, "A")
	b, ok_b := bp.Ctx_Bool(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(a && b), true
}

or_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Bool(ctx, "A")
	b, ok_b := bp.Ctx_Bool(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(a || b), true
}

not_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Bool(ctx, "Value")
	if !ok {return nil, false}
	return NG.Graph_Value(!value), true
}

equal_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(a == b), true
}

not_equal_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(a != b), true
}

less_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(a < b), true
}

less_equal_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(a <= b), true
}

greater_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(a > b), true
}

greater_equal_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Float(ctx, "A")
	b, ok_b := bp.Ctx_Float(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(a >= b), true
}

select_value :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	condition, ok_condition := bp.Ctx_Bool(ctx, "Condition")
	if !ok_condition {return nil, false}
	name := "False"
	if condition {name = "True"}
	value, ok := bp.Ctx_Float(ctx, name)
	if !ok {return nil, false}
	return NG.Graph_Value(value), true
}
