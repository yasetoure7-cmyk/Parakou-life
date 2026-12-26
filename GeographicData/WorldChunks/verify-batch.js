const fs = require("fs");
const path = require("path");

const chunkIndex = JSON.parse(
  fs.readFileSync("WorldChunks/chunk-index.json", "utf8")
);

const datasets = [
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

const chunks = chunkIndex.chunks.slice(500, 550);

let filesChecked = 0;
let featuresChecked = 0;
let coordinatesChecked = 0;
let failures = [];

function inspectGeometry(geometry, bounds, result) {
  if (!geometry) return;

  if (geometry.type === "GeometryCollection") {
    for (const child of geometry.geometries || []) {
      inspectGeometry(child, bounds, result);
    }
    return;
  }

  function visit(value) {
    if (
      Array.isArray(value) &&
      typeof value[0] === "number" &&
      typeof value[1] === "number"
    ) {
      const [x, y] = value;
      result.coordinates++;
      coordinatesChecked++;

      if (
        x < bounds.min_easting - 0.001 ||
        x > bounds.max_easting + 0.001 ||
        y < bounds.min_northing - 0.001 ||
        y > bounds.max_northing + 0.001
      ) {
        result.outside++;
      }
    } else if (Array.isArray(value)) {
      for (const child of value) visit(child);
    }
  }

  visit(geometry.coordinates);
}

for (const chunk of chunks) {
  const dir = path.join("WorldChunks/Data", chunk.id);
  let chunkFailures = 0;
  let chunkFeatures = 0;

  for (const dataset of datasets) {
    const file = path.join(dir, dataset + ".geojson");

    try {
      if (!fs.existsSync(file)) {
        throw new Error("Missing file");
      }

      const data = JSON.parse(fs.readFileSync(file, "utf8"));

      if (
        data.type !== "FeatureCollection" &&
        data.type !== "GeometryCollection"
      ) {
        throw new Error("Invalid GeoJSON type: " + data.type);
      }

      const result = { coordinates: 0, outside: 0 };

      if (data.type === "FeatureCollection") {
        for (const feature of data.features) {
          chunkFeatures++;
          featuresChecked++;
          inspectGeometry(feature.geometry, chunk, result);
        }
      } else {
        for (const geometry of data.geometries) {
          chunkFeatures++;
          featuresChecked++;
          inspectGeometry(geometry, chunk, result);
        }
      }

      if (result.outside > 0) {
        throw new Error(
          result.outside + " coordinates outside boundary"
        );
      }

      filesChecked++;
    } catch (error) {
      chunkFailures++;
      failures.push({
        chunk: chunk.id,
        dataset,
        error: error.message
      });
    }
  }

  console.log(
    `${chunkFailures === 0 ? "PASS" : "FAIL"} ${chunk.id}: ` +
    `${chunkFeatures} features`
  );
}

console.log("\n========== BATCH 1 QA SUMMARY ==========");
console.log("Chunks checked:", chunks.length);
console.log("Files checked:", filesChecked);
console.log("Features checked:", featuresChecked);
console.log("Coordinates checked:", coordinatesChecked);
console.log("Failures:", failures.length);

if (failures.length) {
  console.log("\nFailure details:");
  console.log(JSON.stringify(failures, null, 2));
  process.exitCode = 1;
} else {
  console.log("\nAll exported chunk geometries passed.");
}
