class_name CityMeshBuilder
extends RefCounted
## Zbiera geometrię miasta (prostopadłościany i walce) i scala ją: jedna siatka na materiał
## i kawałek mapy oraz jedno ciało statyczne z kształtami kolizji na kawałek.
## Setki rekwizytów dachów to wtedy kilkadziesiąt węzłów zamiast tysięcy (budżet telefonu).

const WORLD_LAYER: int = 1

## Bok kawałka mapy (m). Kawałki pozwalają kamerze odrzucać niewidoczne części miasta.
var chunk_size: float = 90.0

var _tools: Dictionary = {}
var _materials: Dictionary = {}
var _shadows: Dictionary = {}
var _bodies: Dictionary = {}
var _box_meshes: Dictionary = {}


## Prostopadłościan o środku i obrocie z `xform` (bez skali). `collide` = kolizja na warstwie `world`.
func add_box(xform: Transform3D, size: Vector3, mat: Material, collide: bool = true, shadow: bool = true) -> void:
	_append(_box_mesh(size), xform, mat, shadow)
	if collide:
		var shape := BoxShape3D.new()
		shape.size = size
		_add_shape(shape, xform)


## Sama kolizja (np. niewidoczna pochylnia pod schodami).
func add_collision_box(xform: Transform3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_add_shape(shape, xform)


func add_cylinder(xform: Transform3D, radius: float, height: float, mat: Material, collide: bool = true) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	_append(mesh, xform, mat, true)
	if collide:
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		_add_shape(shape, xform)


## Belka (prostopadłościan) z punktu `a` do `b`; przekrój `thickness` (szerokość, wysokość), „góra” jak najbliżej pionu.
func add_beam(a: Vector3, b: Vector3, thickness: Vector2, mat: Material, collide: bool = true,
		shadow: bool = true) -> void:
	var length: float = a.distance_to(b)
	if length < 0.01:
		return
	add_box(beam_transform(a, b), Vector3(thickness.x, thickness.y, length), mat, collide, shadow)


static func beam_transform(a: Vector3, b: Vector3) -> Transform3D:
	var fwd: Vector3 = (b - a).normalized()
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	var side: Vector3
	if flat.length() < 0.01:
		side = Vector3.RIGHT
	else:
		side = Vector3.UP.cross(flat.normalized()).normalized()
	var up: Vector3 = fwd.cross(side).normalized()
	return Transform3D(Basis(side, up, fwd), (a + b) * 0.5)


## Dodaje scalone siatki i ciała do `parent`. Wołać raz, na końcu.
func build(parent: Node3D) -> void:
	for key: String in _tools.keys():
		var tool := _tools[key] as SurfaceTool
		var mesh: ArrayMesh = tool.commit()
		mesh.surface_set_material(0, _materials[key] as Material)
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		if not (_shadows[key] as bool):
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)
	for body: StaticBody3D in _bodies.values():
		parent.add_child(body)
	_tools.clear()
	_bodies.clear()


func _append(mesh: PrimitiveMesh, xform: Transform3D, mat: Material, shadow: bool) -> void:
	var key: String = "%d|%s|%d" % [mat.get_instance_id(), _chunk_key(xform.origin), int(shadow)]
	var tool := _tools.get(key) as SurfaceTool
	if tool == null:
		tool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = tool
		_materials[key] = mat
		_shadows[key] = shadow
	tool.append_from(mesh, 0, xform)


func _add_shape(shape: Shape3D, xform: Transform3D) -> void:
	var key: String = _chunk_key(xform.origin)
	var body := _bodies.get(key) as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.collision_layer = WORLD_LAYER
		body.collision_mask = 0
		_bodies[key] = body
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.transform = xform
	body.add_child(holder)


func _box_mesh(size: Vector3) -> BoxMesh:
	var key := "%.3f|%.3f|%.3f" % [size.x, size.y, size.z]
	var mesh := _box_meshes.get(key) as BoxMesh
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = size
		_box_meshes[key] = mesh
	return mesh


func _chunk_key(pos: Vector3) -> String:
	return "%d,%d" % [floori(pos.x / chunk_size), floori(pos.z / chunk_size)]
