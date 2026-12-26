const fs = require("fs");

const config = JSON.parse(
  fs.readFileSync("WorldChunks/world_config.json", "utf8")
);

const index = JSON.parse(
  fs.readFileSync("WorldChunks/chunk-index.json", "utf8")
);

const buildings = JSON.parse(
  fs.readFileSync("Processed/parakou-buildings-utm31.geojson", "utf8")
);

const size = config.chunk_size_meters;
const originE = config.world_origin_easting;
const originN = config.world_origin_northing;

const chunks = {};

for (const chunk of index.chunks) {
  chunks[chunk.id] = [];
}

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
      return;
    }

    if (Array.isArray(value)) {
      for (const child of value) visit(child);
    }
  }

  visit(coordinates);

  if (!Number.isFinite(minE)) return null;

  return { minE, maxE, minN, maxN };
}

let indexed = 0;
let unassigned = 0;

for (let i = 0; i < buildings.features.length; i++) {
  const feature = buildings.features[i];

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
  world: config.world_name,
  source_file: "parakou-buildings-utm31.geojson",
  assignment_method: "Bounding-box candidate intersection",
  source_buildings: buildings.features.length,
  indexed_buildings: indexed,
  unassigned_buildings: unassigned,
  chunks: chunks
};

fs.writeFileSync(
  "WorldChunks/feature-index/buildings-by-chunk.json",
  JSON.stringify(result)
);

console.log("Building indexing complete.");
console.log("Source buildings:", buildings.features.length);
console.log("Indexed buildings:", indexed);
console.log("Unassigned buildings:", unassigned);
console.log(
  "Chunks containing candidate buildings:",
  Object.values(chunks).filter(a => a.length > 0).length
);
console.log("Output: WorldChunks/feature-index/buildings-by-chunk.json");
