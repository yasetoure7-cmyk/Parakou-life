const fs = require("fs");

const config = JSON.parse(
  fs.readFileSync("WorldChunks/world_config.json", "utf8")
);

const features = [];

for (let row = 0; row < config.world_height_chunks; row++) {
  for (let col = 0; col < config.world_width_chunks; col++) {
    const west =
      config.world_origin_easting +
      col * config.chunk_size_meters;

    const south =
      config.world_origin_northing +
      row * config.chunk_size_meters;

    const east = west + config.chunk_size_meters;
    const north = south + config.chunk_size_meters;

    const id =
      "C" + String(col).padStart(2, "0") +
      "_R" + String(row).padStart(2, "0");

    features.push({
      type: "Feature",
      properties: {
        chunk_id: id,
        column: col,
        row: row,
        min_easting: west,
        max_easting: east,
        min_northing: south,
        max_northing: north
      },
      geometry: {
        type: "Polygon",
        coordinates: [[
          [west, south],
          [east, south],
          [east, north],
          [west, north],
          [west, south]
        ]]
      }
    });
  }
}

const grid = {
  type: "FeatureCollection",
  features
};

fs.writeFileSync(
  "WorldChunks/parakou-grid-candidates.geojson",
  JSON.stringify(grid)
);

console.log("Grid generation complete.");
console.log("Columns:", config.world_width_chunks);
console.log("Rows:", config.world_height_chunks);
console.log("Candidate squares:", features.length);
