class_name PieceBuilder
extends RefCounted
## Turns a PieceSpec into a TrackPiece node with meshes, colliders and obstacle logic.

static func build(spec: PieceSpec, index: int, alt_color := false) -> TrackPiece:
	var piece := TrackPiece.new()
	piece.name = "%03d_%s" % [index, spec.kind]
	piece.setup(spec)
	var body := StaticBody3D.new()
	body.name = "Body"
	piece.add_child(body)
	var faces := PackedVector3Array()
	var funnel_faces := PackedVector3Array()
	for part in spec.parts:
		match part.type:
			"channel":
				var color: String = part.color
				if color == "track" and alt_color:
					color = "track_alt"
				var built := ChannelMesh.build(part.path, part.left_wall, part.right_wall)
				_mesh(piece, built.mesh, color, part.role)
				faces.append_array(built.faces)
			"funnel":
				var built := ChannelMesh.funnel(part)
				_mesh(piece, built.mesh, part.color, "funnel")
				funnel_faces.append_array(built.faces)
			"box":
				_box(piece, body, part.xform, part.size, part.color, part.role)
			"pegs":
				_pegs(piece, body, part)
			"marker":
				var m := Marker3D.new()
				m.name = part.name
				m.transform = part.xform
				piece.add_child(m)
			"area":
				var area := _area(part.xform, part.size)
				area.name = "FinishLine" if part.role == "finish_line" else "Area"
				piece.add_child(area)
			"switch":
				_switch(piece, part)
	_concave(body, faces, "TrackShape", "track")
	_concave(body, funnel_faces, "FunnelShape", "funnel")
	return piece


## Collision for swept channels and the funnel bowl. sfx tags the shape for impact sounds
## (see Marble.surface_kind).
static func _concave(body: StaticBody3D, faces: PackedVector3Array, node_name: String, sfx: String) -> void:
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.name = node_name
	cs.shape = shape
	cs.set_meta("sfx", sfx)
	body.add_child(cs)


static func _mesh(piece: Node3D, mesh: Mesh, color: String, role: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = role.capitalize().replace(" ", "")
	mi.mesh = mesh
	mi.material_override = TrackMaterials.get_material(color)
	piece.add_child(mi, true)
	return mi


static func _box(piece: Node3D, body: StaticBody3D, xf: Transform3D, size: Vector3, color: String, role: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.name = role.to_pascal_case()
	mi.mesh = mesh
	mi.transform = xf
	mi.material_override = TrackMaterials.get_material(color)
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	cs.set_meta("sfx", "diverter" if role == "diverter" else ("gate" if role == "release_gate" else "track"))
	if role == "release_gate":
		# The release gate gets its own body so the race can drop it at the start (M2).
		var gate := AnimatableBody3D.new()
		gate.name = "ReleaseGate"
		gate.sync_to_physics = false
		cs.transform = Transform3D.IDENTITY
		mi.transform = Transform3D.IDENTITY
		gate.transform = xf
		gate.add_child(mi)
		gate.add_child(cs)
		piece.add_child(gate)
		return
	piece.add_child(mi, true)
	body.add_child(cs, true)


static func _pegs(piece: Node3D, body: StaticBody3D, part: Dictionary) -> void:
	var r: float = part.radius
	var h: float = part.height
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	mesh.radial_segments = 12
	mesh.rings = 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = part.items.size()
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = h
	for i in part.items.size():
		var pos: Vector3 = part.items[i][0]
		var up: Vector3 = part.items[i][1]
		var side := up.cross(Vector3.FORWARD)
		if side.length() < 0.1:
			side = up.cross(Vector3.RIGHT)
		side = side.normalized()
		var xf := Transform3D(Basis(side, up, side.cross(up)), pos + up * (h * 0.5))
		mm.set_instance_transform(i, xf)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = xf
		cs.set_meta("sfx", "peg")
		body.add_child(cs)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Pegs"
	mmi.multimesh = mm
	mmi.material_override = TrackMaterials.get_material(part.color)
	piece.add_child(mmi)


static func _area(xf: Transform3D, size: Vector3) -> Area3D:
	var area := Area3D.new()
	area.transform = xf
	area.monitorable = false
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	area.add_child(cs)
	return area


static func _switch(piece: Node3D, part: Dictionary) -> void:
	var sw := RouteSwitch.new()
	sw.name = "Switch"
	piece.add_child(sw)
	var gates: Array[Node3D] = []
	var sensors: Array[Area3D] = []
	var size: Vector3 = part.gate_size
	for i in part.gates.size():
		var gate := AnimatableBody3D.new()
		gate.name = "Gate%d" % (i + 1)
		gate.sync_to_physics = false
		gate.transform = part.gates[i]
		var mesh := BoxMesh.new()
		mesh.size = size
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = TrackMaterials.get_material("switch")
		gate.add_child(mi)
		var shape := BoxShape3D.new()
		shape.size = size
		var cs := CollisionShape3D.new()
		cs.name = "Shape"
		cs.shape = shape
		cs.set_meta("sfx", "switch")
		gate.add_child(cs)
		sw.add_child(gate)
		gates.append(gate)
		var sensor := _area(part.triggers[i], part.trigger_size)
		sensor.name = "Sensor%d" % (i + 1)
		sw.add_child(sensor)
		sensors.append(sensor)
	sw.setup(part.mode, part.initial, gates, sensors)
	(piece as TrackPiece).route_switch = sw
