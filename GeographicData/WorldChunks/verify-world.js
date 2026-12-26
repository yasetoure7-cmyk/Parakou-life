const fs = require("fs");
const path = require("path");

const ROOT = __dirname;
const DATA = path.join(ROOT, "Data");
const INDEX_FILE = path.join(ROOT, "chunk-index.json");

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

const TOLERANCE = 0.001;
const index = JSON.parse(fs.readFileSync(INDEX_FILE, "utf8"));
const chunks = index.chunks;

let failures = 0;
let filesChecked = 0;
let featuresChecked = 0;
let coordinatesChecked = 0;

function fail(message) {
  failures++;
  console.log("FAIL " + message);
}

function inspectCoordinates(value, bounds, context) {
  if (!Array.isArray(value)) return;

  if (
    value.length >= 2 &&
    typeof value[0] === "number" &&
    typeof value[1] === "number"
  ) {
    const [x, y] = value;

    coordinatesChecked++;

    if (!Number.isFinite(x) || !Number.isFinite(y)) {
      fail(context + ": invalid coordinate");
      return;
    }

    if (
      x < bounds.min_easting - TOLERANCE ||
      x > bounds.max_easting + TOLERANCE ||
      y < bounds.min_northing - TOLERANCE ||
      y > bounds.max_northing + TOLERANCE
    ) {
      fail(context + ": coordinate outside chunk bounds");
    }

    return;
  }

  for (const item of value) {
    inspectCoordinates(item, bounds, context);
  }
}

function inspectGeometry(geometry, bounds, context) {
  if (!geometry) return;

  if (geometry.type === "GeometryCollection") {
    for (const child of geometry.geometries || []) {
      inspectGeometry(child, bounds, context);
    }
    return;
  }

  inspectCoordinates(geometry.coordinates, bounds, context);
}

if (!Array.isArray(chunks)) {
  throw new Error("chunk-index.json does not contain a chunks array");
}

if (chunks.length !== 530) {
  fail("Expected 530 chunks, found " + chunks.length);
}

if (index.total_chunks !== chunks.length) {
  fail("chunk-index total_chunks does not match its chunks array");
}

const ids = new Set();

for (const chunk of chunks) {
  const id = chunk.id;

  if (ids.has(id)) {
    fail("Duplicate chunk ID: " + id);
    continue;
  }

  ids.add(id);

  const folder = path.join(DATA, id);

  if (!fs.existsSync(folder)) {
    fail(id + ": missing chunk folder");
    continue;
  }

  const bounds = chunk;

  for (const dataset of DATASETS) {
    const file = path.join(folder, dataset + ".geojson");

    if (!fs.existsSync(file)) {
      fail(id + ": missing " + dataset + ".geojson");
      continue;
    }

    filesChecked++;

    let json;

    try {
      json = JSON.parse(fs.readFileSync(file, "utf8"));
    } catch (error) {
      fail(id + "/" + dataset + ": invalid JSON");
      continue;
    }

    const context = id + "/" + dataset;
    let features = [];

    if (json.type === "FeatureCollection") {
      features = json.features || [];
    } else if (json.type === "Feature") {
      features = [json];
    } else if (json.type === "GeometryCollection") {
      features = json.geometries || [];
    } else if (json.type) {
      features = [json];
    } else {
      fail(context + ": unrecognized GeoJSON structure");
      continue;
    }

    for (const feature of features) {
      featuresChecked++;

      if (feature.type === "Feature") {
        inspectGeometry(feature.geometry, bounds, context);
      } else {
        inspectGeometry(feature, bounds, context);
      }
    }
  }
}

if (fs.existsSync(DATA)) {
  const actualFolders = fs.readdirSync(DATA, { withFileTypes: true })
    .filter(entry => entry.isDirectory())
    .map(entry => entry.name);

  for (const folder of actualFolders) {
    if (!ids.has(folder)) {
      fail("Unexpected chunk folder: " + folder);
    }
  }
} else {
  fail("WorldChunks/Data directory is missing");
}

console.log("");
console.log("========== WHOLE WORLD QA SUMMARY ==========");
console.log("Chunks in index: " + chunks.length);
console.log("Unique chunk IDs: " + ids.size);
console.log("Expected GeoJSON files: " + (chunks.length * DATASETS.length));
console.log("Files checked: " + filesChecked);
console.log("Features checked: " + featuresChecked);
console.log("Coordinates checked: " + coordinatesChecked);
console.log("Failures: " + failures);

if (failures === 0 &&
    filesChecked === chunks.length * DATASETS.length) {
  console.log("");
  console.log("SUCCESS: ALL WORLD CHUNKS PASSED CONSOLIDATED QA.");
} else {
  console.log("");
  console.log("WHOLE WORLD QA FAILED. Review the failures above.");
  process.exitCode = 1;
}
