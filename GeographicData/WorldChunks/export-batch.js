const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const BATCH_SIZE = 50;
const BATCH_NUMBER = 11;

const config = JSON.parse(
  fs.readFileSync("WorldChunks/world_config.json", "utf8")
);

const chunkIndex = JSON.parse(
  fs.readFileSync("WorldChunks/chunk-index.json", "utf8")
);

const datasets = [
  ["buildings", "parakou-buildings-utm31.geojson"],
  ["roads", "parakou-roads-utm31.geojson"],
  ["settlements", "parakou-settlements-utm31.geojson"],
  ["rivers-streams", "parakou-rivers-streams-utm31.geojson"],
  ["drainage", "parakou-drainage-utm31.geojson"],
  ["water-surfaces", "parakou-water-surfaces-utm31.geojson"],
  ["agriculture", "parakou-agriculture-utm31.geojson"],
  ["vegetation", "parakou-vegetation-utm31.geojson"],
  ["other-landuse", "parakou-other-landuse-utm31.geojson"],
  ["poi-points", "parakou-poi-points-utm31.geojson"],
  ["poi-areas", "parakou-poi-areas-utm31.geojson"],
  ["poi-lines", "parakou-poi-lines-utm31.geojson"]
];

const start = (BATCH_NUMBER - 1) * BATCH_SIZE;
const chunks = chunkIndex.chunks.slice(start, start + BATCH_SIZE);

if (chunks.length === 0) {
  throw new Error("No chunks found for this batch.");
}

const tempDir = "WorldChunks/.batch-temp";
const outputRoot = "WorldChunks/Data";

fs.mkdirSync(tempDir, { recursive: true });
fs.mkdirSync(outputRoot, { recursive: true });

console.log("======================================");
console.log("PARAKOU LIFE - CHUNK EXPORT");
console.log("Batch:", BATCH_NUMBER);
console.log("Chunks in batch:", chunks.length);
console.log("Total world chunks:", chunkIndex.chunks.length);
console.log("======================================");

const sources = {};

for (const [name, filename] of datasets) {
  console.log("\nLoading source:", name);

  const sourcePath = `Processed/${filename}`;
  const indexPath =
    `WorldChunks/feature-index/${name}-by-chunk.json`;

  if (!fs.existsSync(sourcePath)) {
    throw new Error("Missing source: " + sourcePath);
  }

  if (!fs.existsSync(indexPath)) {
    throw new Error("Missing index: " + indexPath);
  }

  sources[name] = {
    data: JSON.parse(fs.readFileSync(sourcePath, "utf8")),
    index: JSON.parse(fs.readFileSync(indexPath, "utf8"))
  };
}

const batchSummary = {
  batch: BATCH_NUMBER,
  chunks: [],
  total_exported_features: 0
};

function makeBoundary(chunk) {
  return {
    type: "FeatureCollection",
    features: [{
      type: "Feature",
      properties: { id: chunk.id },
      geometry: {
        type: "Polygon",
        coordinates: [[
          [chunk.min_easting, chunk.min_northing],
          [chunk.max_easting, chunk.min_northing],
          [chunk.max_easting, chunk.max_northing],
          [chunk.min_easting, chunk.max_northing],
          [chunk.min_easting, chunk.min_northing]
        ]]
      }
    }]
  };
}

function featureCount(data) {
  if (data.type === "FeatureCollection") {
    return data.features.length;
  }

  if (data.type === "GeometryCollection") {
    return data.geometries.length;
  }

  return 0;
}

for (let c = 0; c < chunks.length; c++) {
  const chunk = chunks[c];
  const outputDir = path.join(outputRoot, chunk.id);

  fs.mkdirSync(outputDir, { recursive: true });

  console.log("\n--------------------------------------");
  console.log(
    `CHUNK ${c + 1}/${chunks.length}: ${chunk.id}`
  );
  console.log("--------------------------------------");

  const boundaryFile =
    path.join(tempDir, `${chunk.id}-boundary.geojson`);

  fs.writeFileSync(
    boundaryFile,
    JSON.stringify(makeBoundary(chunk))
  );

  const chunkSummary = {
    id: chunk.id,
    datasets: {},
    total_features: 0
  };

  for (const [name] of datasets) {
    const source = sources[name].data;
    const index = sources[name].index;

    const candidateIds = index.chunks[chunk.id] || [];
    const outputFile = path.join(
      outputDir,
      `${name}.geojson`
    );

    let result;

    if (candidateIds.length === 0) {
      result = {
        type: "FeatureCollection",
        features: []
      };

      fs.writeFileSync(
        outputFile,
        JSON.stringify(result)
      );
    } else {
      const candidates = candidateIds.map(id => {
        if (
          !Number.isInteger(id) ||
          id < 0 ||
          id >= source.features.length
        ) {
          throw new Error(
            `Invalid feature index in ${name}: ${id}`
          );
        }

        return source.features[id];
      });

      const candidateFile = path.join(
        tempDir,
        `${chunk.id}-${name}-candidates.geojson`
      );

      fs.writeFileSync(
        candidateFile,
        JSON.stringify({
          type: "FeatureCollection",
          features: candidates
        })
      );

      execFileSync("mapshaper", [
        candidateFile,
        "-clip",
        boundaryFile,
        "-o",
        "format=geojson",
        outputFile
      ], { stdio: "ignore" });

      result = JSON.parse(
        fs.readFileSync(outputFile, "utf8")
      );

      if (
        result.type !== "FeatureCollection" &&
        result.type !== "GeometryCollection"
      ) {
        throw new Error(
          `Unexpected GeoJSON output for ${chunk.id}/${name}`
        );
      }

      fs.unlinkSync(candidateFile);
    }

    const count = featureCount(result);

    chunkSummary.datasets[name] = count;
    chunkSummary.total_features += count;

    console.log(`${name}: ${count} features`);
  }

  batchSummary.total_exported_features +=
    chunkSummary.total_features;

  batchSummary.chunks.push(chunkSummary);

  fs.writeFileSync(
    path.join(outputDir, "export-summary.json"),
    JSON.stringify({
      chunk: chunk.id,
      bounds: {
        min_easting: chunk.min_easting,
        max_easting: chunk.max_easting,
        min_northing: chunk.min_northing,
        max_northing: chunk.max_northing
      },
      datasets: chunkSummary.datasets,
      total_features: chunkSummary.total_features
    }, null, 2)
  );

  console.log(
    "Total features in chunk:",
    chunkSummary.total_features
  );
}

fs.writeFileSync(
  `WorldChunks/batch-${BATCH_NUMBER}-summary.json`,
  JSON.stringify(batchSummary, null, 2)
);

console.log("\n======================================");
console.log("BATCH EXPORT COMPLETED");
console.log("Batch:", BATCH_NUMBER);
console.log("Chunks exported:", chunks.length);
console.log(
  "Total features exported:",
  batchSummary.total_exported_features
);
console.log(
  "Summary: WorldChunks/batch-1-summary.json"
);
console.log("======================================");
