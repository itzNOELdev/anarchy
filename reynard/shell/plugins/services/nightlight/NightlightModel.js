// Temperatures below the identity point count as night light. Keep in sync
// with bin/reynard-nightlight, which applies the same threshold.
var IDENTITY_TEMPERATURE = 6000

// The command's answer: the temperature on screen, null when hyprsunset isn't
// running, and the warmth chosen, null when there was no answer.
function parseStatus(output) {
  try {
    var status = JSON.parse(String(output))
    return {
      temperature: typeof status.temperature === "number" ? status.temperature : null,
      warmth: typeof status.warmth === "number" ? status.warmth : null
    }
  } catch (e) {
    return { temperature: null, warmth: null }
  }
}

function isNightlight(temperature) {
  return temperature !== null && temperature !== undefined && temperature < IDENTITY_TEMPERATURE
}

// The temperature to apply for a warmth someone asked for, in kelvin: held
// to hyprsunset's lowest, and daylight from the identity point up, so a
// request that warm turns night light off. Null for anything not a number.
var LOWEST_TEMPERATURE = 1000
var DAY_TEMPERATURE = 6500

function requestedTemperature(value) {
  var number = Number(value)
  if (value === null || value === "" || !isFinite(number)) return null
  if (number >= IDENTITY_TEMPERATURE) return DAY_TEMPERATURE
  return Math.max(LOWEST_TEMPERATURE, Math.round(number))
}

if (typeof module !== "undefined") {
  module.exports = {
    IDENTITY_TEMPERATURE: IDENTITY_TEMPERATURE,
    parseStatus: parseStatus,
    isNightlight: isNightlight,
    requestedTemperature: requestedTemperature
  }
}
