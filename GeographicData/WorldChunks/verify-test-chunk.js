const fs = require("fs");
const path = require("path");

const dir = "WorldChunks/Data/C17_R11";

const bounds = {
  minE: 458000,
  maxE: 459000,
  minN: 1033000,
  maxN: 1034000
};

function inspectCoordinates(value, result) {
  if (
    Array.isArray(value) &&
    typeof value[0] === "number" &&
    typeof value[1] === "number"
  ) {
    const [x, y] = value;
    result.coordinates++;

    if (
      x < bounds.minE - 0.001 ||
      x > bounds.maxE + 0.001 ||
      y < bounds.minN - 0.001 ||
      y > bounds.maxN + 0.001
    ) {
      result.outside++;
    }
  } else if (Array.isArray(value)) {
    for (const item of value) {
      inspectCoordinates(item, result);
    }
  }
}

const files = fs.readdirSync(dir)
  .filter(file => file.endsWith(".geojson"));

let failures = 0;

for (const file of files) {
  const data = JSON.parse(
    fs.readFileSync(path.join(dir, file), "utf8")
  );

  const result = {
    features: 0,
    coordinates: 0,
    outside: 0
  };

  if (data.type === "FeatureCollection") {
    result.features = data.features.length;

    for (const feature of data.features) {
      if (feature.geometry) {
        inspectCoordinates(
          feature.geometry.coordinates,
          result
        );
      }
    }
  } else if (data.type === "GeometryCollection") {
    result.features = data.geometries.length;

    for (const geometry of data.geometries) {
      inspectCoordinates(geometry.coordinates, result);
    }
  }

  const passed = result.outside === 0;

  if (!passed) failures++;

  console.log(
    `${passed ? "PASS" : "FAIL"} ${file}: ` +
    `${result.features} features, ` +
    `${result.coordinates} coordinates, ` +
    `${result.outside} outside`
  );
}

console.log("\nVerification complete.");
console.log("Files checked:", files.length);
console.log("Failed files:", failures);

if (failures > 0) process.exitCode = 1;
