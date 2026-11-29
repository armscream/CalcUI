#+feature global-context
package vector

import bp "../../blueprint"
import Core "../../../../src/GUI/Core"
import NG "../../../../src/GUI/NodeGraph"
import "core:math"

@(init)
register :: proc() {
	bp.Register_Def(bp.Node_Def{
		name = "Make Vector2",
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = "Make Vector2",
			category = "Vector",
			description = "Builds a two-dimensional vector",
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{
				bp.Data_Input("X", bp.TYPE_FLOAT),
				bp.Data_Input("Y", bp.TYPE_FLOAT),
			},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Vector", bp.TYPE_VEC2)},
		},
		evaluate = make_vector2,
	})
	bp.Register_Def(bp.Node_Def{
		name = "Break Vector2",
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = "Break Vector2",
			category = "Vector",
			description = "Splits a two-dimensional vector",
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{bp.Data_Input("Vector", bp.TYPE_VEC2)},
			outputs = []NG.Graph_Port_Desc{
				bp.Data_Output("X", bp.TYPE_FLOAT),
				bp.Data_Output("Y", bp.TYPE_FLOAT),
			},
		},
		evaluate = break_vector2,
	})
	bp.Register_Def(bp.Node_Def{
		name = "Make Vector3",
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = "Make Vector3",
			category = "Vector",
			description = "Builds a three-dimensional vector",
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{
				bp.Data_Input("X", bp.TYPE_FLOAT),
				bp.Data_Input("Y", bp.TYPE_FLOAT),
				bp.Data_Input("Z", bp.TYPE_FLOAT),
			},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Vector", bp.TYPE_VEC3)},
		},
		evaluate = make_vector3,
	})
	bp.Register_Def(bp.Node_Def{
		name = "Break Vector3",
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = "Break Vector3",
			category = "Vector",
			description = "Splits a three-dimensional vector",
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{bp.Data_Input("Vector", bp.TYPE_VEC3)},
			outputs = []NG.Graph_Port_Desc{
				bp.Data_Output("X", bp.TYPE_FLOAT),
				bp.Data_Output("Y", bp.TYPE_FLOAT),
				bp.Data_Output("Z", bp.TYPE_FLOAT),
			},
		},
		evaluate = break_vector3,
	})
	vector_binary("Vector Add", "Adds two vectors", vector_add)
	vector_binary("Vector Subtract", "Subtracts two vectors", vector_subtract)
	bp.Register_Def(bp.Node_Def{
		name = "Vector Scale",
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = "Vector Scale",
			category = "Vector",
			description = "Scales a vector",
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{
				bp.Data_Input("Vector", bp.TYPE_VEC3),
				bp.Data_Input("Scale", bp.TYPE_FLOAT),
			},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_VEC3)},
		},
		evaluate = vector_scale,
	})
	bp.Register_Def(bp.Node_Def{
		name = "Dot",
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = "Dot",
			category = "Vector",
			description = "The dot product of two vectors",
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{
				bp.Data_Input("A", bp.TYPE_VEC3),
				bp.Data_Input("B", bp.TYPE_VEC3),
			},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_FLOAT)},
		},
		evaluate = dot_product,
	})
	bp.Register_Def(bp.Node_Def{
		name = "Cross",
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = "Cross",
			category = "Vector",
			description = "The cross product of two vectors",
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{
				bp.Data_Input("A", bp.TYPE_VEC3),
				bp.Data_Input("B", bp.TYPE_VEC3),
			},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_VEC3)},
		},
		evaluate = cross_product,
	})
	unary_vector("Length", "The length of a vector", vector_length)
	bp.Register_Def(bp.Node_Def{
		name = "Normalize",
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = "Normalize",
			category = "Vector",
			description = "The unit vector",
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{bp.Data_Input("Vector", bp.TYPE_VEC3)},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_VEC3)},
		},
		evaluate = vector_normalize,
	})
	bp.Register_Def(bp.Node_Def{
		name = "Distance",
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = "Distance",
			category = "Vector",
			description = "The distance between two vectors",
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{
				bp.Data_Input("A", bp.TYPE_VEC3),
				bp.Data_Input("B", bp.TYPE_VEC3),
			},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_FLOAT)},
		},
		evaluate = vector_distance,
	})
}

vector_binary :: proc(name, description: string, evaluate: bp.Evaluate_Callback) {
	bp.Register_Def(bp.Node_Def{
		name = name,
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = name,
			category = "Vector",
			description = description,
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{
				bp.Data_Input("A", bp.TYPE_VEC3),
				bp.Data_Input("B", bp.TYPE_VEC3),
			},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_VEC3)},
		},
		evaluate = evaluate,
	})
}

unary_vector :: proc(name, description: string, evaluate: bp.Evaluate_Callback) {
	bp.Register_Def(bp.Node_Def{
		name = name,
		flow = .Pure,
		type = NG.Graph_Node_Type_Desc{
			name = name,
			category = "Vector",
			description = description,
			colour = bp.DEFAULT_NODE_COLOUR,
			inputs = []NG.Graph_Port_Desc{bp.Data_Input("Vector", bp.TYPE_VEC3)},
			outputs = []NG.Graph_Port_Desc{bp.Data_Output("Result", bp.TYPE_FLOAT)},
		},
		evaluate = evaluate,
	})
}

make_vector2 :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	x, ok_x := bp.Ctx_Float(ctx, "X")
	y, ok_y := bp.Ctx_Float(ctx, "Y")
	if !ok_x || !ok_y {return nil, false}
	return NG.Graph_Value(Core.Vec2{x, y}), true
}

break_vector2 :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Vec2(ctx, "Vector")
	if !ok {return nil, false}
	result := NG.Graph_Value(value.x)
	if port.index == 2 {result = NG.Graph_Value(value.y)}
	return result, true
}

make_vector3 :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	x, ok_x := bp.Ctx_Float(ctx, "X")
	y, ok_y := bp.Ctx_Float(ctx, "Y")
	z, ok_z := bp.Ctx_Float(ctx, "Z")
	if !ok_x || !ok_y || !ok_z {return nil, false}
	return NG.Graph_Value(Core.Vec3{x, y, z}), true
}

break_vector3 :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Vec3(ctx, "Vector")
	if !ok {return nil, false}
	result := NG.Graph_Value(value.x)
	if port.index == 2 {result = NG.Graph_Value(value.y)}
	if port.index == 3 {result = NG.Graph_Value(value.z)}
	return result, true
}

vector_add :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Vec3(ctx, "A")
	b, ok_b := bp.Ctx_Vec3(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(Core.Vec3{a.x + b.x, a.y + b.y, a.z + b.z}), true
}

vector_subtract :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Vec3(ctx, "A")
	b, ok_b := bp.Ctx_Vec3(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(Core.Vec3{a.x - b.x, a.y - b.y, a.z - b.z}), true
}

vector_scale :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok_value := bp.Ctx_Vec3(ctx, "Vector")
	scale, ok_scale := bp.Ctx_Float(ctx, "Scale")
	if !ok_value || !ok_scale {return nil, false}
	return NG.Graph_Value(Core.Vec3{value.x * scale, value.y * scale, value.z * scale}), true
}

dot_product :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Vec3(ctx, "A")
	b, ok_b := bp.Ctx_Vec3(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(a.x * b.x + a.y * b.y + a.z * b.z), true
}

cross_product :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Vec3(ctx, "A")
	b, ok_b := bp.Ctx_Vec3(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	return NG.Graph_Value(Core.Vec3{
		a.y * b.z - a.z * b.y,
		a.z * b.x - a.x * b.z,
		a.x * b.y - a.y * b.x,
	}), true
}

vector_length :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Vec3(ctx, "Vector")
	if !ok {return nil, false}
	return NG.Graph_Value(f32(math.sqrt(value.x * value.x + value.y * value.y + value.z * value.z))), true
}

vector_normalize :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	value, ok := bp.Ctx_Vec3(ctx, "Vector")
	if !ok {return nil, false}
	length := math.sqrt(value.x * value.x + value.y * value.y + value.z * value.z)
	if length == 0 {return NG.Graph_Value(Core.Vec3{}), true}
	return NG.Graph_Value(Core.Vec3{value.x / length, value.y / length, value.z / length}), true
}

vector_distance :: proc(ctx: ^bp.Eval_Context, port: NG.Graph_Port_ID) -> (NG.Graph_Value, bool) {
	a, ok_a := bp.Ctx_Vec3(ctx, "A")
	b, ok_b := bp.Ctx_Vec3(ctx, "B")
	if !ok_a || !ok_b {return nil, false}
	dx := a.x - b.x
	dy := a.y - b.y
	dz := a.z - b.z
	return NG.Graph_Value(f32(math.sqrt(dx * dx + dy * dy + dz * dz))), true
}
