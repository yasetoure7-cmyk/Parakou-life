const fs = require("fs");
const path = require("path");

const index = JSON.parse(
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

const SOURCE = "WorldChunks/Data";
const OUTPUT = "WorldChunks/Optimized/Data";

let checked = 0;
let preserved = 0;
let skipped = 0;
let features = 0;
let failures = [];

for (const chunk of index.chunks) {
  for (const dataset of datasets) {
    const filename = dataset + ".geojson";

    const sourcePath = path.join(SOURCE, chunk.id, filename);
    const outputPath = path.join(OUTPUT, chunk.id, filename);

    checked++;

    const source = JSON.parse(
      fs.readFileSync(sourcePath, "utf8")
    );

    let empty = false;
    let count = 0;

    if (source.type === "FeatureCollection") {
      count = (source.features || []).length;
      empty = count === 0;
    } else if (source.type === "Feature") {
      count = 1;
    } else if (source.type === "GeometryCollection") {
      empty = (source.geometries || []).length === 0;
    }

    features += count;

    if (empty) {
      if (fs.existsSync(outputPath)) {
        failures.push("Empty file was not skipped: " + outputPath);
      } else {
        skipped++;
      }
      continue;
    }

    if (!fs.existsSync(outputPath)) {
      failures.push("Missing optimized file: " + outputPath);
      continue;
    }

    const optimized = JSON.parse(
      fs.readFileSync(outputPath, "utf8")
    );

    if (JSON.stringify(source) !== JSON.stringify(optimized)) {
      failures.push("Content mismatch: " + outputPath);
      continue;
    }

    preserved++;
  }
}

const configSame =
  fs.readFileSync("WorldChunks/world_config.json", "utf8") ===
  fs.readFileSync("WorldChunks/Optimized/world_config.json", "utf8");

const indexSame =
  fs.readFileSync("WorldChunks/chunk-index.json", "utf8") ===
  fs.readFileSync("WorldChunks/Optimized/chunk-index.json", "utf8");

console.log("\n========== OPTIMIZATION VERIFICATION ==========");
console.log("Source files checked:", checked);
console.log("Non-empty files preserved exactly:", preserved);
console.log("Empty files correctly skipped:", skipped);
console.log("Source features checked:", features);
console.log("World config copied exactly:", configSame);
console.log("Chunk index copied exactly:", indexSame);
console.log("Failures:", failures.length);

if (failures.length > 0) {
  console.log("\nFAILURE DETAILS:");
  console.log(failures.slice(0, 20).join("\n"));
  process.exitCode = 1;
} else if (!configSame || !indexSame) {
  console.log("FAIL: Metadata mismatch.");
  process.exitCode = 1;
} else {
  console.log("SUCCESS: OPTIMIZED DATA MATCHES ORIGINAL CONTENT.");
}
