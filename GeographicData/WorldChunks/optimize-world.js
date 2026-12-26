const fs = require("fs");
const path = require("path");

const index = JSON.parse(
  fs.readFileSync("WorldChunks/chunk-index.json", "utf8")
);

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

const SOURCE = "WorldChunks/Data";
const OUTPUT = "WorldChunks/Optimized/Data";

if (fs.existsSync(OUTPUT)) {
  throw new Error(
    "Optimized output already exists. Stopping to protect existing files."
  );
}

let totalFiles = 0;
let writtenFiles = 0;
let skippedFiles = 0;
let totalFeatures = 0;
let sourceBytes = 0;
let optimizedBytes = 0;

const report = {
  world: "PARAKOU LIFE",
  chunks: index.chunks.length,
  datasets: DATASETS.length,
  total_files: 0,
  written_files: 0,
  skipped_empty_files: 0,
  total_features: 0,
  source_bytes: 0,
  optimized_bytes: 0,
  datasets_summary: {}
};

for (const dataset of DATASETS) {
  report.datasets_summary[dataset] = {
    files: 0,
    written: 0,
    skipped_empty: 0,
    features: 0,
    source_bytes: 0,
    optimized_bytes: 0
  };
}

for (const chunk of index.chunks) {
  const outputChunk = path.join(OUTPUT, chunk.id);
  fs.mkdirSync(outputChunk, { recursive: true });

  for (const dataset of DATASETS) {
    const filename = path.join(
      SOURCE,
      chunk.id,
      dataset + ".geojson"
    );

    if (!fs.existsSync(filename)) {
      throw new Error("Missing source file: " + filename);
    }

    const raw = fs.readFileSync(filename, "utf8");
    const json = JSON.parse(raw);
    const bytes = Buffer.byteLength(raw);

    totalFiles++;
    sourceBytes += bytes;

    const stats = report.datasets_summary[dataset];
    stats.files++;
    stats.source_bytes += bytes;

    let empty = false;
    let featureCount = 0;

    if (json.type === "FeatureCollection") {
      featureCount = (json.features || []).length;
      empty = featureCount === 0;
    } else if (json.type === "Feature") {
      featureCount = 1;
    } else if (json.type === "GeometryCollection") {
      empty = (json.geometries || []).length === 0;
    } else {
      throw new Error(
        "Unsupported GeoJSON root in " + filename +
        ": " + json.type
      );
    }

    totalFeatures += featureCount;
    stats.features += featureCount;

    if (empty) {
      skippedFiles++;
      stats.skipped_empty++;
      continue;
    }

    const compact = JSON.stringify(json) + "\n";
    const destination = path.join(
      outputChunk,
      dataset + ".geojson"
    );

    fs.writeFileSync(destination, compact);

    const outputBytes = Buffer.byteLength(compact);

    writtenFiles++;
    optimizedBytes += outputBytes;

    stats.written++;
    stats.optimized_bytes += outputBytes;
  }
}

fs.mkdirSync("WorldChunks/Optimized", { recursive: true });

fs.copyFileSync(
  "WorldChunks/chunk-index.json",
  "WorldChunks/Optimized/chunk-index.json"
);

fs.copyFileSync(
  "WorldChunks/world_config.json",
  "WorldChunks/Optimized/world_config.json"
);

report.total_files = totalFiles;
report.written_files = writtenFiles;
report.skipped_empty_files = skippedFiles;
report.total_features = totalFeatures;
report.source_bytes = sourceBytes;
report.optimized_bytes = optimizedBytes;

fs.writeFileSync(
  "WorldChunks/Optimized/optimization-report.json",
  JSON.stringify(report, null, 2) + "\n"
);

console.log("\n========== OPTIMIZATION COMPLETE ==========");
console.log("Chunks:", index.chunks.length);
console.log("Datasets:", DATASETS.length);
console.log("Source files read:", totalFiles);
console.log("Non-empty files written:", writtenFiles);
console.log("Empty files skipped:", skippedFiles);
console.log("Features preserved:", totalFeatures);
console.log("Source data size:", (sourceBytes / 1048576).toFixed(2), "MB");
console.log("Optimized data size:", (optimizedBytes / 1048576).toFixed(2), "MB");
console.log(
  "Optimization report: WorldChunks/Optimized/optimization-report.json"
);
console.log("Original files were not modified.");
