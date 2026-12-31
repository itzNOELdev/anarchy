#version 440

// Draws an app's own icon in the theme's colors, as a Papercraft drawing would
// have them. services/IconMatch.js studies the icon and picks the tones;
// collar/iconMatch.cpp is the same for the titlebars, and a change to one goes
// into both. Colors are OKLab: lightness, then two axes of hue.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  float size;       // pixels a side being drawn
  float sourceSize; // pixels a side of the icon
  float hues;
  vec4 hue;
  vec4 lightness;
  vec4 spread;
  vec4 frame;       // center x, center y, extent, busy
  vec4 traits;      // mono, tone, plate (as studied), rainbow
  vec4 switches;    // flip, plate (as toned), 0, 0
  vec4 role0;
  vec4 role1;
  vec4 role2;
  vec4 role3;
  vec4 dark;
  vec4 paper;
  vec4 low;
  vec4 mainTone;
  vec4 mark;
  vec4 shadow;
  vec4 gradient;
};

layout(binding = 1) uniform sampler2D source;

const float FILL = 0.82;
const float TURN = 6.2831853;

struct Sheet {
  vec3 color;
  float alpha;
  float height;
};

vec3 toLinear(vec3 c) {
  return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, vec3(lessThanEqual(c, vec3(0.04045))));
}

vec3 toGamma(vec3 c) {
  c = clamp(c, 0.0, 1.0);
  return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, 12.92 * c, vec3(lessThanEqual(c, vec3(0.0031308))));
}

vec3 toLab(vec3 c) {
  vec3 lms = pow(max(vec3(
    dot(c, vec3(0.4122214708, 0.5363325363, 0.0514459929)),
    dot(c, vec3(0.2119034982, 0.6806995451, 0.1073969566)),
    dot(c, vec3(0.0883024619, 0.2817188376, 0.6299787005))), 0.0), vec3(1.0 / 3.0));
  return vec3(
    dot(lms, vec3(0.2104542553, 0.7936177850, -0.0040720468)),
    dot(lms, vec3(1.9779984951, -2.4285922050, 0.4505937099)),
    dot(lms, vec3(0.0259040371, 0.7827717662, -0.8086757660)));
}

vec3 fromLab(vec3 c) {
  vec3 lms = vec3(
    c.x + 0.3963377774 * c.y + 0.2158037573 * c.z,
    c.x - 0.1055613458 * c.y - 0.0638541728 * c.z,
    c.x - 0.0894841775 * c.y - 1.2914855480 * c.z);
  lms = lms * lms * lms;
  return vec3(
    dot(lms, vec3(4.0767416621, -3.3077115913, 0.2309699292)),
    dot(lms, vec3(-1.2684380046, 2.6097574011, -0.3413193965)),
    dot(lms, vec3(-0.0041960863, -0.7034186147, 1.7076147010)));
}

float hueDistance(float a, float b) {
  float d = mod(abs(a - b), TURN);
  return min(d, TURN - d);
}

// smoothstep() leaves equal or reversed edges undefined; none here are.
float shallow(float difference, float range) {
  float wide = clamp(range - 0.09, 0.0, 0.13);
  float most = 0.085 + 0.95 * wide;
  return most * tanh(difference * (0.62 + 2.6 * wide) / most);
}

vec3 roleAt(int i) {
  return i == 0 ? role0.xyz : i == 1 ? role1.xyz : i == 2 ? role2.xyz : role3.xyz;
}

// The theme's take on one of the icon's colors.
Sheet colorOf(vec3 c, float diagonal) {
  float busy = frame.w, mono = traits.x, tone = traits.y, plate = traits.z, rainbow = traits.w;
  bool flip = switches.x > 0.5;
  float paperHeight = switches.y > 0.5 ? -1.0 : 2.0;

  float chroma = length(c.yz);
  float angle = chroma > 0.0 ? atan(c.z, c.y) : 0.0;
  float w = smoothstep(0.02, 0.045, chroma * (1.0 + 0.5 * (1.0 - smoothstep(0.15, 0.5, c.x))) * (1.0 - 0.55 * smoothstep(0.72, 0.88, c.x))) * (1.0 - mono);
  vec3 role = role0.xyz;
  float level = lightness.x, range = spread.x, height = 0.0;
  int count = int(hues + 0.5);

  if (count > 1 && w > 0.0) {
    float nearest = 9.0;
    for (int i = 0; i < 4; i++)
      if (i < count) nearest = min(nearest, hueDistance(angle, hue[i]));
    vec3 sum = vec3(0.0);
    vec4 rest = vec4(0.0);
    for (int i = 0; i < 4; i++) {
      if (i >= count) break;
      float e = 1.0 - smoothstep(0.0, 0.22, hueDistance(angle, hue[i]) - nearest);
      sum += roleAt(i) * e;
      rest += vec4(lightness[i], spread[i], i > 0 ? 1.0 : 0.0, 1.0) * e;
    }
    role = sum / rest.w;
    level = rest.x / rest.w;
    range = rest.y / rest.w;
    height = rest.z / rest.w;
  }
  if (rainbow > 0.0 && w > 0.0) {
    role = mix(role, mix(mainTone.xyz, mark.xyz, 0.5 - 0.5 * cos(angle - hue.x)), rainbow);
    height = mix(height, 1.7, rainbow);
    level = mix(level, c.x, rainbow * 0.5);
  }

  vec3 slope = gradient.xyz * (diagonal * 0.9);
  vec3 hued = role + slope;
  float d = c.x - level;
  hued.x += shallow(d, range) * (1.0 - busy) + busy * 0.07 * (smoothstep(0.07, 0.12, d) - smoothstep(0.07, 0.12, -d));
  // The same color but far lighter or darker is a detail on it: it goes most of
  // the way to paper or ink.
  float up = switches.y > 0.5 ? 0.0 : 0.8 * smoothstep(0.2, 0.36, d);
  float down = 0.7 * smoothstep(0.24, 0.42, -d);
  hued = mix(mix(hued, paper.xyz, up), low.xyz, down);
  height = mix(height, paperHeight, up);
  if (!flip) height = mix(height, -1.0, down);

  // Whites, greys and blacks run from ink to paper.
  float t = mix(smoothstep(0.3, 0.62, c.x), 0.5 * (smoothstep(0.36, 0.42, c.x) + smoothstep(0.68, 0.74, c.x)), busy);
  // Grey details on a light plate stay apart from it.
  t *= 1.0 - smoothstep(0.2, 0.4, plate) * (1.0 - busy) * (0.3 * (1.0 - smoothstep(0.72, 0.84, c.x)) + 0.16 * (1.0 - smoothstep(0.86, 0.94, c.x)));
  vec3 grey = mix(dark.xyz, paper.xyz, t);
  float greyHeight = mix(flip ? 2.0 : -1.0, paperHeight, t);

  // In an icon without color the commonest tone takes the main color.
  if (mono > 0.0) {
    float lighter = smoothstep(0.09, 0.26, c.x - tone), darker = smoothstep(0.14, 0.34, tone - c.x);
    vec3 body = mainTone.xyz + slope;
    body.x += shallow(c.x - tone, 0.05) * 0.6;
    grey = mix(grey, mix(mix(body, paper.xyz, lighter), low.xyz, darker), mono);
    greyHeight = mix(greyHeight, lighter * 2.0 - darker, mono);
  }

  Sheet sheet = Sheet(mix(grey, hued, w), 1.0, mix(greyHeight, height, w));
  // A real spot of color on an icon without any others takes the highlight.
  if (mono > 0.0) {
    float spot = mono * smoothstep(0.075, 0.11, chroma);
    sheet.color = mix(sheet.color, mark.xyz + vec3(shallow(c.x - 0.6, 0.05) * 0.6, 0.0, 0.0), spot);
    sheet.height = mix(sheet.height, 1.0, spot);
  }
  return sheet;
}

// The source between its pixels, blended in linear light by coverage. xyz is
// the color, w how much is covered.
vec4 texel(vec2 at) {
  vec2 p = at * sourceSize - 0.5, corner = floor(p), f = p - corner;
  vec3 sum = vec3(0.0);
  float cover = 0.0;
  for (int i = 0; i < 4; i++) {
    vec2 side = vec2(float(i & 1), float(i >> 1)), q = corner + side;
    if (any(lessThan(q, vec2(0.0))) || any(greaterThanEqual(q, vec2(sourceSize)))) continue;
    vec4 color = textureLod(source, (q + 0.5) / sourceSize, 0.0);
    if (color.a <= 0.0) continue;
    vec2 share = mix(1.0 - f, f, side);
    float w = share.x * share.y * color.a;
    sum += toLinear(color.rgb / color.a) * w;
    cover += w;
  }
  return cover < 1e-4 ? vec4(0.0, 0.0, 0.0, cover) : vec4(toLab(sum / cover), cover);
}

// One clean sample. Pixels between two colors belong to neither, so an edge is
// colored as its two sides, blended by how far across it we are.
Sheet sheetAt(vec2 at, float diagonal) {
  float pixel = 1.0 / sourceSize, reach = 0.8 * pixel;
  vec4 c = texel(at);
  if (c.w < 0.004) return Sheet(vec3(0.0), 0.0, -2.0);
  vec4 right = texel(at + vec2(reach, 0.0)), left = texel(at - vec2(reach, 0.0));
  vec4 down = texel(at + vec2(0.0, reach)), up = texel(at - vec2(0.0, reach));

  // The way color changes most: the strongest of the three channels, each with
  // its own sign.
  vec3 dx = right.w > 0.05 && left.w > 0.05 ? (right.xyz - left.xyz) * vec3(1.0, 1.6, 1.6) : vec3(0.0);
  vec3 dy = down.w > 0.05 && up.w > 0.05 ? (down.xyz - up.xyz) * vec3(1.0, 1.6, 1.6) : vec3(0.0);
  vec3 strength = dx * dx + dy * dy;
  vec2 way = strength.x >= strength.y && strength.x >= strength.z ? vec2(dx.x, dy.x)
    : strength.y >= strength.z ? vec2(dx.y, dy.y) : vec2(dx.z, dy.z);
  float slope = length(way);

  // Toward the solid side, to tell an icon's edge from a glow around it.
  vec2 inward = vec2(right.w - left.w, down.w - up.w);
  float rise = length(inward);
  float near = max(c.w, max(max(right.w, left.w), max(down.w, up.w)));
  if (rise > 0.02 && near < 0.97) near = max(near, texel(at + inward / rise * 1.8 * pixel).w);
  // An outline pixel takes the color just inside it.
  if (c.w < 0.9 && rise > 0.05) {
    vec4 inside = texel(at + inward / rise * 1.5 * pixel);
    if (inside.w > c.w + 0.08) {
      Sheet edge = colorOf(inside.xyz, diagonal);
      float shine = smoothstep(0.5, 0.75, inside.x);
      edge.alpha = pow(c.w, mix(1.0, 0.65, inside.w < 0.9 ? shine : 0.0)) * mix(smoothstep(0.45, 0.85, near), 1.0, shine);
      return edge;
    }
  }

  Sheet sheet = colorOf(c.xyz, diagonal);
  if (slope >= 0.02) {
    vec2 stride = way / slope * 1.35 * pixel;
    vec4 high = texel(at + stride), less = texel(at - stride);
    if (high.w < 0.35) high = c;
    if (less.w < 0.35) less = c;
    float apart = distance(high.xyz, less.xyz);
    if (apart >= 0.03) {
      float across = clamp(dot(high.xyz - less.xyz, c.xyz - less.xyz) / (apart * apart), 0.0, 1.0);
      // A line thinner than the reach stays itself.
      float line = smoothstep(0.05, 0.11, distance(c.xyz, mix(less.xyz, high.xyz, across)));
      float over = smoothstep(0.12, 0.88, across);
      Sheet H = colorOf(high.xyz, diagonal), L = colorOf(less.xyz, diagonal);
      sheet.color = mix(mix(L.color, H.color, over), sheet.color, line);
      sheet.height = mix(mix(L.height, H.height, over), sheet.height, line);
    }
  }
  float glass = smoothstep(0.5, 0.75, c.x);
  sheet.alpha = pow(c.w, mix(1.0, 0.65, glass)) * mix(smoothstep(0.45, 0.85, near), 1.0, glass);
  return sheet;
}

void main() {
  // The shadow is never thinner than a pixel, and a small icon takes more
  // samples a pixel, so none of the source falls between them.
  float fall = max(0.021, 1.0 / size), scale = frame.z / FILL;
  int samples = int(clamp(ceil(96.0 / size), 2.0, 4.0));
  vec2 corner = floor(qt_TexCoord0 * size);
  vec3 below = clamp(fromLab(shadow.xyz), 0.0, 1.0), sum = vec3(0.0);
  float alpha = 0.0;

  for (int i = 0; i < 16; i++) {
    if (i >= samples * samples) break;
    vec2 at = (corner + (vec2(float(i % samples), float(i / samples)) + 0.5) / float(samples)) / size;
    vec2 from = frame.xy + (at - 0.5 + vec2(0.0, fall * 0.5)) * scale;
    float diagonal = clamp((at.x + at.y) * 0.75 - 0.25, 0.0, 1.0);

    Sheet top = sheetAt(from, diagonal), over = sheetAt(from - vec2(0.0, fall * scale), diagonal);
    if (top.alpha < 0.004 && over.alpha < 0.004) continue;
    // A raised piece shades the one below it, unless it is thinner than the
    // shadow it would cast.
    float shade = top.alpha > 0.004 ? smoothstep(0.35, 0.95, over.height - top.height) * over.alpha * (1.0 - frame.w) : 0.0;
    if (shade > 0.01) {
      Sheet beyond = sheetAt(from - vec2(0.0, 1.9 * fall * scale), diagonal);
      shade *= beyond.alpha > 0.004 ? smoothstep(0.35, 0.95, beyond.height - top.height) : 0.0;
    }
    float behind = over.alpha * (1.0 - top.alpha);
    sum += clamp(fromLab(mix(top.color, shadow.xyz, shade * 0.92)), 0.0, 1.0) * top.alpha + below * behind;
    alpha += top.alpha + behind;
  }
  if (alpha <= 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  float cover = clamp(alpha / float(samples * samples), 0.0, 1.0);
  fragColor = vec4(toGamma(sum / alpha) * cover, cover) * qt_Opacity;
}
