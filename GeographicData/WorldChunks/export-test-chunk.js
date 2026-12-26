const fs = require("fs");
const { execFileSync } = require("child_process");

const chunkId = "C17_R11";

const index = JSON.parse(
  fs.readFileSync("WorldChunks/chunk-index.json", "utf8")
);

const chunk = index.chunks.find(c => c.id === chunkId);

if (!chunk) {
  throw new Error("Chunk not found: " + chunkId);
}

const boundary = {
  type: "FeatureCollection",
  features: [{
    type: "Feature",
    properties: { id: chunkId },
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

const boundaryFile = "WorldChunks/chunk-test-boundary.geojson";

fs.writeFileSync(boundaryFile, JSON.stringify(boundary));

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

const outputDir = `WorldChunks/Data/${chunkId}`;

function countFeatures(data) {
  if (data.type === "FeatureCollection") {
    return data.features.length;
  }

  if (data.type === "GeometryCollection") {
    return data.geometries.length;
  }

  return 0;
}

console.log("Exporting test chunk:", chunkId);
console.log("Easting:", chunk.min_easting, "-", chunk.max_easting);
console.log("Northing:", chunk.min_northing, "-", chunk.max_northing);

const summary = [];

for (const [name, filename] of datasets) {
  const input = `Processed/${filename}`;
  const output = `${outputDir}/${name}.geojson`;

  console.log("\nClipping:", name);

  execFileSync("mapshaper", [
    input,
    "-clip",
    boundaryFile,
    "-o",
    "format=geojson",
    output
  ], { stdio: "inherit" });

  const result = JSON.parse(fs.readFileSync(output, "utf8"));
  const count = countFeatures(result);

  summary.push({
    dataset: name,
    output_type: result.type,
    exported_features: count
  });

  console.log("Output type:", result.type);
  console.log("Features exported:", count);
}

fs.writeFileSync(
  `${outputDir}/export-summary.json`,
  JSON.stringify({
    chunk: chunkId,
    bounds: {
      min_easting: chunk.min_easting,
      max_easting: chunk.max_easting,
      min_northing: chunk.min_northing,
      max_northing: chunk.max_northing
    },
    datasets: summary
  }, null, 2)
);

console.log("\n========== EXPORT SUMMARY ==========");
console.log(JSON.stringify(summary, null, 2));
console.log("\nTest export completed.");
