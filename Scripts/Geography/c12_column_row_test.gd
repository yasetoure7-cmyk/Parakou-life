
extends Node3D

const DATA_ROOT := "res://GeographicData/WorldChunks/Optimized"

@export var chunk_id: String = "C12_R00"
@export var origin_east: float = 453000.0
@export var origin_north: float = 1022000.0
@export var max_buildings: int = 500
@export var max_roads: int = 200


func _ready() -> void:
	print("========== PARAKOU LIFE 3D TEST ==========")
	print("Chunk: ", chunk_id)
	print("Origin east: ", origin_east)
	print("Origin north: ", origin_north)

	_create_ground()
	_load_buildings()
	_load_roads()
	_create_camera()
	_create_lighting()

	print("========== 3D TEST SCENE READY ==========")


func _read_geojson(filename: String, optional: bool = false) -> Dictionary:
	var path := DATA_ROOT + "/Data/" + chunk_id + "/" + filename

	if not FileAccess.file_exists(path):
		if optional:
			print("Optional dataset absent: ", path)
			return {"features": []}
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
	var data := _read_geojson("buildings.geojson", true)
	var source_features: Array = data.get("features", [])
	var features: Array = []

	for source_index in range(source_features.size()):
		var source_feature: Dictionary = source_features[source_index]
		var source_geometry: Dictionary = source_feature.get("geometry", {})
		var geometry_type := str(source_geometry.get("type", ""))

		if geometry_type == "Polygon":
			features.append({
				"geometry": source_geometry,
				"properties": source_feature.get("properties", {}),
				"_source_index": source_index,
				"_part_index": 0
			})

		elif geometry_type == "MultiPolygon":
			var polygon_parts: Array = source_geometry.get("coordinates", [])

			for part_index in range(polygon_parts.size()):
				features.append({
					"geometry": {
						"type": "Polygon",
						"coordinates": polygon_parts[part_index]
					},
					"properties": source_feature.get("properties", {}),
					"_source_index": source_index,
					"_part_index": part_index
				})

	var roof_data: Dictionary = {}
	var needs_roof_data := false

	for feature in features:
		var geometry: Dictionary = feature.get("geometry", {})
		var rings: Array = geometry.get("coordinates", [])

		if rings.size() > 1:
			needs_roof_data = true
			break

	var roof_path := DATA_ROOT + "/Data/" + chunk_id + "/building-roof-triangles.json"

	if needs_roof_data and FileAccess.file_exists(roof_path):
		var roof_file := FileAccess.open(roof_path, FileAccess.READ)

		if roof_file != null:
			var parsed_roofs: Variant = JSON.parse_string(roof_file.get_as_text())

			if typeof(parsed_roofs) == TYPE_DICTIONARY:
				roof_data = parsed_roofs
			else:
				push_error("Invalid courtyard roof triangle JSON.")
		else:
			push_error("Cannot open courtyard roof data: " + roof_path)
	elif needs_roof_data:
		push_error("Missing courtyard roof data: " + roof_path)

	_audit_building_source(source_features, roof_data)

	print("BUILDING DEBUG - Source features: ", source_features.size())
	print("BUILDING DEBUG - Expanded polygon parts: ", features.size())
	print("BUILDING DEBUG - Courtyard roof entries: ", roof_data.size())

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rendered := 0
	var skipped := 0
	var courtyard_roofs := 0
	var courtyard_walls := 0

	for feature in features:
		if rendered >= max_buildings:
			break

		var geometry: Dictionary = feature.get("geometry", {})

		if geometry.get("type", "") != "Polygon":
			skipped += 1
			continue

		var rings: Array = geometry.get("coordinates", [])

		if rings.is_empty():
			skipped += 1
			continue

		var polygon := PackedVector2Array()
		var footprint_area := 0.0
		var valid_rings := true

		for ring_index in range(rings.size()):
			var ring: Array = rings[ring_index]

			if ring.size() < 4:
				valid_rings = false
				break

			var ring_area := 0.0
			var base_x := float(ring[0][0])
			var base_y := float(ring[0][1])

			for i in range(ring.size() - 1):
				var coordinate_a: Array = ring[i]
				var coordinate_b: Array = ring[i + 1]

				var point_a := Vector2(
					float(coordinate_a[0]) - origin_east,
					float(coordinate_a[1]) - origin_north
				)

				var ax := float(coordinate_a[0]) - base_x
				var ay := float(coordinate_a[1]) - base_y
				var bx := float(coordinate_b[0]) - base_x
				var by := float(coordinate_b[1]) - base_y

				ring_area += ax * by - ay * bx

				if ring_index == 0:
					polygon.append(point_a)

			ring_area = absf(ring_area) * 0.5

			if ring_index == 0:
				footprint_area += ring_area
			else:
				footprint_area -= ring_area

		if not valid_rings or polygon.size() < 3 or footprint_area <= 0.0:
			skipped += 1
			continue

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

		if rings.size() > 1:
			var roof_key := str(
				int(feature.get("_source_index", -1))
			) + ":" + str(
				int(feature.get("_part_index", 0))
			)

			if not roof_data.has(roof_key):
				skipped += 1
				continue

			var roof_entry: Dictionary = roof_data[roof_key]
			var roof_triangles: Array = roof_entry.get("triangles", [])

			if roof_triangles.is_empty():
				skipped += 1
				continue

			for triangle_value in roof_triangles:
				var triangle_points: Array = triangle_value

				if triangle_points.size() != 3:
					continue

				for point_value in triangle_points:
					var point: Array = point_value

					surface.add_vertex(Vector3(
						float(point[0]),
						height,
						float(point[1])
					))

			courtyard_roofs += 1

		else:
			var triangles := Geometry2D.triangulate_polygon(polygon)

			if triangles.is_empty() and polygon.size() == 3:
				triangles = PackedInt32Array([0, 1, 2])

			if triangles.is_empty():
				skipped += 1
				continue

			for i in range(0, triangles.size(), 3):
				var a: Vector2 = polygon[triangles[i]]
				var b: Vector2 = polygon[triangles[i + 1]]
				var c: Vector2 = polygon[triangles[i + 2]]

				surface.add_vertex(Vector3(a.x, height, a.y))
				surface.add_vertex(Vector3(b.x, height, b.y))
				surface.add_vertex(Vector3(c.x, height, c.y))

		for ring_index in range(rings.size()):
			var wall_ring: Array = rings[ring_index]

			for i in range(wall_ring.size() - 1):
				var coordinate_a: Array = wall_ring[i]
				var coordinate_b: Array = wall_ring[i + 1]

				var a := Vector2(
					float(coordinate_a[0]) - origin_east,
					float(coordinate_a[1]) - origin_north
				)

				var b := Vector2(
					float(coordinate_b[0]) - origin_east,
					float(coordinate_b[1]) - origin_north
				)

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

			if ring_index > 0:
				courtyard_walls += 1

		rendered += 1

	print("Buildings rendered: ", rendered)
	print("Building footprints skipped: ", skipped)
	print("Courtyard roofs rendered: ", courtyard_roofs)
	print("Courtyard wall rings rendered: ", courtyard_walls)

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

			print("BUILDING MESH AABB: ", buildings.get_aabb())
			print("BUILDING MESH VISIBLE: ", buildings.visible)


func _ring_area(ring: Array) -> float:
	if ring.size() < 4:
		return 0.0

	var origin_e := float(ring[0][0])
	var origin_n := float(ring[0][1])

	var total := 0.0

	for i in range(ring.size() - 1):
		var a: Array = ring[i]
		var b: Array = ring[i + 1]

		var point_a := Vector2(
			float(a[0]) - origin_e,
			float(a[1]) - origin_n
		)

		var point_b := Vector2(
			float(b[0]) - origin_e,
			float(b[1]) - origin_n
		)

		total += point_a.cross(point_b)

	return absf(total) * 0.5


func _audit_building_source(
	source_features: Array,
	roof_data: Dictionary
) -> void:
	var expanded := 0
	var invalid := 0
	var courtyard_count := 0
	var missing_roofs := 0
	var roof_area_mismatches := 0

	for source_index in range(source_features.size()):
		var source_feature: Dictionary = source_features[source_index]
		var geometry: Dictionary = source_feature.get("geometry", {})
		var geometry_type := str(geometry.get("type", ""))
		var polygons: Array = []

		if geometry_type == "Polygon":
			polygons.append(geometry.get("coordinates", []))
		elif geometry_type == "MultiPolygon":
			polygons = geometry.get("coordinates", [])
		else:
			invalid += 1
			continue

		for part_index in range(polygons.size()):
			expanded += 1
			var rings: Array = polygons[part_index]

			if rings.is_empty():
				invalid += 1
				continue

			var valid := true
			var outer := PackedVector2Array()

			for ring_index in range(rings.size()):
				var ring: Array = rings[ring_index]

				if ring.size() < 4:
					valid = false
					break

				for i in range(ring.size() - 1):
					var coordinate: Array = ring[i]

					if coordinate.size() < 2:
						valid = false
						break

					if ring_index == 0:
						outer.append(Vector2(
							float(coordinate[0]) - origin_east,
							float(coordinate[1]) - origin_north
						))

				if not valid:
					break

			if not valid or outer.size() < 3:
				invalid += 1
				continue

			if _ring_area(rings[0]) <= 0.000001:
				invalid += 1
				continue

			if rings.size() > 1:
				courtyard_count += 1
				var roof_key := str(source_index) + ":" + str(part_index)

				if not roof_data.has(roof_key):
					missing_roofs += 1
					invalid += 1
					continue

				var roof_entry: Dictionary = roof_data[roof_key]
				var roof_triangles: Array = roof_entry.get("triangles", [])

				var expected_area := _ring_area(rings[0])

				for hole_index in range(1, rings.size()):
					expected_area -= _ring_area(rings[hole_index])

				var actual_area := 0.0
				var valid_roof := not roof_triangles.is_empty()

				for triangle_value in roof_triangles:
					var triangle: Array = triangle_value

					if triangle.size() != 3:
						valid_roof = false
						break

					var a: Array = triangle[0]
					var b: Array = triangle[1]
					var c: Array = triangle[2]

					if a.size() < 2 or b.size() < 2 or c.size() < 2:
						valid_roof = false
						break

					var pa := Vector2(float(a[0]), float(a[1]))
					var pb := Vector2(float(b[0]), float(b[1]))
					var pc := Vector2(float(c[0]), float(c[1]))

					actual_area += absf(
						(pb - pa).cross(pc - pa)
					) * 0.5

				var tolerance := maxf(0.05, expected_area * 0.001)

				if not valid_roof or expected_area <= 0.0:
					roof_area_mismatches += 1
					invalid += 1
				elif absf(actual_area - expected_area) > tolerance:
					roof_area_mismatches += 1
					invalid += 1

			else:
				var triangles := Geometry2D.triangulate_polygon(outer)

				if triangles.is_empty() and outer.size() == 3:
					triangles = PackedInt32Array([0, 1, 2])

				if triangles.is_empty():
					print("AUDIT TRIANGULATION FAILED")
					print("Source index: ", source_index)
					print("Part index: ", part_index)
					print("Outer vertices: ", outer.size())
					print("Outer area: ", _ring_area(rings[0]))
					invalid += 1

	print("========== FULL BUILDING SOURCE AUDIT ==========")
	print("Building source features: ", source_features.size())
	print("Expanded polygon parts audited: ", expanded)
	print("Courtyard parts audited: ", courtyard_count)
	print("Missing courtyard roofs: ", missing_roofs)
	print("Courtyard roof area mismatches: ", roof_area_mismatches)
	print("Invalid building parts/features: ", invalid)
	print("========== END BUILDING SOURCE AUDIT ==========")


func _load_roads() -> void:
	var data := _read_geojson("roads.geojson", true)
	var source_features: Array = data.get("features", [])
	var features: Array = []

	for source_feature in source_features:
		var source_geometry: Dictionary = source_feature.get("geometry", {})
		var geometry_type := str(source_geometry.get("type", ""))

		if geometry_type == "LineString":
			features.append(source_feature)
		elif geometry_type == "MultiLineString":
			var line_parts: Array = source_geometry.get("coordinates", [])

			for line_part in line_parts:
				features.append({
					"geometry": {
						"type": "LineString",
						"coordinates": line_part
					},
					"properties": source_feature.get("properties", {})
				})
		else:
			features.append(source_feature)

	print("ROAD DEBUG - Source features: ", source_features.size())
	print("ROAD DEBUG - Expanded road parts: ", features.size())

	var road_mesh := ArrayMesh.new()

	var asphalt_material := StandardMaterial3D.new()
	asphalt_material.albedo_color = Color(0.10, 0.10, 0.11)
	asphalt_material.roughness = 1.0
	asphalt_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var unknown_material := StandardMaterial3D.new()
	unknown_material.albedo_color = Color(0.32, 0.29, 0.23)
	unknown_material.roughness = 1.0
	unknown_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var rendered := 0
	var skipped := 0
	var junctions: Dictionary = {}

	for feature in features:
		if rendered >= max_roads:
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
				float(endpoint[0]) - origin_east,
				float(endpoint[1]) - origin_north
			)

			var adjacent_position := Vector2(
				float(adjacent[0]) - origin_east,
				float(adjacent[1]) - origin_north
			)

			var direction := (adjacent_position - endpoint_position).normalized()

			var endpoint_key := (
				str(round(float(endpoint[0]) * 100.0) / 100.0)
				+ ","
				+ str(round(float(endpoint[1]) * 100.0) / 100.0)
			)

			if not junctions.has(endpoint_key):
				junctions[endpoint_key] = []

			var endpoint_records: Array = junctions[endpoint_key]

			endpoint_records.append({
				"position": endpoint_position,
				"direction": direction,
				"half_width": half_width
			})

			junctions[endpoint_key] = endpoint_records

		var vertices := PackedVector3Array()
		var indices := PackedInt32Array()

		for i in range(coordinates.size()):
			var point := Vector2(
				float(coordinates[i][0]) - origin_east,
				float(coordinates[i][1]) - origin_north
			)

			var offset := Vector2.ZERO

			if i == 0:
				var next_point := Vector2(
					float(coordinates[i + 1][0]) - origin_east,
					float(coordinates[i + 1][1]) - origin_north
				)

				var direction := (next_point - point).normalized()
				offset = Vector2(-direction.y, direction.x) * half_width

			elif i == coordinates.size() - 1:
				var previous_point := Vector2(
					float(coordinates[i - 1][0]) - origin_east,
					float(coordinates[i - 1][1]) - origin_north
				)

				var direction := (point - previous_point).normalized()
				offset = Vector2(-direction.y, direction.x) * half_width

			else:
				var previous_point := Vector2(
					float(coordinates[i - 1][0]) - origin_east,
					float(coordinates[i - 1][1]) - origin_north
				)

				var next_point := Vector2(
					float(coordinates[i + 1][0]) - origin_east,
					float(coordinates[i + 1][1]) - origin_north
				)

				var previous_direction := (point - previous_point).normalized()
				var next_direction := (next_point - point).normalized()

				var previous_side := Vector2(
					-previous_direction.y,
					previous_direction.x
				)

				var next_side := Vector2(
					-next_direction.y,
					next_direction.x
				)

				var miter := previous_side + next_side

				if miter.length_squared() < 0.0001:
					offset = next_side * half_width
				else:
					miter = miter.normalized()

					var denominator := maxf(
						absf(miter.dot(next_side)),
						0.25
					)

					var miter_length := minf(
						half_width / denominator,
						half_width * 3.0
					)

					offset = miter * miter_length

			vertices.append(Vector3(
				point.x + offset.x,
				0.17,
				point.y + offset.y
			))

			vertices.append(Vector3(
				point.x - offset.x,
				0.17,
				point.y - offset.y
			))

		for i in range(coordinates.size() - 1):
			var a := i * 2
			var b := a + 1
			var c := a + 2
			var d := a + 3

			indices.append_array(PackedInt32Array([
				a, c, b,
				b, c, d
			]))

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

			var bend_angle := rad_to_deg(
				direction_a.angle_to(direction_b)
			)

			if absf(bend_angle) > 165.0:
				continue

		var edge_points := PackedVector2Array()

		for record in records:
			var endpoint_position: Vector2 = record["position"]
			var direction: Vector2 = record["direction"]
			var record_half_width: float = record["half_width"]

			var overlap_position := endpoint_position + direction * 0.35
			var side := Vector2(
				-direction.y,
				direction.x
			) * record_half_width

			edge_points.append(overlap_position + side)
			edge_points.append(overlap_position - side)

		var hull := Geometry2D.convex_hull(edge_points)

		if hull.size() < 3:
			continue

		var triangles := Geometry2D.triangulate_polygon(hull)

		if triangles.size() < 3:
			continue

		var signed_area := 0.0

		for i in range(hull.size()):
			signed_area += hull[i].cross(
				hull[(i + 1) % hull.size()]
			)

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

			junction_tool.add_vertex(Vector3(
				hull[ia].x,
				0.175,
				hull[ia].y
			))

			junction_tool.add_vertex(Vector3(
				hull[ib].x,
				0.175,
				hull[ib].y
			))

			junction_tool.add_vertex(Vector3(
				hull[ic].x,
				0.175,
				hull[ic].y
			))

		junction_tool.generate_normals()
		junction_tool.commit(junction_mesh)
		junction_count += 1

	if road_mesh.get_surface_count() > 0:
		var roads := MeshInstance3D.new()
		roads.name = "Combined_Roads"
		roads.mesh = road_mesh
		add_child(roads)

		print("ROAD MESH AABB: ", roads.get_aabb())
		print("ROAD MESH VISIBLE: ", roads.visible)

	if junction_mesh.get_surface_count() > 0:
		var junctions_instance := MeshInstance3D.new()
		junctions_instance.name = "Road_Junctions"
		junctions_instance.mesh = junction_mesh
		junctions_instance.material_override = asphalt_material
		add_child(junctions_instance)

	print("ROAD DEBUG - Surface count: ", road_mesh.get_surface_count())
	print("ROAD DEBUG - Mesh valid: ", road_mesh.get_surface_count() > 0)
	print("Road junctions rendered: ", junction_count)
	print("Road surfaces rendered: ", rendered)
	print("Road features skipped: ", skipped)


func _create_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "Test_Camera"

	add_child(camera)

	camera.position = Vector3(500.0, 1100.0, 500.0)

	camera.look_at(
		Vector3(500.0, 0.0, 500.0),
		Vector3.FORWARD
	)

	camera.fov = 60.0
	camera.near = 0.1
	camera.far = 5000.0
	camera.make_current()

	print("CAMERA POSITION: ", camera.global_position)
	print("CAMERA CURRENT: ", camera.current)
	print("CAMERA TARGET: ", Vector3(500.0, 0.0, 500.0))


func _create_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)

	var environment := WorldEnvironment.new()
	environment.name = "World_Environment"

	var environment_data := Environment.new()
	environment_data.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()

	sky_material.sky_top_color = Color(0.18, 0.35, 0.58)
	sky_material.sky_horizon_color = Color(0.65, 0.72, 0.82)
	sky_material.ground_bottom_color = Color(0.20, 0.19, 0.17)
	sky_material.ground_horizon_color = Color(0.55, 0.49, 0.34)

	sky.sky_material = sky_material
	environment_data.sky = sky
	environment.environment = environment_data

	add_child(environment)
