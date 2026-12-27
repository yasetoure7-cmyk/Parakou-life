extends Node3D

const DATA_ROOT := "res://GeographicData/WorldChunks/Optimized"
const CHUNK_ID := "C16_R11"

const ORIGIN_EAST := 457000.0
const ORIGIN_NORTH := 1033000.0

const MAX_BUILDINGS := 150
const MAX_ROADS := 150

func _ready() -> void:
	print("========== PARAKOU LIFE 3D TEST ==========")
	_create_ground()
	_load_buildings()
	_load_roads()
	_create_camera()
	_create_lighting()
	print("========== 3D TEST SCENE READY ==========")

func _read_geojson(filename: String) -> Dictionary:
	var path := DATA_ROOT + "/Data/" + CHUNK_ID + "/" + filename

	if not FileAccess.file_exists(path):
		push_error("Missing dataset: " + path)
		return {}

	var file := FileAccess.open(path, FileAccess.READ)

	if file == null:
		push_error("Cannot open: " + path)
		return {}

	var parsed: Variant = JSON.parse_string(file.get_as_text())

	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid GeoJSON: " + filename)
		return {}

	return parsed

func _create_ground() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(1000.0, 1000.0)

	var ground := MeshInstance3D.new()
	ground.name = "Ground_1km"
	ground.mesh = mesh
	ground.position = Vector3(500.0, 0.0, 500.0)

	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.55, 0.49, 0.34)
	material.roughness = 1.0

	ground.material_override = material
	add_child(ground)

func _load_buildings() -> void:
	var data := _read_geojson("buildings.geojson")
	var features: Array = data.get("features", [])

	var selected_parts: Array = []
	var ordinary_selected := 0
	var reserved_selected := 0
	var reserved_feature_index := 178

	# Select 148 ordinary Polygon buildings.
	for feature_index in range(features.size()):
		if ordinary_selected >= 148:
			break

		if feature_index == reserved_feature_index:
			continue

		var feature: Dictionary = features[feature_index]
		var geometry: Dictionary = feature.get("geometry", {})

		if geometry.get("type", "") != "Polygon":
			continue

		var rings: Array = geometry.get("coordinates", [])
		if rings.size() != 1:
			continue

		var ring: Array = rings[0]
		if ring.size() < 4:
			continue

		selected_parts.append({
			"ring": ring,
			"source_index": feature_index,
			"part_index": 0
		})
		ordinary_selected += 1

	# Explicitly reserve both parts of MultiPolygon feature 178.
	if reserved_feature_index < features.size():
		var reserved_feature: Dictionary = features[reserved_feature_index]
		var reserved_geometry: Dictionary = reserved_feature.get("geometry", {})

		if reserved_geometry.get("type", "") == "MultiPolygon":
			var polygon_parts: Array = reserved_geometry.get("coordinates", [])

			for part_index in range(polygon_parts.size()):
				var part_rings: Array = polygon_parts[part_index]

				if part_rings.size() != 1:
					continue

				var part_ring: Array = part_rings[0]
				if part_ring.size() < 4:
					continue

				selected_parts.append({
					"ring": part_ring,
					"source_index": reserved_feature_index,
					"part_index": part_index
				})
				reserved_selected += 1

	print("MULTIPOLYGON EXPERIMENT - Source features: ", features.size())
	print("Ordinary Polygon parts selected: ", ordinary_selected)
	print("Reserved MultiPolygon parts selected: ", reserved_selected)
	print("Total selected building parts: ", selected_parts.size())

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rendered := 0
	var skipped := 0

	for part in selected_parts:
		var ring: Array = part["ring"]

		var polygon := PackedVector2Array()

		# The final coordinate normally repeats the first.
		for i in range(ring.size() - 1):
			var coordinate: Array = ring[i]
			polygon.append(Vector2(
				float(coordinate[0]) - ORIGIN_EAST,
				float(coordinate[1]) - ORIGIN_NORTH
			))

		if polygon.size() < 3:
			skipped += 1
			continue

		# Correctly triangulate irregular and concave footprints.
		var triangles := Geometry2D.triangulate_polygon(polygon)

		if triangles.is_empty():
			skipped += 1
			continue

		var footprint_area := 0.0
		for i in range(polygon.size()):
			var point_a: Vector2 = polygon[i]
			var point_b: Vector2 = polygon[(i + 1) % polygon.size()]
			footprint_area += point_a.cross(point_b)

		footprint_area = abs(footprint_area) * 0.5

		var height := 3.0
		if footprint_area >= 300.0:
			height = 6.5
		elif footprint_area >= 150.0:
			height = 5.5
		elif footprint_area >= 75.0:
			height = 4.5
		elif footprint_area >= 25.0:
			height = 3.8

		height += float(rendered % 4) * 0.2

		var building_color := Color(
			0.65 + float(rendered % 3) * 0.06,
			0.48 + float(rendered % 4) * 0.035,
			0.32
		)

		surface.set_color(building_color)

		# Building roof.
		for i in range(0, triangles.size(), 3):
			var a: Vector2 = polygon[triangles[i]]
			var b: Vector2 = polygon[triangles[i + 1]]
			var c: Vector2 = polygon[triangles[i + 2]]

			surface.add_vertex(Vector3(a.x, height, a.y))
			surface.add_vertex(Vector3(b.x, height, b.y))
			surface.add_vertex(Vector3(c.x, height, c.y))

		# Building exterior walls.
		for i in range(polygon.size()):
			var a: Vector2 = polygon[i]
			var b: Vector2 = polygon[(i + 1) % polygon.size()]

			var bottom_a := Vector3(a.x, 0.0, a.y)
			var bottom_b := Vector3(b.x, 0.0, b.y)
			var top_a := Vector3(a.x, height, a.y)
			var top_b := Vector3(b.x, height, b.y)

			surface.add_vertex(bottom_a)
			surface.add_vertex(top_a)
			surface.add_vertex(top_b)

			surface.add_vertex(bottom_a)
			surface.add_vertex(top_b)
			surface.add_vertex(bottom_b)

		rendered += 1

		if part["source_index"] == reserved_feature_index:
			print("MULTIPOLYGON PART RENDERED: ", part["part_index"])

	print("Buildings rendered: ", rendered)
	print("Building parts skipped: ", skipped)

	if rendered > 0:
		surface.generate_normals()
		var building_mesh := surface.commit()

		if building_mesh != null:
			var buildings := MeshInstance3D.new()
			buildings.name = "Combined_Buildings"
			buildings.mesh = building_mesh

			var material := StandardMaterial3D.new()
			material.vertex_color_use_as_albedo = true
			material.roughness = 1.0
			material.cull_mode = BaseMaterial3D.CULL_DISABLED

			buildings.material_override = material
			add_child(buildings)

func _load_roads() -> void:
	var data := _read_geojson("roads.geojson")
	var features: Array = data.get("features", [])

	var road_mesh := ArrayMesh.new()
	var asphalt_material := StandardMaterial3D.new()
	var unknown_material := StandardMaterial3D.new()

	asphalt_material.albedo_color = Color(0.10, 0.10, 0.11)
	asphalt_material.roughness = 1.0
	asphalt_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	unknown_material.albedo_color = Color(0.32, 0.29, 0.23)
	unknown_material.roughness = 1.0
	unknown_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var rendered := 0
	var skipped := 0
	var junctions := {}

	for feature in features:
		if rendered >= MAX_ROADS:
			break

		var geometry: Dictionary = feature.get("geometry", {})
		if geometry.get("type", "") != "LineString":
			skipped += 1
			continue

		var coordinates: Array = geometry.get("coordinates", [])
		if coordinates.size() < 2:
			skipped += 1
			continue

		var properties: Dictionary = feature.get("properties", {})
		var road_type := str(properties.get("highway", "unknown"))
		var width := 4.0

		match road_type:
			"primary":
				width = 9.0
			"primary_link":
				width = 7.0
			"tertiary":
				width = 6.0
			"residential":
				width = 4.5
			"unclassified":
				width = 4.0
			"service":
				width = 3.0
			"footway":
				width = 1.5

		var half_width := width * 0.5

		for endpoint_index in [0, coordinates.size() - 1]:
			var endpoint: Array = coordinates[endpoint_index]
			var adjacent_index: int = 1 if endpoint_index == 0 else coordinates.size() - 2
			var adjacent: Array = coordinates[adjacent_index]

			var endpoint_position := Vector2(
				float(endpoint[0]) - ORIGIN_EAST,
				float(endpoint[1]) - ORIGIN_NORTH
			)
			var adjacent_position := Vector2(
				float(adjacent[0]) - ORIGIN_EAST,
				float(adjacent[1]) - ORIGIN_NORTH
			)
			var direction := (adjacent_position - endpoint_position).normalized()
			var endpoint_key := str(round(float(endpoint[0]) * 100.0) / 100.0) + "," + str(round(float(endpoint[1]) * 100.0) / 100.0)

			if not junctions.has(endpoint_key):
				junctions[endpoint_key] = []

			var endpoint_records: Array = junctions[endpoint_key]
			endpoint_records.append({
				"position": endpoint_position,
				"direction": direction,
				"half_width": half_width,
				"surface": str(properties.get("surface", ""))
			})
			junctions[endpoint_key] = endpoint_records

		var vertices := PackedVector3Array()
		var indices := PackedInt32Array()

		for i in range(coordinates.size()):
			var point := Vector2(
				float(coordinates[i][0]) - ORIGIN_EAST,
				float(coordinates[i][1]) - ORIGIN_NORTH
			)

			var offset := Vector2.ZERO

			if i == 0:
				var next_point := Vector2(
					float(coordinates[i + 1][0]) - ORIGIN_EAST,
					float(coordinates[i + 1][1]) - ORIGIN_NORTH
				)
				var direction := (next_point - point).normalized()
				offset = Vector2(-direction.y, direction.x) * half_width

			elif i == coordinates.size() - 1:
				var previous_point := Vector2(
					float(coordinates[i - 1][0]) - ORIGIN_EAST,
					float(coordinates[i - 1][1]) - ORIGIN_NORTH
				)
				var direction := (point - previous_point).normalized()
				offset = Vector2(-direction.y, direction.x) * half_width

			else:
				var previous_point := Vector2(
					float(coordinates[i - 1][0]) - ORIGIN_EAST,
					float(coordinates[i - 1][1]) - ORIGIN_NORTH
				)
				var next_point := Vector2(
					float(coordinates[i + 1][0]) - ORIGIN_EAST,
					float(coordinates[i + 1][1]) - ORIGIN_NORTH
				)

				var previous_direction := (point - previous_point).normalized()
				var next_direction := (next_point - point).normalized()

				var previous_side := Vector2(-previous_direction.y, previous_direction.x)
				var next_side := Vector2(-next_direction.y, next_direction.x)

				var miter := previous_side + next_side

				if miter.length_squared() < 0.0001:
					offset = next_side * half_width
				else:
					miter = miter.normalized()
					var denominator := maxf(absf(miter.dot(next_side)), 0.25)
					var miter_length := minf(half_width / denominator, half_width * 3.0)
					offset = miter * miter_length

			vertices.append(Vector3(point.x + offset.x, 0.17, point.y + offset.y))
			vertices.append(Vector3(point.x - offset.x, 0.17, point.y - offset.y))

		for i in range(coordinates.size() - 1):
			var a := i * 2
			var b := a + 1
			var c := a + 2
			var d := a + 3

			indices.append_array(PackedInt32Array([a, c, b, b, c, d]))

		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_INDEX] = indices

		var surface_material := unknown_material
		if str(properties.get("surface", "")) == "asphalt":
			surface_material = asphalt_material

		var surface_tool := SurfaceTool.new()
		surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

		for index in indices:
			surface_tool.set_uv(Vector2.ZERO)
			surface_tool.add_vertex(vertices[index])

		surface_tool.generate_normals()
		surface_tool.commit(road_mesh)

		road_mesh.surface_set_material(
			road_mesh.get_surface_count() - 1,
			surface_material
		)

		rendered += 1

	var junction_mesh := ArrayMesh.new()
	var junction_count := 0

	for endpoint_key in junctions:
		var records: Array = junctions[endpoint_key]
		if records.size() < 2:
			continue

		if records.size() == 2:
			var direction_a: Vector2 = records[0]["direction"]
			var direction_b: Vector2 = records[1]["direction"]
			var bend_angle := rad_to_deg(direction_a.angle_to(direction_b))

			if absf(bend_angle) > 165.0:
				continue

		var edge_points := PackedVector2Array()
		var asphalt_count := 0

		for record in records:
			var endpoint_position: Vector2 = record["position"]
			var direction: Vector2 = record["direction"]
			var record_half_width: float = record["half_width"]

			var side := Vector2(-direction.y, direction.x) * record_half_width
			edge_points.append(endpoint_position + side)
			edge_points.append(endpoint_position - side)

			if str(record["surface"]) == "asphalt":
				asphalt_count += 1

		var hull := Geometry2D.convex_hull(edge_points)
		if hull.size() < 3:
			continue

		var triangles := Geometry2D.triangulate_polygon(hull)
		if triangles.size() < 3:
			continue

		var signed_area := 0.0
		for i in range(hull.size()):
			signed_area += hull[i].cross(hull[(i + 1) % hull.size()])

		var junction_tool := SurfaceTool.new()
		junction_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

		for i in range(0, triangles.size(), 3):
			var ia: int = triangles[i]
			var ib: int = triangles[i + 1]
			var ic: int = triangles[i + 2]

			if signed_area > 0.0:
				var temporary_index := ib
				ib = ic
				ic = temporary_index

			for vertex_index in [ia, ib, ic]:
				junction_tool.set_uv(Vector2.ZERO)
				junction_tool.add_vertex(Vector3(
					hull[vertex_index].x,
					0.18,
					hull[vertex_index].y
				))

		junction_tool.generate_normals()
		junction_tool.commit(junction_mesh)

		var junction_material := unknown_material
		if asphalt_count * 2 >= records.size():
			junction_material = asphalt_material

		junction_mesh.surface_set_material(
			junction_mesh.get_surface_count() - 1,
			junction_material
		)
		junction_count += 1

	print("ROAD DEBUG - Surface count: ", road_mesh.get_surface_count())
	print("ROAD DEBUG - Mesh bounds: ", road_mesh.get_aabb())
	print("ROAD DEBUG - Mesh valid: ", road_mesh.get_surface_count() > 0)

	var roads := MeshInstance3D.new()
	roads.name = "Mapped_Road_Surfaces"
	roads.mesh = road_mesh

	add_child(roads)

	if junction_count > 0:
		var junction_instance := MeshInstance3D.new()
		junction_instance.name = "Road_Junction_Surfaces"
		junction_instance.mesh = junction_mesh
		add_child(junction_instance)

	print("Road junctions rendered: ", junction_count)
	print("Road surfaces rendered: ", rendered)
	print("Road features skipped: ", skipped)

func _create_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "OverviewCamera"
	camera.position = Vector3(500.0, 540.0, -120.0)
	add_child(camera)
	camera.look_at(Vector3(500.0, 0.0, 350.0), Vector3.UP)
	camera.fov = 45.0
	camera.current = true

func _create_lighting() -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
	light.light_energy = 1.2
	light.shadow_enabled = false
	add_child(light)

	var environment_node := WorldEnvironment.new()
	var world := Environment.new()

	world.background_mode = Environment.BG_COLOR
	world.background_color = Color(0.48, 0.65, 0.82)
	world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color = Color(0.7, 0.7, 0.7)
	world.ambient_light_energy = 0.6

	environment_node.environment = world
	add_child(environment_node)
