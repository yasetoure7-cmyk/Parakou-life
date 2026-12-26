extends Node3D

const DATA_ROOT := "res://GeographicData/WorldChunks/Optimized"

func _ready() -> void:
    print("")
    print("========================================")
    print("       PARAKOU LIFE GEODATA TEST")
    print("========================================")

    var config = _read_json(DATA_ROOT + "/world_config.json")
    var index = _read_json(DATA_ROOT + "/chunk-index.json")

    if not config is Dictionary or not index is Dictionary:
        push_error("Could not load world configuration or chunk index.")
        return

    var origin_x := float(config.get("world_origin_easting", 441000))
    var origin_z := float(config.get("world_origin_northing", 1022000))

    print("World: ", config.get("world_name"))
    print("Coordinate system: ", config.get("coordinate_system"))
    print("Total chunks: ", index.get("total_chunks"))
    print("Chunk size: ", config.get("chunk_size_meters"), " metres")
    print("World origin: ", origin_x, ", ", origin_z)

    var records: Array = index.get("chunks", [])
    print("Chunk records loaded: ", records.size())

    print("")
    print("========== DATASET TESTS ==========")

    var samples := [
        ["C00_R11", "buildings"],
        ["C00_R11", "roads"],
        ["C02_R17", "settlements"],
        ["C00_R13", "rivers-streams"],
        ["C04_R15", "drainage"],
        ["C01_R12", "water-surfaces"],
        ["C09_R10", "agriculture"],
        ["C07_R11", "vegetation"],
        ["C01_R13", "other-landuse"],
        ["C08_R10", "poi-points"],
        ["C04_R08", "poi-areas"],
        ["C04_R08", "poi-lines"]
    ]

    var passed := 0
    var failed := 0

    for sample in samples:
        if _test_dataset(
            str(sample[0]),
            str(sample[1]),
            records,
            origin_x,
            origin_z
        ):
            passed += 1
        else:
            failed += 1

    print("")
    print("========== FINAL RESULT ==========")
    print("Passed: ", passed)
    print("Failed: ", failed)

    if failed == 0:
        print("SUCCESS: ALL 12 DATASET SAMPLES LOADED.")
    else:
        push_warning("Some dataset tests need investigation.")

    print("========================================")


func _read_json(file_path: String) -> Variant:
    if not FileAccess.file_exists(file_path):
        push_error("File not found: " + file_path)
        return null

    var content := FileAccess.get_file_as_string(file_path)
    var result = JSON.parse_string(content)

    if result == null:
        push_error("Invalid JSON: " + file_path)

    return result


func _test_dataset(
    chunk_id: String,
    dataset: String,
    records: Array,
    origin_x: float,
    origin_z: float
) -> bool:

    var chunk_found := false
    var chunk_record: Dictionary = {}

    for record in records:
        if record.get("id", "") == chunk_id:
            chunk_found = true
            chunk_record = record
            break

    if not chunk_found:
        print("FAIL: Chunk missing from index: ", chunk_id)
        return false

    var file_path := DATA_ROOT + "/Data/" + chunk_id + "/" + dataset + ".geojson"
    var data = _read_json(file_path)

    if not data is Dictionary:
        print("FAIL: Could not read ", dataset)
        return false

    if data.get("type", "") != "FeatureCollection":
        print("FAIL: Incorrect GeoJSON root: ", dataset)
        return false

    var features: Array = data.get("features", [])

    if features.is_empty():
        print("FAIL: No features in ", dataset)
        return false

    var feature: Dictionary = features[0]
    var geometry: Dictionary = feature.get("geometry", {})
    var geometry_type: String = str(geometry.get("type", ""))

    var coordinates: Array = _first_coordinate(
        geometry.get("coordinates", [])
    )

    if coordinates.size() < 2:
        print("FAIL: Invalid coordinates in ", dataset)
        return false

    var east := float(coordinates[0])
    var north := float(coordinates[1])

    var godot_x := east - origin_x
    var godot_z := north - origin_z

    var inside_chunk := (
        east >= float(chunk_record.get("min_easting", 0))
        and east <= float(chunk_record.get("max_easting", 0))
        and north >= float(chunk_record.get("min_northing", 0))
        and north <= float(chunk_record.get("max_northing", 0))
    )

    print("PASS: ", dataset)
    print("  Chunk: ", chunk_id)
    print("  Features: ", features.size())
    print("  Geometry: ", geometry_type)
    print("  UTM: ", east, ", ", north)
    print("  Godot X/Z: ", godot_x, ", ", godot_z)
    print("  Inside chunk bounds: ", inside_chunk)

    return true


func _first_coordinate(value: Variant) -> Array:
    if not value is Array:
        return []

    if value.size() >= 2:
        var first_type := typeof(value[0])
        var second_type := typeof(value[1])

        if (
            (first_type == TYPE_INT or first_type == TYPE_FLOAT)
            and
            (second_type == TYPE_INT or second_type == TYPE_FLOAT)
        ):
            return [float(value[0]), float(value[1])]

    for child in value:
        var result := _first_coordinate(child)

        if not result.is_empty():
            return result

    return []
