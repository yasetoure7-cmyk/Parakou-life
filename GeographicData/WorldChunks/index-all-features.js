const fs = require("fs");

const config = JSON.parse(
  fs.readFileSync("WorldChunks/world_config.json", "utf8")
);

const index = JSON.parse(
  fs.readFileSync("WorldChunks/chunk-index.json", "utf8")
);

const datasets = [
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

const size = config.chunk_size_meters;
const originE = config.world_origin_easting;
const originN = config.world_origin_northing;

function getBounds(coordinates) {
  let minE = Infinity;
  let maxE = -Infinity;
  let minN = Infinity;
  let maxN = -Infinity;

  function visit(value) {
    if (
      Array.isArray(value) &&
      value.length >= 2 &&
      typeof value[0] === "number" &&
      typeof value[1] === "number"
    ) {
      minE = Math.min(minE, value[0]);
      maxE = Math.max(maxE, value[0]);
      minN = Math.min(minN, value[1]);
      maxN = Math.max(maxN, value[1]);
    } else if (Array.isArray(value)) {
      for (const child of value) visit(child);
    }
  }

  visit(coordinates);

  return Number.isFinite(minE)
    ? { minE, maxE, minN, maxN }
    : null;
}

fs.mkdirSync("WorldChunks/feature-index", {
  recursive: true
});

for (const [name, filename] of datasets) {
  console.log("\nIndexing:", name);

  const source = JSON.parse(
    fs.readFileSync("Processed/" + filename, "utf8")
  );

  const chunks = {};

  for (const chunk of index.chunks) {
    chunks[chunk.id] = [];
  }

  let indexed = 0;
  let unassigned = 0;

  for (let i = 0; i < source.features.length; i++) {
    const feature = source.features[i];

    const bounds = getBounds(feature.geometry.coordinates);

    if (!bounds) {
      unassigned++;
      continue;
    }

    const minCol = Math.max(
      0,
      Math.floor((bounds.minE - originE) / size)
    );

    const maxCol = Math.min(
      config.world_width_chunks - 1,
      Math.floor((bounds.maxE - originE) / size)
    );

    const minRow = Math.max(
      0,
      Math.floor((bounds.minN - originN) / size)
    );

    const maxRow = Math.min(
      config.world_height_chunks - 1,
      Math.floor((bounds.maxN - originN) / size)
    );

    let assigned = false;

    for (let row = minRow; row <= maxRow; row++) {
      for (let col = minCol; col <= maxCol; col++) {
        const id =
          "C" + String(col).padStart(2, "0") +
          "_R" + String(row).padStart(2, "0");

        if (chunks[id]) {
          chunks[id].push(i);
          assigned = true;
        }
      }
    }

    if (assigned) indexed++;
    else unassigned++;
  }

  const result = {
    dataset: name,
    source_file: filename,
    assignment_method: "Bounding-box candidate intersection",
    source_features: source.features.length,
    indexed_features: indexed,
    unassigned_features: unassigned,
    total_chunk_references: Object.values(chunks)
      .reduce((sum, ids) => sum + ids.length, 0),
    chunks_with_features: Object.values(chunks)
      .filter(ids => ids.length > 0).length,
    chunks
  };

  fs.writeFileSync(
    `WorldChunks/feature-index/${name}-by-chunk.json`,
    JSON.stringify(result)
  );

  console.log("Source features:", result.source_features);
  console.log("Indexed:", indexed);
  console.log("Unassigned:", unassigned);
  console.log("Occupied chunks:", result.chunks_with_features);
  console.log("Chunk references:", result.total_chunk_references);
}

console.log("\nAll geographic feature indexes completed.");
