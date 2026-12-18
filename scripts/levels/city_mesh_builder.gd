class_name CityMeshBuilder
extends RefCounted
## Zbiera geometrię miasta (prostopadłościany i walce) i scala ją: jedna siatka na materiał
## i kawałek mapy oraz jedno ciało statyczne z kształtami kolizji na kawałek.
## Setki rekwizytów dachów to wtedy kilkadziesiąt węzłów zamiast tysięcy (budżet telefonu).
## Bryły nie mają sensownego UV: materiały miasta rzutują tekstury w świecie (`GameTextures.world_material`).
## Własne UV mają tylko prostokąty `add_quad` (okładziny wnętrz, plakaty, napisy) i skrzynie `add_atlas_box`,
## a modele z Blendera (`add_model`, np. robot w bazie) wchodzą z własnymi UV i materiałami.

const WORLD_LAYER: int = 1

## Bok kawałka mapy (m). Kawałki pozwalają kamerze odrzucać niewidoczne części miasta.
var chunk_size: float = 90.0

var _tools: Dictionary = {}
var _materials: Dictionary = {}
var _shadows: Dictionary = {}
var _bodies: Dictionary = {}
var _box_meshes: Dictionary = {}
## Liczba wierzchołków w siatkach prostokątów (klucz jak w `_tools`).
var _quad_counts: Dictionary = {}
## Materiał rzutowany w świecie -> jego triplanarny odpowiednik dla walców.
var _round: Dictionary = {}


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


## Walec. Materiał rzutowany w świecie (`world_material`) zamienia się na triplanarny odpowiednik:
## rzut na płaszczyznę ściany nie nadaje się do zaokrągleń.
func add_cylinder(xform: Transform3D, radius: float, height: float, mat: Material, collide: bool = true) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	_append(mesh, xform, _round_material(mat), true)
	if collide:
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		_add_shape(shape, xform)


## Prostokąt widoczny z jednej strony: środek `center`, osie `right` (w prawo patrząc na przód) i `up`
## (jednostkowe, prostopadłe), rozmiar `size` (m). Przód = `right` × `up`. `uv` = UV lewego górnego rogu
## (pozycja) i rozpiętość do prawego dolnego (rozmiar); domyślnie metry od lewego górnego rogu.
## Bez kolizji (naklejki i okładziny leżą na bryłach, które ją mają).
func add_quad(center: Vector3, right: Vector3, up: Vector3, size: Vector2, mat: Material, uv: Rect2 = Rect2(),
		shadow: bool = false) -> void:
	if size.x < 0.005 or size.y < 0.005:
		return
	if uv.size == Vector2.ZERO:
		uv = Rect2(Vector2.ZERO, size)
	var normal: Vector3 = right.cross(up).normalized()
	var half_r: Vector3 = right * size.x * 0.5
	var half_u: Vector3 = up * size.y * 0.5
	var key: String = _key(mat, center, shadow) + "|q"
	var tool := _tools.get(key) as SurfaceTool
	if tool == null:
		tool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = tool
		_materials[key] = mat
		_shadows[key] = shadow
		_quad_counts[key] = 0
	var corners: Array[Vector3] = [center - half_r + half_u, center + half_r + half_u, center + half_r - half_u,
			center - half_r - half_u]
	var uvs: Array[Vector2] = [uv.position, Vector2(uv.end.x, uv.position.y), uv.end,
			Vector2(uv.position.x, uv.end.y)]
	for k: int in 4:
		tool.set_normal(normal)
		# Konwencja Godota: styczna = kierunek rosnącego u, w = +1, gdy binormalna (normal × styczna) = w górę obrazu.
		tool.set_tangent(Plane(right, 1.0))
		tool.set_uv(uvs[k])
		tool.add_vertex(corners[k])
	var base: int = _quad_counts[key] as int
	for index: int in [0, 1, 2, 0, 2, 3]:
		tool.add_index(base + index)
	_quad_counts[key] = base + 4


## Poziomy wypukły wielokąt `points` (xz) na wysokości `y`, przodem w górę (`up`) albo w dół (podłogi
## i sufity wnętrz na bryłach, które mają kolizję). UV = xz w metrach.
func add_polygon(points: PackedVector2Array, y: float, up: bool, mat: Material) -> void:
	var count: int = points.size()
	if count < 3:
		return
	var centroid := Vector2.ZERO
	for p: Vector2 in points:
		centroid += p
	centroid /= count
	var normal: Vector3 = Vector3.UP if up else Vector3.DOWN
	var key: String = _key(mat, Vector3(centroid.x, y, centroid.y), false) + "|q"
	var tool := _tools.get(key) as SurfaceTool
	if tool == null:
		tool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = tool
		_materials[key] = mat
		_shadows[key] = false
		_quad_counts[key] = 0
	var base: int = _quad_counts[key] as int
	for p: Vector2 in points:
		tool.set_normal(normal)
		tool.set_tangent(Plane(Vector3.RIGHT, 1.0))
		tool.set_uv(Vector2(p.x, p.y if not up else -p.y))
		tool.add_vertex(Vector3(p.x, y, p.y))
	for k: int in range(1, count - 1):
		var a := Vector3(points[0].x, y, points[0].y)
		var b := Vector3(points[k].x, y, points[k].y)
		var c := Vector3(points[k + 1].x, y, points[k + 1].y)
		# Przód zgodnie z ruchem wskazówek zegara patrząc od strony normalnej.
		if (b - a).cross(c - a).dot(normal) > 0.0:
			tool.add_index(base)
			tool.add_index(base + k + 1)
			tool.add_index(base + k)
		else:
			tool.add_index(base)
			tool.add_index(base + k)
			tool.add_index(base + k + 1)
	_quad_counts[key] = base + count


## Prostopadłościan z każdą ścianą wypełnioną komórką atlasu `cell` (UV 0..1), np. skrzynie z `interior/crates`.
func add_atlas_box(xform: Transform3D, size: Vector3, mat: Material, cell: Rect2, collide: bool = true,
		shadow: bool = true) -> void:
	var b: Basis = xform.basis.orthonormalized()
	var half: Vector3 = size * 0.5
	# [normalna, w prawo, w górę, połowa grubości wzdłuż normalnej, rozmiar ściany]
	var faces: Array[Array] = [
		[b.x, -b.z, b.y, half.x, Vector2(size.z, size.y)],
		[-b.x, b.z, b.y, half.x, Vector2(size.z, size.y)],
		[b.z, b.x, b.y, half.z, Vector2(size.x, size.y)],
		[-b.z, -b.x, b.y, half.z, Vector2(size.x, size.y)],
		[b.y, b.x, -b.z, half.y, Vector2(size.x, size.z)],
		[-b.y, b.x, b.z, half.y, Vector2(size.x, size.z)],
	]
	for face: Array in faces:
		var normal: Vector3 = face[0] as Vector3
		add_quad(xform.origin + normal * (face[3] as float), face[1] as Vector3, face[2] as Vector3,
				face[4] as Vector2, mat, cell, shadow)
	if collide:
		var shape := BoxShape3D.new()
		shape.size = size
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


## Siatki modelu (węzeł `root` z poddrzewem, np. z instancji .glb) wtopione w scalone siatki, bez kolizji.
## `xform` = gdzie stoi `root`; `overrides` = prefiks nazwy materiału modelu -> materiał zastępczy;
## węzły o nazwach z `skip` są pomijane razem z dziećmi.
func add_model(root: Node3D, xform: Transform3D, overrides: Dictionary = {}, skip: Array[String] = [],
		shadow: bool = true) -> void:
	var mesh_node := root as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null:
		for surface: int in mesh_node.mesh.get_surface_count():
			var mat: Material = mesh_node.mesh.surface_get_material(surface)
			var mat_name: String = mat.resource_name if mat != null else ""
			for prefix: String in overrides:
				if mat_name.begins_with(prefix):
					mat = overrides[prefix] as Material
			if mat != null:
				_append(mesh_node.mesh, xform, mat, shadow, surface)
	for child: Node in root.get_children():
		var node := child as Node3D
		if node != null and not skip.has(String(node.name)):
			add_model(node, xform * node.transform, overrides, skip, shadow)


func _append(mesh: Mesh, xform: Transform3D, mat: Material, shadow: bool, surface: int = 0) -> void:
	var key: String = _key(mat, xform.origin, shadow)
	var tool := _tools.get(key) as SurfaceTool
	if tool == null:
		tool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = tool
		_materials[key] = mat
		_shadows[key] = shadow
	tool.append_from(mesh, surface, xform)


func _key(mat: Material, pos: Vector3, shadow: bool) -> String:
	return "%d|%s|%d" % [mat.get_instance_id(), _chunk_key(pos), int(shadow)]


## Triplanarny odpowiednik materiału z `GameTextures.world_material` (tekstura i odcień ścian).
func _round_material(mat: Material) -> Material:
	var source := mat as ShaderMaterial
	if source == null:
		return mat
	var id: int = source.get_instance_id()
	if _round.has(id):
		return _round[id] as Material
	var twin := StandardMaterial3D.new()
	twin.albedo_texture = source.get_shader_parameter("side_albedo") as Texture2D
	var tint: Variant = source.get_shader_parameter("side_tint")
	twin.albedo_color = tint as Color if tint is Color else Color.WHITE
	var normal: Variant = source.get_shader_parameter("side_normal")
	if normal is Texture2D:
		twin.normal_enabled = true
		twin.normal_texture = normal as Texture2D
	var tile: Variant = source.get_shader_parameter("side_tile")
	var meters: float = (tile as Vector2).x if tile is Vector2 else 4.0
	twin.uv1_triplanar = true
	twin.uv1_world_triplanar = true
	twin.uv1_scale = Vector3.ONE / meters
	twin.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var rough: Variant = source.get_shader_parameter("side_roughness")
	twin.roughness = rough as float if rough is float else 0.9
	var metal: Variant = source.get_shader_parameter("side_metallic")
	twin.metallic = metal as float if metal is float else 0.0
	_round[id] = twin
	return twin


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
