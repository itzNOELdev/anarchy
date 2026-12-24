// The scale rouse gave a monitor, shared by the startup covers
// (shell/startup-cover.qml and shell/services/BackgroundIntro.qml) so the
// handoff always matches the splash. In rouse's order: its per-mode map
// from /run/anarchy-splash/scale first (exact mode, then the "*" wildcard
// for a monitor with a saved scale but no chosen mode), then on firmware
// (simpledrm) the scale session wrote for a monitor at the firmware
// framebuffer's mode; every other monitor mirrors sway's default
// (compute_default_scale, sway/config/output.c): 2 for a mode at least
// 1200 px tall at over 192 DPI both ways, else 1.

// The mode and scale ("W H SCALE") the boot splash used while drawing on a
// firmware framebuffer (default/splash/session), or null on native KMS.
function parseFirmwareSplash(text) {
  const parts = String(text || "").trim().split(/\s+/)
  if (parts.length !== 3) return null
  const width = Number(parts[0])
  const height = Number(parts[1])
  const scale = Number(parts[2])
  if (!(width > 0) || !(height > 0) || (scale !== 1 && scale !== 2)) return null
  return { width, height, scale }
}

// The scales rouse read from the ESP file the initramfs start script copied
// to /run/anarchy-splash/scale (one "<mode> <scale>" line per monitor), keyed
// by mode. Empty where no file was published.
function parseSplashScales(text) {
  const scales = {}
  for (const line of String(text || "").split("\n")) {
    const parts = line.trim().split(/\s+/)
    const scale = Number(parts[1])
    if (parts[0] && scale > 0) scales[parts[0]] = scale
  }
  return scales
}

function splashScale(monitor, firmwareSplash, scales) {
  const info = monitor.lastIpcObject
  const mapped = scales[info.width + "x" + info.height]
  if (mapped > 0) return mapped
  if (scales["*"] > 0) return scales["*"]
  if (firmwareSplash && info.width === firmwareSplash.width && info.height === firmwareSplash.height) {
    return firmwareSplash.scale
  }
  const mmWidth = info.physicalWidth
  const mmHeight = info.physicalHeight
  // Sizes some panels report as their aspect ratio instead.
  const ratios = [[1600, 900], [1600, 1000], [160, 90], [160, 100], [16, 9], [16, 10]]
  if (info.height < 1200 || !mmWidth || !mmHeight || ratios.some(([w, h]) => w === mmWidth && h === mmHeight)) return 1
  return info.width / (mmWidth / 25.4) > 192 && info.height / (mmHeight / 25.4) > 192 ? 2 : 1
}

// One of the splash's pixels in a window's, so the logo and bar are where
// the splash drew them whatever scale Hyprland uses: 0 until Hyprland has
// reported the monitor.
function splashUnitFor(monitor, firmwareSplash, scales) {
  if (!monitor || !(monitor.lastIpcObject.width > 0) || !(monitor.scale > 0)) return 0
  return splashScale(monitor, firmwareSplash, scales) / monitor.scale
}

if (typeof module !== "undefined") {
  module.exports = {
    parseFirmwareSplash: parseFirmwareSplash,
    parseSplashScales: parseSplashScales,
    splashScale: splashScale,
    splashUnitFor: splashUnitFor
  }
}
