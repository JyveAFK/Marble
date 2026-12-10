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
			"ridges":
				_ridges(piece, body, part)
			"pinball":
				_pinball(piece, part)
			"flippers":
				for i in part.items.size():
					var fl := Flipper.create(part.items[i], float(part.sides[i]), float(part.length), float(part.rest),
						TrackMaterials.get_material(part.color))
					fl.name = "Flipper%s" % ("L" if float(part.sides[i]) < 0.0 else "R")
					fl.piece_index = index
					piece.add_child(fl)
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
	merge_meshes(piece)
	return piece


## Merges the piece's plain meshes (channels, walls, boxes, bumpers...) into one mesh per
## material, so a piece is a handful of draw calls instead of dozens. MultiMeshes (pegs,
## ridges) and meshes inside moving bodies (the start gate) are left as they are.
static func merge_meshes(piece: Node3D) -> void:
	var groups := {}
	for child in piece.get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or mi.material_override == null:
			continue
		var mat := mi.material_override
		if not groups.has(mat):
			groups[mat] = []
		groups[mat].append(mi)
	for mat: Material in groups:
		var list: Array = groups[mat]
		if list.size() < 2:
			continue
		var st := SurfaceTool.new()
		for mi: MeshInstance3D in list:
			for surf in mi.mesh.get_surface_count():
				# De-index first: some meshes are indexed (BoxMesh) and some are not, and
				# append_from cannot mix the two.
				var flat := SurfaceTool.new()
				flat.create_from(mi.mesh, surf)
				flat.deindex()
				st.append_from(flat.commit(), 0, mi.transform)
		var merged := MeshInstance3D.new()
		merged.name = "Merged"
		merged.mesh = st.commit()
		merged.material_override = mat
		piece.add_child(merged, true)
		for mi: MeshInstance3D in list:
			piece.remove_child(mi)
			mi.free()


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
	if role == "gate_wall":
		# Gate walls are slick, so marbles pressed against them slide on toward the gap.
		_slick_body(piece).add_child(cs, true)
		return
	body.add_child(cs, true)


static var _slick: PhysicsMaterial


static func _slick_body(piece: Node3D) -> StaticBody3D:
	var existing := piece.get_node_or_null("Slick") as StaticBody3D
	if existing != null:
		return existing
	if _slick == null:
		_slick = PhysicsMaterial.new()
		_slick.friction = 0.0
		_slick.bounce = 0.1
	var sb := StaticBody3D.new()
	sb.name = "Slick"
	sb.physics_material_override = _slick
	piece.add_child(sb)
	return sb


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


## Ridges and bumps: "ridges" are rounded strips (cylinders), "bumps" short rounded pegs
## (capsules), "balls" half-buried spheres. All are mostly sunk into the floor, so only a
## low bump shows. Each item's local Y is the shape's long axis.
static func _ridges(piece: Node3D, body: StaticBody3D, part: Dictionary) -> void:
	var r: float = part.radius
	var mesh: Mesh
	var shape: Shape3D
	match part.style:
		"balls":
			var sm := SphereMesh.new()
			sm.radius = r
			sm.height = r * 2.0
			sm.radial_segments = 12
			sm.rings = 6
			mesh = sm
			var ss := SphereShape3D.new()
			ss.radius = r
			shape = ss
		"bumps":
			var h := maxf(float(part.length), r * 2.0 + 0.01)
			var pm := CapsuleMesh.new()
			pm.radius = r
			pm.height = h
			pm.radial_segments = 12
			pm.rings = 4
			mesh = pm
			var ps := CapsuleShape3D.new()
			ps.radius = r
			ps.height = h
			shape = ps
		_:
			var cm := CylinderMesh.new()
			cm.top_radius = r
			cm.bottom_radius = r
			cm.height = part.length
			cm.radial_segments = 10
			cm.rings = 1
			mesh = cm
			var cs := CylinderShape3D.new()
			cs.radius = r
			cs.height = part.length
			shape = cs
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = part.items.size()
	for i in part.items.size():
		var xf: Transform3D = part.items[i]
		mm.set_instance_transform(i, xf)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.transform = xf
		col.set_meta("sfx", "peg")
		body.add_child(col)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Ridges"
	mmi.multimesh = mm
	mmi.material_override = TrackMaterials.get_material(part.color)
	piece.add_child(mmi)


static var _bouncy: PhysicsMaterial


## Pinball bumpers (round posts) or kickers (angled slingshot bars). Each sits on its own
## bouncy body with a PinballKicker zone around it that gives a sideways kick.
static func _pinball(piece: Node3D, part: Dictionary) -> void:
	if _bouncy == null:
		_bouncy = PhysicsMaterial.new()
		_bouncy.bounce = 0.6
		_bouncy.friction = 0.2
	var body := StaticBody3D.new()
	body.name = "Pinball"
	body.physics_material_override = _bouncy
	piece.add_child(body)
	var bumpers: bool = part.style == "bumpers"
	var r: float = part.radius
	var h: float = part.height
	var bar: Vector3 = part.bar
	var mesh: Mesh
	var shape: Shape3D
	var zone: Shape3D
	if bumpers:
		var cm := CylinderMesh.new()
		cm.top_radius = r
		cm.bottom_radius = r
		cm.height = h
		cm.radial_segments = 20
		mesh = cm
		var cs := CylinderShape3D.new()
		cs.radius = r
		cs.height = h
		shape = cs
		var zs := CylinderShape3D.new()
		zs.radius = r + 0.15
		zs.height = h + 0.2
		zone = zs
	else:
		var bm := BoxMesh.new()
		bm.size = bar
		mesh = bm
		var bs := BoxShape3D.new()
		bs.size = bar
		shape = bs
		var zb := BoxShape3D.new()
		zb.size = bar + Vector3(0.1, 0.2, 0.3)
		zone = zb
	var mat := TrackMaterials.get_material(part.color)
	for i in part.items.size():
		var frame: Transform3D = part.items[i]
		var yaw: float = part.yaws[i]
		var xf := Transform3D(frame.basis * Basis(Vector3.UP, yaw), frame.origin + frame.basis.y.normalized() * (h * 0.5))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.transform = xf
		mi.material_override = mat
		piece.add_child(mi)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.transform = xf
		col.set_meta("sfx", "diverter")
		body.add_child(col)
		if not bool(part.get("kick", true)):
			continue
		var kick := PinballKicker.new()
		kick.name = "Kicker%d" % (i + 1)
		kick.style = part.style
		kick.transform = xf
		kick.forward = frame.basis.x.normalized()
		kick.up = frame.basis.y.normalized()
		kick.bar_dir = xf.basis.x.normalized()
		var zcol := CollisionShape3D.new()
		zcol.shape = zone
		kick.add_child(zcol)
		piece.add_child(kick)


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
	var sensors: Array[Area3D] = []
	for i in part.triggers.size():
		var sensor := _area(part.triggers[i], part.trigger_size)
		sensor.name = "Sensor%d" % (i + 1)
		sw.add_child(sensor)
		sensors.append(sensor)
	sw.setup(part.mode, part.initial, part.triggers.size(), sensors)
	(piece as TrackPiece).route_switch = sw
