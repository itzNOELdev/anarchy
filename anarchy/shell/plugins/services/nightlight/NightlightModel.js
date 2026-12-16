// Temperatures below the identity point count as night light. Keep in sync
// with bin/anarchy-toggle-nightlight, which applies the same threshold.
var IDENTITY_TEMPERATURE = 6000

function temperatureFromOutput(output) {
  var match = String(output === undefined || output === null ? "" : output).match(/[0-9]+/)
  return match ? Number(match[0]) : null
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
    temperatureFromOutput: temperatureFromOutput,
    isNightlight: isNightlight,
    requestedTemperature: requestedTemperature
  }
}
