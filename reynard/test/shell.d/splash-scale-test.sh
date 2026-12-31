#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

run_node_test <<'JS'
const SplashScale = requireFromRoot('shell/Commons/SplashScale.js')

assertEqual(
  JSON.stringify(SplashScale.parseFirmwareSplash('1024 768 2')),
  '{"width":1024,"height":768,"scale":2}',
  'a firmware splash parses its mode and scale'
)
assertEqual(SplashScale.parseFirmwareSplash('1024 768'), null, 'a firmware splash without a scale is rejected')
assertEqual(SplashScale.parseFirmwareSplash('0 768 2'), null, 'a zero width is rejected')
assertEqual(SplashScale.parseFirmwareSplash('1024 768 3'), null, 'a scale other than 1 or 2 is rejected')
assertEqual(SplashScale.parseFirmwareSplash(''), null, 'an empty firmware splash is rejected')

assertEqual(
  JSON.stringify(SplashScale.parseSplashScales('laptop 1\nexternal 2\nbogus\nx 0\n')),
  '{"laptop":1,"external":2}',
  'splash scale map lines parse, invalid ones are skipped'
)
assertEqual(JSON.stringify(SplashScale.parseSplashScales('')), '{}', 'an empty map parses empty')

const monitor = { lastIpcObject: { width: 1920, height: 1080 }, scale: 1 }
assertEqual(SplashScale.splashScale(monitor, null, {}), 1, 'a monitor below the DPI rule floor is scale 1')
assertEqual(SplashScale.splashScale(monitor, null, { '1920x1080': 2 }), 2, 'the per-mode map wins over the DPI rule')
assertEqual(SplashScale.splashScale(monitor, null, { '*': 1.6 }), 1.6, 'the wildcard map entry applies at any mode')
assertEqual(SplashScale.splashScale(monitor, null, { '1920x1080': 2, '*': 1.6 }), 2, 'an exact map entry beats the wildcard')
assertEqual(
  SplashScale.splashScale(monitor, { width: 1920, height: 1080, scale: 2 }, { '*': 1.6 }),
  1.6,
  'the wildcard beats the firmware scale, as in rouse'
)
assertEqual(
  SplashScale.splashScale(monitor, { width: 1920, height: 1080, scale: 2 }, {}),
  2,
  'a monitor at the firmware mode takes the firmware scale'
)
const big = { lastIpcObject: { width: 2560, height: 1440, physicalWidth: 338, physicalHeight: 190 }, scale: 1 }
assertEqual(SplashScale.splashScale(big, null, {}), 2, 'a monitor at over 192 DPI both ways is scale 2')
assertEqual(SplashScale.splashScale(big, null, { '*': 1.6 }), 1.6, 'the wildcard beats the DPI rule')
const aspectRatio = { lastIpcObject: { width: 1920, height: 1080, physicalWidth: 1600, physicalHeight: 900 }, scale: 1 }
assertEqual(SplashScale.splashScale(aspectRatio, null, {}), 1, 'a monitor reporting an aspect ratio size is scale 1')
assertEqual(SplashScale.splashUnitFor(null, null, {}), 0, 'no monitor has no splash unit')
assertEqual(SplashScale.splashUnitFor({ lastIpcObject: {}, scale: 1 }, null, {}), 0, 'a monitor without reported size has no splash unit')
assertEqual(SplashScale.splashUnitFor(monitor, null, {}), 1, 'a scale 1 splash over a scale 1 monitor is one unit')
assertEqual(SplashScale.splashUnitFor({ lastIpcObject: { width: 1920, height: 1080 }, scale: 2 }, null, {}), 0.5, 'a scale 1 splash over a scale 2 monitor is half a unit')
assertEqual(
  SplashScale.splashUnitFor({ lastIpcObject: { width: 1920, height: 1080 }, scale: 1.6 }, null, { '*': 1.6 }),
  1,
  'a wildcard splash scale over the same monitor scale is one unit'
)
JS
