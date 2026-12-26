const fs = require("fs");
const path = require("path");

const ROOT = __dirname;
const DATA = path.join(ROOT, "Data");

const INDEX = JSON.parse(
  fs.readFileSync(path.join(ROOT, "chunk-index.json"), "utf8")
);

if (!Array.isArray(INDEX.chunks)) {
  throw new Error("Invalid chunk-index.json: chunks must be an array.");
}

const DATASETS = [
  "buildings",
  "roads",
  "settlements",
  "rivers-streams",
  "drainage",
  "water-surfaces",
  "agriculture",
  "vegetation",
  "other-landuse",
  "poi-points",
  "poi-areas",
  "poi-lines"
];

const report = {
  world: INDEX.world,
  coordinate_system: INDEX.coordinate_system,
  chunk_count: INDEX.chunks.length,
  dataset_count: DATASETS.length,
  total_files: 0,
  total_bytes: 0,
  total_features: 0,
  total_geometry_objects: 0,
  total_empty_files: 0,
  total_missing_geometries: 0,
  datasets: {}
};

for (const dataset of DATASETS) {
  report.datasets[dataset] = {
    files: 0,
    bytes: 0,
    features: 0,
    geometry_objects: 0,
    empty_files: 0,
    geometry_types: {},
    features_with_feature_id: 0,
    features_with_osm_id: 0,
    features_with_name: 0,
    missing_geometry: 0,
    property_keys: {}
  };
}

// Inspect a geometry, including nested GeometryCollections.
function inspectGeometry(geometry, stats) {
  if (!geometry || !geometry.type) {
    stats.missing_geometry++;
    report.total_missing_geometries++;
    return;
  }

  stats.geometry_objects++;
  report.total_geometry_objects++;

  stats.geometry_types[geometry.type] =
    (stats.geometry_types[geometry.type] || 0) + 1;

  if (geometry.type === "GeometryCollection") {
    if (!Array.isArray(geometry.geometries)) {
      throw new Error(
        "Invalid GeometryCollection: geometries must be an array."
      );
    }

    for (const child of geometry.geometries) {
      inspectGeometry(child, stats);
    }
  }
}

// Inspect the properties and geometry of one GeoJSON Feature.
function inspectFeature(feature, stats, filename) {
  if (!feature || feature.type !== "Feature") {
    throw new Error("Invalid Feature in: " + filename);
  }

  stats.features++;
  report.total_features++;

  if (feature.id !== undefined && feature.id !== null) {
    stats.features_with_feature_id++;
  }

  const props = feature.properties || {};

  if (typeof props !== "object" || Array.isArray(props)) {
    throw new Error("Invalid Feature properties in: " + filename);
  }

  if (
    props["@id"] !== undefined ||
    props.osm_id !== undefined ||
    props.type_id !== undefined
  ) {
    stats.features_with_osm_id++;
  }

  if (props.name || props["name:fr"]) {
    stats.features_with_name++;
  }

  for (const key of Object.keys(props)) {
    stats.property_keys[key] =
      (stats.property_keys[key] || 0) + 1;
  }

  inspectGeometry(feature.geometry, stats);
}

// Inspect every chunk and every dataset.
for (const chunk of INDEX.chunks) {
  const folder = path.join(DATA, chunk.id);

  for (const dataset of DATASETS) {
    const filename = path.join(folder, dataset + ".geojson");
    const stats = report.datasets[dataset];

    if (!fs.existsSync(filename)) {
      throw new Error("Missing file: " + filename);
    }

    const content = fs.readFileSync(filename, "utf8");
    const bytes = Buffer.byteLength(content);

    stats.files++;
    stats.bytes += bytes;
    report.total_files++;
    report.total_bytes += bytes;

    if (bytes === 0) {
      stats.empty_files++;
      report.total_empty_files++;

      throw new Error("Zero-byte file: " + filename);
    }

    let json;

    try {
      json = JSON.parse(content);
    } catch (error) {
      throw new Error(
        "Invalid JSON in " + filename + ": " + error.message
      );
    }

    if (!json || typeof json !== "object") {
      throw new Error("Invalid GeoJSON object: " + filename);
    }

    // GeoJSON FeatureCollection.
    if (json.type === "FeatureCollection") {
      if (!Array.isArray(json.features)) {
        throw new Error(
          "Invalid FeatureCollection features array: " + filename
        );
      }

      if (json.features.length === 0) {
        stats.empty_files++;
        report.total_empty_files++;
      }

      for (const feature of json.features) {
        inspectFeature(feature, stats, filename);
      }
    }

    // GeoJSON Feature.
    else if (json.type === "Feature") {
      inspectFeature(json, stats, filename);
    }

    // GeoJSON GeometryCollection.
    else if (json.type === "GeometryCollection") {
      if (!Array.isArray(json.geometries)) {
        throw new Error(
          "Invalid GeometryCollection geometries array: " + filename
        );
      }

      if (json.geometries.length === 0) {
        stats.empty_files++;
        report.total_empty_files++;
      }

      for (const geometry of json.geometries) {
        inspectGeometry(geometry, stats);
      }
    }

    // Unknown GeoJSON root.
    else {
      throw new Error(
        "Unexpected GeoJSON root type (" +
        json.type +
        "): " +
        filename
      );
    }
  }
}

// Print overall results.
console.log("");
console.log("========== PARAKOU LIFE DATA AUDIT ==========");
console.log("World: " + report.world);
console.log("Coordinate system: " + report.coordinate_system);
console.log("Chunks: " + report.chunk_count);
console.log("Datasets: " + report.dataset_count);
console.log("Files: " + report.total_files);
console.log("Total features: " + report.total_features);
console.log("Geometry objects: " + report.total_geometry_objects);
console.log(
  "Total storage: " +
  (report.total_bytes / 1024 / 1024).toFixed(2) +
  " MB"
);
console.log("Empty files: " + report.total_empty_files);
console.log(
  "Missing geometries: " + report.total_missing_geometries
);

// Print individual dataset results.
console.log("");
console.log("========== DATASET BREAKDOWN ==========");

for (const [name, stats] of Object.entries(report.datasets)) {
  console.log("");
  console.log(name);
  console.log("  Files: " + stats.files);
  console.log("  Features: " + stats.features);
  console.log("  Geometry objects: " + stats.geometry_objects);
  console.log(
    "  Storage: " +
    (stats.bytes / 1024 / 1024).toFixed(2) +
    " MB"
  );
  console.log("  Empty files: " + stats.empty_files);
  console.log(
    "  Geometry types: " + JSON.stringify(stats.geometry_types)
  );
  console.log(
    "  Features with IDs: " + stats.features_with_feature_id
  );
  console.log(
    "  Features with OSM identifiers: " + stats.features_with_osm_id
  );
  console.log(
    "  Features with names: " + stats.features_with_name
  );
  console.log(
    "  Missing geometries: " + stats.missing_geometry
  );
}

// Save the complete audit report.
fs.writeFileSync(
  path.join(ROOT, "optimization-audit.json"),
  JSON.stringify(report, null, 2)
);

console.log("");
console.log("Full audit saved to:");
console.log("WorldChunks/optimization-audit.json");
console.log("");
console.log("READ-ONLY AUDIT COMPLETED.");
