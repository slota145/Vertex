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


## Graniastosłup pionowy o wypukłej podstawie `points` (xz, dowolny obieg) od `bottom` do `top`
## (ścięte narożniki budynków, kawałki dachów w kształcie L/T/U).
func add_prism(points: PackedVector2Array, bottom: float, top: float, mat: Material, collide: bool = true,
		shadow: bool = true) -> void:
	var count: int = points.size()
	if count < 3 or top - bottom < 0.01:
		return
	var centroid := Vector2.ZERO
	for p: Vector2 in points:
		centroid += p
	centroid /= count
	var origin := Vector3(centroid.x, (bottom + top) * 0.5, centroid.y)
	var half: float = (top - bottom) * 0.5
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for p: Vector2 in points:
		low.append(Vector3(p.x - centroid.x, -half, p.y - centroid.y))
		high.append(Vector3(p.x - centroid.x, half, p.y - centroid.y))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k: int in range(1, count - 1):
		_triangle(tool, high[0], high[k], high[k + 1], Vector3.UP)
		_triangle(tool, low[0], low[k], low[k + 1], Vector3.DOWN)
	for k: int in count:
		var n: int = (k + 1) % count
		var edge: Vector3 = high[n] - high[k]
		var normal := Vector3(edge.z, 0.0, -edge.x).normalized()
		if normal.dot((high[k] + high[n]) * 0.5) < 0.0:
			normal = -normal
		_triangle(tool, low[k], low[n], high[n], normal)
		_triangle(tool, low[k], high[n], high[k], normal)
	# Indeksy są konieczne: scalana siatka kawałka jest indeksowana (BoxMesh), a `append_from` nie doda
	# do niej trójkątów z siatki bez indeksów (wierzchołki byłyby, ale nic by się nie rysowało).
	tool.index()
	_append(tool.commit(), Transform3D(Basis.IDENTITY, origin), mat, shadow)
	if collide:
		var shape := ConvexPolygonShape3D.new()
		var hull := PackedVector3Array()
		hull.append_array(PackedVector3Array(low))
		hull.append_array(PackedVector3Array(high))
		shape.points = hull
		_add_shape(shape, Transform3D(Basis.IDENTITY, origin))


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


## Trójkąt zwrócony przodem w stronę `normal` (Godot: przód = zgodnie z ruchem wskazówek zegara).
func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	var order: Array[Vector3] = [a, b, c]
	if (b - a).cross(c - a).dot(normal) > 0.0:
		order = [a, c, b]
	# Ten sam format co BoxMesh (UV, styczne), żeby dało się scalać w jednej siatce.
	var tangent: Vector3 = Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.FORWARD
	tangent = (tangent - normal * tangent.dot(normal)).normalized()
	for v: Vector3 in order:
		tool.set_normal(normal)
		tool.set_tangent(Plane(tangent, 1.0))
		tool.set_uv(Vector2(v.x + v.y, v.z + v.y))
		tool.add_vertex(v)


func _append(mesh: Mesh, xform: Transform3D, mat: Material, shadow: bool) -> void:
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
