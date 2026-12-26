const fs = require("fs");

const source = JSON.parse(
  fs.readFileSync(
    "Processed/parakou-buildings-utm31.geojson",
    "utf8"
  )
);

const index = JSON.parse(
  fs.readFileSync(
    "WorldChunks/feature-index/buildings-by-chunk.json",
    "utf8"
  )
);

const minE = 452000;
const maxE = 453000;
const minN = 1022000;
const maxN = 1023000;

function boundsOf(value, b = {
  minE: Infinity,
  maxE: -Infinity,
  minN: Infinity,
  maxN: -Infinity
}) {
  if (
    Array.isArray(value) &&
    typeof value[0] === "number" &&
    typeof value[1] === "number"
  ) {
    b.minE = Math.min(b.minE, value[0]);
    b.maxE = Math.max(b.maxE, value[0]);
    b.minN = Math.min(b.minN, value[1]);
    b.maxN = Math.max(b.maxN, value[1]);
  } else if (Array.isArray(value)) {
    for (const child of value) boundsOf(child, b);
  }
  return b;
}

const matches = [];

for (let i = 0; i < source.features.length; i++) {
  const feature = source.features[i];
  const b = boundsOf(feature.geometry.coordinates);

  if (
    b.minE <= maxE &&
    b.maxE >= minE &&
    b.minN <= maxN &&
    b.maxN >= minN
  ) {
    matches.push({
      feature_index: i,
      osm_id: feature.id,
      bounds: b
    });
  }
}

console.log("========== BUILDING INDEX STRUCTURE ==========");
console.log("Top-level keys:", Object.keys(index));
console.log("C11_R00 index entry:",
  JSON.stringify(index.chunks?.["C11_R00"] ?? null)
);

console.log("\n========== SOURCE GEOMETRY CHECK ==========");
console.log("Buildings whose bounding boxes intersect C11_R00:", matches.length);
console.log("First matches:", JSON.stringify(matches.slice(0, 5), null, 2));
