#include "splash.h"

#include <ctype.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <ft2build.h>
#include FT_FREETYPE_H

/* The Reynard wordmark from default/splash/ui/Logo.qml: its closed outlines, each a count and
 * that many x, y points, in tenths of a unit of its 880x156 canvas */
#define LOGO_W 880
#define LOGO_H 156
static const short LOGO_OUTLINES[] = {
  48, 12,12, 7,19, 3,26, 1,34, 0,42, 0,1518, 1,1526, 3,1534, 7,1541, 12,1548, 19,1553, 26,1557,
  34,1559, 42,1560, 237,1560, 245,1559, 253,1557, 260,1553, 267,1548, 272,1541, 276,1534, 278,1526,
  279,1518, 279,1046, 281,1032, 285,1026, 296,1015, 312,1007, 320,1005, 1134,825, 1141,823,
  1152,815, 1160,804, 1163,798, 1165,784, 1165,42, 1165,34, 1162,26, 1158,19, 1153,12, 1147,7,
  1139,3, 1131,1, 1123,0, 42,0, 34,1, 26,3, 19,7,
  33, 300,732, 292,725, 284,717, 280,708, 279,698, 279,302, 280,294, 283,286, 288,279, 295,272,
  304,267, 313,263, 324,261, 335,260, 818,260, 830,261, 839,263, 849,267, 857,272, 864,279, 869,286,
  873,294, 873,302, 873,600, 871,613, 863,626, 856,631, 842,638, 832,641, 349,739, 337,740, 324,740,
  312,737,
  100, 1372,7, 1366,12, 1361,19, 1357,26, 1354,34, 1354,42, 1354,1518, 1354,1526, 1357,1534,
  1361,1541, 1366,1548, 1372,1553, 1380,1557, 1387,1559, 1396,1560, 2347,1560, 2355,1559, 2363,1557,
  2370,1553, 2377,1548, 2382,1541, 2386,1534, 2388,1526, 2389,1518, 2389,1342, 2388,1334, 2386,1326,
  2382,1319, 2377,1312, 2370,1307, 2363,1303, 2355,1301, 2347,1300, 1696,1300, 1682,1299, 1670,1297,
  1660,1293, 1651,1288, 1643,1281, 1637,1274, 1633,1266, 1632,1258, 1632,963, 1636,950, 1645,937,
  1660,928, 1679,922, 2326,786, 2338,781, 2348,771, 2355,759, 2356,753, 2357,594, 2356,584,
  2352,575, 2347,567, 2340,560, 2332,556, 2323,553, 2313,552, 2304,553, 1712,677, 1697,679,
  1682,678, 1669,675, 1657,670, 1646,663, 1639,655, 1634,646, 1632,636, 1632,302, 1633,294,
  1637,286, 1643,279, 1651,272, 1660,267, 1670,263, 1682,261, 1696,260, 2347,260, 2355,259,
  2363,257, 2370,253, 2377,248, 2382,241, 2386,234, 2388,226, 2389,218, 2389,42, 2388,34, 2386,26,
  2382,19, 2377,12, 2370,7, 2363,3, 2355,1, 2347,0, 1396,0, 1387,1, 1380,3,
  61, 3575,27, 3570,18, 3563,11, 3555,5, 3545,1, 3535,0, 3315,0, 3309,1, 3296,5, 3280,13, 3275,18,
  3266,30, 3070,487, 3061,499, 3049,508, 3032,514, 3014,517, 2996,514, 2979,508, 2967,499, 2958,487,
  2762,30, 2757,24, 2748,13, 2741,8, 2726,2, 2713,0, 2493,0, 2483,1, 2473,5, 2465,11, 2458,18,
  2453,27, 2451,37, 2451,48, 2454,57, 2817,941, 2820,950, 2820,1518, 2820,1526, 2824,1534,
  2830,1541, 2837,1548, 2845,1553, 2856,1557, 2868,1559, 2879,1560, 3149,1560, 3162,1559, 3172,1557,
  3183,1553, 3191,1548, 3198,1541, 3204,1534, 3208,1526, 3209,1518, 3209,950, 3211,941, 3575,57,
  3577,48, 3577,37,
  84, 3646,1541, 3651,1548, 3658,1553, 3665,1557, 3673,1559, 3681,1560, 3876,1560, 3884,1559,
  3892,1557, 3899,1553, 3905,1548, 3911,1541, 3915,1534, 3917,1526, 3918,1518, 3918,779, 3920,765,
  3930,752, 3944,743, 3962,738, 3980,737, 3998,741, 4014,749, 4024,761, 4513,1536, 4522,1546,
  4528,1550, 4541,1556, 4556,1560, 4562,1560, 4795,1560, 4803,1559, 4811,1557, 4818,1553, 4824,1548,
  4830,1541, 4834,1534, 4836,1526, 4837,1518, 4837,42, 4836,34, 4834,26, 4830,19, 4824,12, 4818,7,
  4811,3, 4803,1, 4795,0, 4600,0, 4592,1, 4584,3, 4577,7, 4570,12, 4565,19, 4561,26, 4559,34,
  4558,42, 4558,781, 4554,795, 4546,808, 4532,817, 4514,822, 4496,823, 4477,819, 4462,811, 4452,799,
  3963,24, 3954,14, 3942,7, 3935,4, 3927,2, 3913,0, 3681,0, 3673,1, 3665,3, 3658,7, 3651,12,
  3646,19, 3642,26, 3640,34, 3639,42, 3639,1518, 3640,1526, 3642,1534,
  67, 5917,5, 5909,2, 5897,0, 5221,0, 5208,2, 5197,7, 5191,12, 4989,215, 4981,225, 4977,237,
  4976,245, 4976,1518, 4977,1526, 4979,1534, 4983,1541, 4989,1548, 4995,1553, 5002,1557, 5010,1559,
  5018,1560, 5213,1560, 5221,1559, 5229,1557, 5236,1553, 5243,1548, 5248,1541, 5252,1534, 5254,1526,
  5255,1518, 5255,1143, 5256,1136, 5261,1123, 5272,1112, 5280,1108, 5297,1102, 5791,1004, 5804,1003,
  5817,1003, 5829,1006, 5840,1011, 5850,1018, 5857,1026, 5862,1035, 5863,1045, 5863,1518, 5864,1526,
  5866,1534, 5870,1541, 5875,1548, 5881,1553, 5889,1557, 5897,1559, 5905,1560, 6099,1560, 6108,1559,
  6116,1557, 6123,1553, 6129,1548, 6135,1541, 6138,1534, 6141,1526, 6142,1518, 6141,241, 6138,229,
  6135,222, 6129,215, 5927,12,
  32, 5680,262, 5695,267, 5703,272, 5846,378, 5854,384, 5861,395, 5863,408, 5863,697, 5859,711,
  5857,717, 5851,723, 5838,732, 5821,738, 5327,836, 5314,838, 5301,837, 5289,834, 5278,829,
  5268,822, 5260,814, 5256,805, 5255,796, 5255,408, 5256,399, 5261,388, 5271,378, 5415,272,
  5423,267, 5433,263, 5444,261, 5454,260, 5664,260,
  48, 6293,12, 6288,19, 6284,26, 6282,34, 6281,42, 6281,1518, 6282,1526, 6284,1534, 6288,1541,
  6293,1548, 6300,1553, 6307,1557, 6315,1559, 6323,1560, 6518,1560, 6526,1559, 6534,1557, 6541,1553,
  6548,1548, 6553,1541, 6557,1534, 6559,1526, 6560,1518, 6560,1046, 6561,1039, 6566,1026, 6577,1015,
  6585,1011, 6601,1005, 7415,825, 7428,819, 7433,815, 7442,804, 7446,791, 7446,784, 7446,42,
  7446,34, 7443,26, 7439,19, 7434,12, 7428,7, 7420,3, 7413,1, 7404,0, 6323,0, 6315,1, 6307,3,
  6300,7,
  33, 6582,732, 6573,725, 6565,717, 6561,708, 6560,698, 6560,302, 6561,294, 6564,286, 6569,279,
  6576,272, 6585,267, 6594,263, 6605,261, 6616,260, 7099,260, 7111,261, 7121,263, 7130,267,
  7138,272, 7145,279, 7150,286, 7154,294, 7156,302, 7156,600, 7152,613, 7144,626, 7137,631,
  7130,635, 7113,641, 6630,739, 6618,740, 6605,740, 6593,737,
  34, 7642,1541, 7647,1548, 7653,1553, 7661,1557, 7669,1559, 7677,1560, 8556,1560, 8564,1559,
  8575,1555, 8585,1548, 8788,1345, 8795,1335, 8799,1323, 8800,1315, 8800,245, 8799,237, 8795,225,
  8788,215, 8585,12, 8575,5, 8568,2, 8556,0, 7677,0, 7669,1, 7661,3, 7653,7, 7647,12, 7642,19,
  7638,26, 7635,34, 7635,42, 7635,1518, 7635,1526, 7638,1534,
  32, 8448,262, 8459,265, 8468,270, 8509,299, 8517,310, 8521,322, 8521,1234, 8519,1246, 8515,1254,
  8509,1261, 8468,1290, 8453,1297, 8437,1300, 7971,1300, 7959,1299, 7949,1297, 7938,1293, 7930,1288,
  7923,1281, 7918,1274, 7914,1266, 7914,1258, 7914,302, 7914,294, 7918,286, 7923,279, 7930,272,
  7938,267, 7949,263, 7959,261, 7971,260, 8432,260,
  32, 1199,1536, 1203,1527, 1204,1518, 1203,1509, 1094,1018, 1091,1010, 1087,1003, 1081,996,
  1075,991, 1067,988, 1059,986, 1050,985, 1042,987, 820,1040, 810,1043, 800,1047, 792,1053,
  786,1059, 782,1067, 779,1075, 778,1083, 780,1091, 927,1528, 933,1541, 942,1551, 954,1558,
  961,1559, 1161,1560, 1171,1559, 1180,1556, 1188,1551, 1194,1544,
  32, 7480,1536, 7484,1527, 7485,1518, 7484,1509, 7375,1018, 7372,1010, 7368,1003, 7362,996,
  7356,991, 7348,988, 7340,986, 7331,985, 7323,987, 7101,1040, 7091,1043, 7081,1047, 7073,1053,
  7067,1059, 7063,1067, 7060,1075, 7060,1083, 7061,1091, 7208,1528, 7214,1541, 7218,1546, 7229,1555,
  7242,1559, 7443,1560, 7452,1559, 7461,1556, 7469,1551, 7475,1544,
};

struct Renderer {
  FT_Library ft;
  FT_Face face;
  bool has_font;
};

static inline double clampd(double v, double lo, double hi) {
  return v < lo ? lo : (v > hi ? hi : v);
}

static inline uint32_t pack_xrgb(Color c) {
  return ((uint32_t)c.r << 16) | ((uint32_t)c.g << 8) | (uint32_t)c.b;
}

static inline Color blend_color(Color bg, Color fg, double a) {
  a = clampd(a, 0.0, 1.0);
  double inv = 1.0 - a;
  Color out;
  out.r = (uint8_t)lround(bg.r * inv + fg.r * a);
  out.g = (uint8_t)lround(bg.g * inv + fg.g * a);
  out.b = (uint8_t)lround(bg.b * inv + fg.b * a);
  return out;
}

Color color_from_hex(const char *hex, Color fallback) {
  if (!hex || hex[0] != '#' || strlen(hex) != 7) return fallback;
  for (int i = 1; i < 7; i++) {
    if (!isxdigit((unsigned char)hex[i])) return fallback;
  }
  unsigned int r = 0, g = 0, b = 0;
  if (sscanf(hex + 1, "%2x%2x%2x", &r, &g, &b) != 3) return fallback;
  return (Color){ (uint8_t)r, (uint8_t)g, (uint8_t)b };
}

void splash_colors_defaults(SplashColors *c) {
  c->background = (Color){ 0x1a, 0x1b, 0x26 };
  c->foreground = (Color){ 0xa9, 0xb1, 0xd6 };
  c->accent = (Color){ 0x7a, 0xa2, 0xf7 };
  c->error = (Color){ 0xf7, 0x76, 0x8e };
}

void splash_colors_load(SplashColors *c, const char *path) {
  splash_colors_defaults(c);
  if (!path) return;
  FILE *f = fopen(path, "r");
  if (!f) return;
  char line[128];
  while (fgets(line, sizeof(line), f)) {
    char *nl = strpbrk(line, "\r\n");
    if (nl) *nl = '\0';
    char *eq = strchr(line, '=');
    if (!eq) continue;
    *eq = '\0';
    const char *key = line;
    const char *val = eq + 1;
    if (strcmp(key, "background") == 0) c->background = color_from_hex(val, c->background);
    else if (strcmp(key, "foreground") == 0) c->foreground = color_from_hex(val, c->foreground);
    else if (strcmp(key, "accent") == 0) c->accent = color_from_hex(val, c->accent);
    else if (strcmp(key, "error") == 0) c->error = color_from_hex(val, c->error);
  }
  fclose(f);
}

/* RGB <-> HSL matching Qt's QColor HSL model (h in [0,1), s in [0,1], l in [0,1]) */
static void rgb_to_hsl(Color c, double *h_out, double *s_out, double *l_out) {
  double r = c.r / 255.0, g = c.g / 255.0, b = c.b / 255.0;
  double mx = fmax(r, fmax(g, b));
  double mn = fmin(r, fmin(g, b));
  double l = (mx + mn) * 0.5;
  double d = mx - mn;
  double h = 0.0, s = 0.0;
  if (d > 1e-9) {
    s = l > 0.5 ? d / (2.0 - mx - mn) : d / (mx + mn);
    if (mx == r) h = (g - b) / d + (g < b ? 6.0 : 0.0);
    else if (mx == g) h = (b - r) / d + 2.0;
    else h = (r - g) / d + 4.0;
    h /= 6.0;
  }
  *h_out = h;
  *s_out = s;
  *l_out = l;
}

static double hue_to_rgb(double p, double q, double t) {
  if (t < 0.0) t += 1.0;
  if (t > 1.0) t -= 1.0;
  if (t < 1.0 / 6.0) return p + (q - p) * 6.0 * t;
  if (t < 0.5) return q;
  if (t < 2.0 / 3.0) return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
  return p;
}

static Color hsl_to_rgb(double h, double s, double l) {
  double r, g, b;
  if (s <= 1e-9) {
    r = g = b = l;
  } else {
    double q = l < 0.5 ? l * (1.0 + s) : l + s - l * s;
    double p = 2.0 * l - q;
    r = hue_to_rgb(p, q, h + 1.0 / 3.0);
    g = hue_to_rgb(p, q, h);
    b = hue_to_rgb(p, q, h - 1.0 / 3.0);
  }
  return (Color){
    (uint8_t)lround(clampd(r, 0.0, 1.0) * 255.0),
    (uint8_t)lround(clampd(g, 0.0, 1.0) * 255.0),
    (uint8_t)lround(clampd(b, 0.0, 1.0) * 255.0),
  };
}

/* Pixel surface helper */
typedef struct {
  uint32_t *px;
  int w;
  int h;
  int stride;
  int clip_x0, clip_y0, clip_x1, clip_y1;
} Canvas;

static inline void blend_pixel(Canvas *cv, int x, int y, Color fg, double a) {
  if (x < cv->clip_x0 || x >= cv->clip_x1 || y < cv->clip_y0 || y >= cv->clip_y1) return;
  if (a <= 0.001) return;
  uint32_t *dst = &cv->px[y * cv->stride + x];
  if (a >= 0.999) {
    *dst = pack_xrgb(fg);
    return;
  }
  uint32_t bgp = *dst;
  Color bg = { (uint8_t)((bgp >> 16) & 0xff), (uint8_t)((bgp >> 8) & 0xff), (uint8_t)(bgp & 0xff) };
  *dst = pack_xrgb(blend_color(bg, fg, a));
}

static void fill_rect(Canvas *cv, double x, double y, double w, double h, Color c, double alpha) {
  int x0 = (int)floor(x), y0 = (int)floor(y);
  int x1 = (int)ceil(x + w), y1 = (int)ceil(y + h);
  if (x0 < cv->clip_x0) x0 = cv->clip_x0;
  if (y0 < cv->clip_y0) y0 = cv->clip_y0;
  if (x1 > cv->clip_x1) x1 = cv->clip_x1;
  if (y1 > cv->clip_y1) y1 = cv->clip_y1;
  for (int py = y0; py < y1; py++) {
    double cov_y = fmin((double)(py + 1), y + h) - fmax((double)py, y);
    if (cov_y <= 0.0) continue;
    for (int px = x0; px < x1; px++) {
      double cov_x = fmin((double)(px + 1), x + w) - fmax((double)px, x);
      if (cov_x <= 0.0) continue;
      blend_pixel(cv, px, py, c, alpha * cov_x * cov_y);
    }
  }
}

/* SDF rounded rectangle (r = corner radius) */
static double sdf_rrect(double px, double py, double x, double y, double w, double h, double r) {
  double cx = x + w * 0.5;
  double cy = y + h * 0.5;
  double hx = w * 0.5 - r;
  double hy = h * 0.5 - r;
  if (hx < 0.0) hx = 0.0;
  if (hy < 0.0) hy = 0.0;
  double dx = fabs(px - cx) - hx;
  double dy = fabs(py - cy) - hy;
  double ox = dx > 0.0 ? dx : 0.0;
  double oy = dy > 0.0 ? dy : 0.0;
  double inside = fmin(fmax(dx, dy), 0.0);
  return hypot(ox, oy) + inside - r;
}

static void fill_rrect(Canvas *cv, double x, double y, double w, double h, double r, Color c) {
  int x0 = (int)floor(x - 1.0), y0 = (int)floor(y - 1.0);
  int x1 = (int)ceil(x + w + 1.0), y1 = (int)ceil(y + h + 1.0);
  if (x0 < cv->clip_x0) x0 = cv->clip_x0;
  if (y0 < cv->clip_y0) y0 = cv->clip_y0;
  if (x1 > cv->clip_x1) x1 = cv->clip_x1;
  if (y1 > cv->clip_y1) y1 = cv->clip_y1;
  for (int py = y0; py < y1; py++) {
    for (int px = x0; px < x1; px++) {
      double d = sdf_rrect(px + 0.5, py + 0.5, x, y, w, h, r);
      double cov = clampd(0.5 - d, 0.0, 1.0);
      if (cov > 0.0) blend_pixel(cv, px, py, c, cov);
    }
  }
}

static void stroke_rrect_inside(Canvas *cv, double x, double y, double w, double h,
                                double r, double bw, Color c) {
  int x0 = (int)floor(x - 1.0), y0 = (int)floor(y - 1.0);
  int x1 = (int)ceil(x + w + 1.0), y1 = (int)ceil(y + h + 1.0);
  if (x0 < cv->clip_x0) x0 = cv->clip_x0;
  if (y0 < cv->clip_y0) y0 = cv->clip_y0;
  if (x1 > cv->clip_x1) x1 = cv->clip_x1;
  if (y1 > cv->clip_y1) y1 = cv->clip_y1;
  double ir = fmax(0.0, r - bw);
  for (int py = y0; py < y1; py++) {
    for (int px = x0; px < x1; px++) {
      double d_out = sdf_rrect(px + 0.5, py + 0.5, x, y, w, h, r);
      double d_in = sdf_rrect(px + 0.5, py + 0.5, x + bw, y + bw, w - 2.0 * bw, h - 2.0 * bw, ir);
      double cov = clampd(0.5 - fmax(d_out, -d_in), 0.0, 1.0);
      if (cov > 0.0) blend_pixel(cv, px, py, c, cov);
    }
  }
}

static void fill_circle(Canvas *cv, double cx, double cy, double r, Color c) {
  int x0 = (int)floor(cx - r - 1.0), y0 = (int)floor(cy - r - 1.0);
  int x1 = (int)ceil(cx + r + 1.0), y1 = (int)ceil(cy + r + 1.0);
  if (x0 < cv->clip_x0) x0 = cv->clip_x0;
  if (y0 < cv->clip_y0) y0 = cv->clip_y0;
  if (x1 > cv->clip_x1) x1 = cv->clip_x1;
  if (y1 > cv->clip_y1) y1 = cv->clip_y1;
  for (int py = y0; py < y1; py++) {
    double dy = (py + 0.5) - cy;
    for (int px = x0; px < x1; px++) {
      double dx = (px + 0.5) - cx;
      double d = hypot(dx, dy) - r;
      double cov = clampd(0.5 - d, 0.0, 1.0);
      if (cov > 0.0) blend_pixel(cv, px, py, c, cov);
    }
  }
}

static double dist_segment(double px, double py, double ax, double ay, double bx, double by) {
  double vx = bx - ax, vy = by - ay;
  double wx = px - ax, wy = py - ay;
  double len2 = vx * vx + vy * vy;
  double t = len2 > 1e-12 ? clampd((wx * vx + wy * vy) / len2, 0.0, 1.0) : 0.0;
  return hypot(px - (ax + t * vx), py - (ay + t * vy));
}

static void stroke_segment_round(Canvas *cv, double ax, double ay, double bx, double by,
                                 double width, Color c) {
  double r = width * 0.5;
  int x0 = (int)floor(fmin(ax, bx) - r - 1.0);
  int y0 = (int)floor(fmin(ay, by) - r - 1.0);
  int x1 = (int)ceil(fmax(ax, bx) + r + 1.0);
  int y1 = (int)ceil(fmax(ay, by) + r + 1.0);
  if (x0 < cv->clip_x0) x0 = cv->clip_x0;
  if (y0 < cv->clip_y0) y0 = cv->clip_y0;
  if (x1 > cv->clip_x1) x1 = cv->clip_x1;
  if (y1 > cv->clip_y1) y1 = cv->clip_y1;
  for (int py = y0; py < y1; py++) {
    for (int px = x0; px < x1; px++) {
      double d = dist_segment(px + 0.5, py + 0.5, ax, ay, bx, by) - r;
      double cov = clampd(0.5 - d, 0.0, 1.0);
      if (cov > 0.0) blend_pixel(cv, px, py, c, cov);
    }
  }
}

/* The wordmark's five bands, shaded from one color as Logo.qml does */
static void logo_bands(Color color, Color bands[5]) {
  double hh, ss, ll;
  rgb_to_hsl(color, &hh, &ss, &ll);
  double mid = clampd(ll, 0.45, 0.72);
  double l0 = fmin(0.92, mid + (1.0 - mid) * 0.62);
  double l1 = fmin(0.84, mid + (1.0 - mid) * 0.30);
  double l3 = fmax(0.28, mid * 0.66);
  double l4 = fmax(0.18, mid * 0.38);

  bands[0] = hsl_to_rgb(hh, ss, l0);
  bands[1] = hsl_to_rgb(hh, ss, l1);
  bands[2] = hsl_to_rgb(hh, ss, mid);
  bands[3] = hsl_to_rgb(hh, ss * 0.65, l3);
  bands[4] = hsl_to_rgb(hh, ss * 0.50, l4);
}

/* Which of the five bands one of the 18 rows is in */
static int logo_band(int row) {
  if (row < 5) return 0;
  if (row < 7) return 1;
  if (row < 11) return 2;
  if (row < 14) return 3;
  return 4;
}

static int compare_doubles(const void *a, const void *b) {
  double x = *(const double *)a, y = *(const double *)b;
  return (x > y) - (x < y);
}

/* Where the line at height ly crosses the wordmark's outlines, left to right, in its units */
static int logo_crossings(double ly, double *xs, int max) {
  int n = 0;
  size_t i = 0;
  while (i < sizeof LOGO_OUTLINES / sizeof *LOGO_OUTLINES) {
    int points = LOGO_OUTLINES[i++];
    const short *p = &LOGO_OUTLINES[i];
    for (int a = 0; a < points; a++) {
      int b = (a + 1) % points;
      double ax = p[a * 2] / 10.0, ay = p[a * 2 + 1] / 10.0;
      double bx = p[b * 2] / 10.0, by = p[b * 2 + 1] / 10.0;
      if ((ay <= ly) != (by <= ly) && n < max) xs[n++] = ax + (ly - ay) * (bx - ax) / (by - ay);
    }
    i += (size_t)points * 2;
  }
  qsort(xs, (size_t)n, sizeof *xs, compare_doubles);
  return n;
}

/* Draw Reynard 5-band wordmark matching Logo.qml. Its bars roll down over it, a row a step, coming
 * back in at the top, and roll_level fades between that and the bars at rest. */
static void draw_logo(Canvas *cv, double x, double y, double w, double h, const SplashState *state) {
  enum { LINES = 4, CROSSINGS = 128 };
  Color bands[5];
  Color rows[18];
  logo_bands(state->colors.accent, bands);
  for (int row = 0; row < 18; row++) {
    Color rolled = bands[logo_band((row + ROLL_STEPS - state->roll_step) % ROLL_STEPS)];
    rows[row] = blend_color(bands[logo_band(row)], rolled, (double)state->roll_level / ROLL_LEVEL_MAX);
  }

  int x0 = (int)floor(x), x1 = (int)ceil(x + w);
  int y0 = (int)floor(y), y1 = (int)ceil(y + h);
  if (x1 <= x0) return;
  /* For each pixel of a row: how much of it is covered, and the covered colors' sum */
  double (*sum)[4] = malloc((size_t)(x1 - x0) * sizeof *sum);
  if (!sum) return;

  for (int py = y0; py < y1; py++) {
    memset(sum, 0, (size_t)(x1 - x0) * sizeof *sum);
    for (int line = 0; line < LINES; line++) {
      double ly = (py + (line + 0.5) / LINES - y) / h;
      if (ly < 0.0 || ly >= 1.0) continue;
      Color c = rows[(int)(ly * 18.0)];
      double xs[CROSSINGS];
      int n = logo_crossings(ly * LOGO_H, xs, CROSSINGS);
      for (int i = 0; i + 1 < n; i += 2) {
        double sx0 = x + xs[i] * w / LOGO_W, sx1 = x + xs[i + 1] * w / LOGO_W;
        for (int px = (int)floor(sx0); px < x1 && px < sx1; px++) {
          if (px < x0) continue;
          double cov = (fmin(sx1, px + 1.0) - fmax(sx0, px)) / LINES;
          double *at = sum[px - x0];
          at[0] += cov;
          at[1] += cov * c.r;
          at[2] += cov * c.g;
          at[3] += cov * c.b;
        }
      }
    }
    for (int px = x0; px < x1; px++) {
      const double *at = sum[px - x0];
      if (at[0] <= 0.0) continue;
      Color c = { (uint8_t)lround(at[1] / at[0]), (uint8_t)lround(at[2] / at[0]),
                  (uint8_t)lround(at[3] / at[0]) };
      blend_pixel(cv, px, py, c, at[0]);
    }
  }
  free(sum);
}

/* Padlock on 84x96 grid matching Lock.qml */
static void draw_lock(Canvas *cv, double x, double y, double height, Color color, Color cutout) {
  double u = height / 96.0;
  double w = 84.0 * u;

  /* Shackle: legs x=20 & x=64 from y=28..46, top semicircle center (42,28) r=22, stroke=12 */
  double cx = x + 42.0 * u;
  double cy = y + 28.0 * u;
  double rad = 22.0 * u;
  double half_sw = 6.0 * u;
  int x0 = (int)floor(x + 12.0 * u), y0 = (int)floor(y);
  int x1 = (int)ceil(x + 72.0 * u), y1 = (int)ceil(y + 48.0 * u);
  if (x0 < cv->clip_x0) x0 = cv->clip_x0;
  if (y0 < cv->clip_y0) y0 = cv->clip_y0;
  if (x1 > cv->clip_x1) x1 = cv->clip_x1;
  if (y1 > cv->clip_y1) y1 = cv->clip_y1;
  for (int py = y0; py < y1; py++) {
    double sy = py + 0.5;
    for (int px = x0; px < x1; px++) {
      double sx = px + 0.5;
      double d = 1e9;
      if (sy <= cy) {
        d = fabs(hypot(sx - cx, sy - cy) - rad) - half_sw;
      } else if (sy <= y + 46.0 * u) {
        double dl = fabs(sx - (x + 20.0 * u)) - half_sw;
        double dr = fabs(sx - (x + 64.0 * u)) - half_sw;
        d = fmin(dl, dr);
      }
      double cov = clampd(0.5 - d, 0.0, 1.0);
      if (cov > 0.0) blend_pixel(cv, px, py, color, cov);
    }
  }

  /* Body */
  fill_rrect(cv, x, y + 40.0 * u, w, 56.0 * u, 12.0 * u, color);
  /* Keyhole cutout */
  fill_rrect(cv, x + 38.0 * u, y + 58.0 * u, 8.0 * u, 22.0 * u, 4.0 * u, cutout);
}

/* Distance to quadratic Bezier via polyline approximation (24 segments) */
static double dist_quad_bezier(double px, double py,
                               double x0, double y0, double cx, double cy, double x1, double y1) {
  const int N = 24;
  double best = 1e9;
  double ax = x0, ay = y0;
  for (int i = 1; i <= N; i++) {
    double t = (double)i / N;
    double it = 1.0 - t;
    double bx = it * it * x0 + 2.0 * it * t * cx + t * t * x1;
    double by = it * it * y0 + 2.0 * it * t * cy + t * t * y1;
    double d = dist_segment(px, py, ax, ay, bx, by);
    if (d < best) best = d;
    ax = bx;
    ay = by;
  }
  return best;
}

/* Eye icon on 96x64 grid matching Eye.qml */
static void draw_eye(Canvas *cv, double x, double y, double height,
                     Color color, Color cutout, bool crossed) {
  double u = height / 64.0;
  double w = 96.0 * u;
  double half_sw = 4.0 * u;

  int bx0 = (int)floor(x - 2.0), by0 = (int)floor(y - 2.0);
  int bx1 = (int)ceil(x + w + 2.0), by1 = (int)ceil(y + height + 2.0);
  if (bx0 < cv->clip_x0) bx0 = cv->clip_x0;
  if (by0 < cv->clip_y0) by0 = cv->clip_y0;
  if (bx1 > cv->clip_x1) bx1 = cv->clip_x1;
  if (by1 > cv->clip_y1) by1 = cv->clip_y1;

  double p0x = x + 4.0 * u, p0y = y + 32.0 * u;
  double p1x = x + 92.0 * u, p1y = y + 32.0 * u;
  double ctop_x = x + 48.0 * u, ctop_y = y - 14.0 * u;
  double cbot_x = x + 48.0 * u, cbot_y = y + 78.0 * u;

  for (int py = by0; py < by1; py++) {
    for (int px = bx0; px < bx1; px++) {
      double d1 = dist_quad_bezier(px + 0.5, py + 0.5, p0x, p0y, ctop_x, ctop_y, p1x, p1y);
      double d2 = dist_quad_bezier(px + 0.5, py + 0.5, p0x, p0y, cbot_x, cbot_y, p1x, p1y);
      double d = fmin(d1, d2) - half_sw;
      double cov = clampd(0.5 - d, 0.0, 1.0);
      if (cov > 0.0) blend_pixel(cv, px, py, color, cov);
    }
  }

  /* Pupil */
  fill_circle(cv, x + 48.0 * u, y + 32.0 * u, 13.0 * u, color);

  if (crossed) {
    stroke_segment_round(cv, x + 16.0 * u, y + 60.0 * u, x + 80.0 * u, y + 4.0 * u, 20.0 * u, cutout);
    stroke_segment_round(cv, x + 16.0 * u, y + 60.0 * u, x + 80.0 * u, y + 4.0 * u, 8.0 * u, color);
  }
}

/* Keyboard icon on 20x14 grid matching Keyboard.qml */
static void draw_keyboard(Canvas *cv, double x, double y, double height, Color color) {
  double u = height / 14.0;
  double w = 20.0 * u;
  stroke_rrect_inside(cv, x, y, w, height, 2.0 * u, 2.0 * u, color);
  for (int idx = 0; idx < 10; idx++) {
    double kx = x + (3.0 + (idx % 5) * 3.0) * u;
    double ky = y + (3.0 + (idx / 5) * 3.0) * u;
    fill_rect(cv, kx, ky, 2.0 * u, 2.0 * u, color, 1.0);
  }
  fill_rect(cv, x + 6.0 * u, y + 9.0 * u, 8.0 * u, 2.0 * u, color, 1.0);
}

/* Simple crisp arrow cursor */
static void draw_cursor_arrow(Canvas *cv, double x, double y, double scale) {
  static const double pts[7][2] = {
    { 0, 0 }, { 0, 17 }, { 4.2, 13.0 }, { 7.5, 19.5 }, { 10.2, 18.2 }, { 7.0, 11.8 }, { 12.2, 11.8 }
  };
  double s = scale;
  double poly[7][2];
  double minx = 1e9, miny = 1e9, maxx = -1e9, maxy = -1e9;
  for (int i = 0; i < 7; i++) {
    poly[i][0] = x + pts[i][0] * s;
    poly[i][1] = y + pts[i][1] * s;
    if (poly[i][0] < minx) minx = poly[i][0];
    if (poly[i][1] < miny) miny = poly[i][1];
    if (poly[i][0] > maxx) maxx = poly[i][0];
    if (poly[i][1] > maxy) maxy = poly[i][1];
  }
  Color outline = { 0x10, 0x10, 0x16 };
  Color white = { 0xf5, 0xf5, 0xfa };
  int x0 = (int)floor(minx - 2.0 * s), y0 = (int)floor(miny - 2.0 * s);
  int x1 = (int)ceil(maxx + 2.0 * s), y1 = (int)ceil(maxy + 2.0 * s);
  if (x0 < cv->clip_x0) x0 = cv->clip_x0;
  if (y0 < cv->clip_y0) y0 = cv->clip_y0;
  if (x1 > cv->clip_x1) x1 = cv->clip_x1;
  if (y1 > cv->clip_y1) y1 = cv->clip_y1;

  for (int py = y0; py < y1; py++) {
    double sy = py + 0.5;
    for (int px = x0; px < x1; px++) {
      double sx = px + 0.5;
      bool inside = false;
      double edge_d = 1e9;
      for (int i = 0, j = 6; i < 7; j = i++) {
        double xi = poly[i][0], yi = poly[i][1];
        double xj = poly[j][0], yj = poly[j][1];
        if ((yi > sy) != (yj > sy) && sx < (xj - xi) * (sy - yi) / (yj - yi) + xi) {
          inside = !inside;
        }
        double d = dist_segment(sx, sy, xi, yi, xj, yj);
        if (d < edge_d) edge_d = d;
      }
      double sd = inside ? -edge_d : edge_d;
      double out_cov = clampd(0.5 - (sd - 1.1 * s), 0.0, 1.0);
      if (out_cov > 0.0) blend_pixel(cv, px, py, outline, out_cov);
      double in_cov = clampd(0.5 - sd, 0.0, 1.0);
      if (in_cov > 0.0) blend_pixel(cv, px, py, white, in_cov);
    }
  }
}

/* UTF-8 decoder */
static uint32_t utf8_next(const char **p) {
  const unsigned char *s = (const unsigned char *)*p;
  if (!*s) return 0;
  uint32_t cp;
  if (s[0] < 0x80) {
    cp = s[0];
    *p += 1;
  } else if ((s[0] & 0xe0) == 0xc0 && s[1]) {
    cp = ((uint32_t)(s[0] & 0x1f) << 6) | (s[1] & 0x3f);
    *p += 2;
  } else if ((s[0] & 0xf0) == 0xe0 && s[1] && s[2]) {
    cp = ((uint32_t)(s[0] & 0x0f) << 12) | ((uint32_t)(s[1] & 0x3f) << 6) | (s[2] & 0x3f);
    *p += 3;
  } else if ((s[0] & 0xf8) == 0xf0 && s[1] && s[2] && s[3]) {
    cp = ((uint32_t)(s[0] & 0x07) << 18) | ((uint32_t)(s[1] & 0x3f) << 12) |
         ((uint32_t)(s[2] & 0x3f) << 6) | (s[3] & 0x3f);
    *p += 4;
  } else {
    cp = 0xfffd;
    *p += 1;
  }
  return cp;
}

static size_t utf8_count(const char *s) {
  size_t n = 0;
  while (*s) {
    utf8_next(&s);
    n++;
  }
  return n;
}

static double measure_text_px(Renderer *r, const char *text, int px_size) {
  if (!r || !r->has_font || !text || !*text) return 0.0;
  FT_Set_Pixel_Sizes(r->face, 0, (FT_UInt)px_size);
  double pen = 0.0;
  const char *p = text;
  while (*p) {
    uint32_t cp = utf8_next(&p);
    if (FT_Load_Char(r->face, cp, FT_LOAD_DEFAULT) == 0) {
      pen += r->face->glyph->advance.x / 64.0;
    }
  }
  return pen;
}

static void draw_text_px(Renderer *r, Canvas *cv, const char *text, int px_size,
                         double x, double cy, Color color) {
  if (!r || !r->has_font || !text || !*text) return;
  FT_Set_Pixel_Sizes(r->face, 0, (FT_UInt)px_size);
  /* Vertically center cap height on cy */
  double asc = r->face->size->metrics.ascender / 64.0;
  double desc = r->face->size->metrics.descender / 64.0;
  double baseline = cy + (asc + desc) * 0.5 - desc * 0.15;
  double pen_x = x;

  const char *p = text;
  while (*p) {
    uint32_t cp = utf8_next(&p);
    if (FT_Load_Char(r->face, cp, FT_LOAD_RENDER | FT_LOAD_TARGET_NORMAL) != 0) continue;
    FT_GlyphSlot g = r->face->glyph;
    FT_Bitmap *bm = &g->bitmap;
    int gx = (int)lround(pen_x) + g->bitmap_left;
    int gy = (int)lround(baseline) - g->bitmap_top;
    for (unsigned int row = 0; row < bm->rows; row++) {
      int py = gy + (int)row;
      if (py < cv->clip_y0 || py >= cv->clip_y1) continue;
      for (unsigned int col = 0; col < bm->width; col++) {
        int px = gx + (int)col;
        if (px < cv->clip_x0 || px >= cv->clip_x1) continue;
        uint8_t v = bm->buffer[row * (unsigned int)bm->pitch + col];
        if (v > 0) blend_pixel(cv, px, py, color, v / 255.0);
      }
    }
    pen_x += g->advance.x / 64.0;
  }
}

Renderer *renderer_create(const char *font_path) {
  Renderer *r = calloc(1, sizeof(*r));
  if (!r) return NULL;
  if (FT_Init_FreeType(&r->ft) == 0) {
    if (font_path && FT_New_Face(r->ft, font_path, 0, &r->face) == 0) {
      r->has_font = true;
    }
  }
  return r;
}

void renderer_destroy(Renderer *r) {
  if (!r) return;
  if (r->has_font) FT_Done_Face(r->face);
  if (r->ft) FT_Done_FreeType(r->ft);
  free(r);
}

void renderer_draw(Renderer *r, uint32_t *pixels, int width, int height,
                   int stride_px, double scale, const SplashState *state,
                   bool draw_cursor, Rect *out_eye_rect, Rect *out_layout_rect) {
  if (!(scale > 0.0)) scale = 1.0;
  Canvas cv = {
    .px = pixels,
    .w = width,
    .h = height,
    .stride = stride_px,
    .clip_x0 = 0, .clip_y0 = 0, .clip_x1 = width, .clip_y1 = height,
  };

  /* Clear to background */
  uint32_t bg_packed = pack_xrgb(state->colors.background);
  for (int y = 0; y < height; y++) {
    uint32_t *row = pixels + y * stride_px;
    for (int x = 0; x < width; x++) row[x] = bg_packed;
  }

  double s = scale;
  double lw = width / s;
  double lh = height / s;

  /* Logo */
  double logo_w = fmin(880.0, lw - 80.0);
  if (logo_w < 84.0) logo_w = 84.0;
  double logo_h = logo_w * LOGO_H / LOGO_W;
  double logo_x = (lw - logo_w) * 0.5;
  double logo_y = (lh - logo_h) * 0.5;
  draw_logo(&cv, logo_x * s, logo_y * s, logo_w * s, logo_h * s, state);

  /* Password field coordinates (shared with progress bar & message) */
  double field_w = 286.0;
  double field_h = 48.0;
  double field_x = (lw - field_w) * 0.5;
  double field_y = logo_y + logo_h + 40.0;

  if (out_eye_rect) *out_eye_rect = (Rect){ 0, 0, 0, 0 };
  if (out_layout_rect) *out_layout_rect = (Rect){ 0, 0, 0, 0 };

  if (state->phase == PHASE_PASSWORD) {
    Color field_col = state->password_failed ? state->colors.error : state->colors.foreground;
    Color field_bg = blend_color(state->colors.background, (Color){ 0, 0, 0 }, 0.05);

    /* Lock icon */
    double lock_h = field_h * 0.8;
    double lock_w = lock_h * 84.0 / 96.0;
    double lock_x = field_x - 15.0 - lock_w;
    double lock_y = field_y + (field_h - lock_h) * 0.5;
    draw_lock(&cv, lock_x * s, lock_y * s, lock_h * s, field_col, state->colors.background);

    /* Field fill + 2px border */
    fill_rect(&cv, field_x * s, field_y * s, field_w * s, field_h * s, field_bg, 1.0);
    stroke_rrect_inside(&cv, field_x * s, field_y * s, field_w * s, field_h * s, 0.0, 2.0 * s, field_col);

    /* Eye icon */
    double eye_h = 14.0;
    double eye_w = eye_h * 96.0 / 64.0;
    double eye_x = field_x + field_w - 16.0 - eye_w;
    double eye_y = field_y + (field_h - eye_h) * 0.5;
    draw_eye(&cv, eye_x * s, eye_y * s, eye_h * s, field_col, field_bg, !state->password_revealed);
    if (out_eye_rect) {
      *out_eye_rect = (Rect){ eye_x - 8.0, eye_y - 8.0, eye_w + 16.0, eye_h + 16.0 };
    }

    double content_end = field_w - 16.0 - eye_w - 8.0;
    if (state->password_revealed) {
      int clip_x0 = (int)floor((field_x + 18.0) * s);
      int clip_x1 = (int)ceil((field_x + content_end) * s);
      int clip_y0 = (int)floor((field_y + 2.0) * s);
      int clip_y1 = (int)ceil((field_y + field_h - 2.0) * s);
      Canvas tcv = cv;
      if (clip_x0 > tcv.clip_x0) tcv.clip_x0 = clip_x0;
      if (clip_x1 < tcv.clip_x1) tcv.clip_x1 = clip_x1;
      if (clip_y0 > tcv.clip_y0) tcv.clip_y0 = clip_y0;
      if (clip_y1 < tcv.clip_y1) tcv.clip_y1 = clip_y1;

      int font_px = (int)lround(20.0 * s);
      double tw = measure_text_px(r, state->password, font_px);
      double box_w = (content_end - 18.0) * s;
      double tx = (field_x + 18.0) * s + fmin(0.0, box_w - tw);
      draw_text_px(r, &tcv, state->password, font_px, tx, (field_y + field_h * 0.5) * s,
                   state->colors.foreground);
    } else {
      int max_dots = (int)floor((content_end - 27.0) / 12.0) + 1;
      if (max_dots < 0) max_dots = 0;
      int n = (int)utf8_count(state->password);
      if (n > max_dots) n = max_dots;
      for (int i = 0; i < n; i++) {
        double cx = (field_x + 20.0 + i * 12.0 + 3.5) * s;
        double cy = (field_y + field_h * 0.5) * s;
        fill_circle(&cv, cx, cy, 3.5 * s, state->colors.foreground);
      }
    }

    /* Bottom-right layout switcher */
    if (state->layout_count > 1) {
      Color tint = state->colors.foreground;
      if (state->layout_flash_start_ms > 0 && state->now_ms >= state->layout_flash_start_ms) {
        double elapsed = (double)(state->now_ms - state->layout_flash_start_ms);
        if (elapsed < 450.0) {
          double t = elapsed / 450.0;
          double eased = 1.0 - (1.0 - t) * (1.0 - t); /* OutQuad */
          tint = blend_color(state->colors.accent, state->colors.foreground, eased);
        }
      }
      const char *label = state->layout_labels[state->layout_index];
      int font_px = (int)lround(16.0 * s);
      double label_w = measure_text_px(r, label, font_px) / s;
      double kb_h = 14.0;
      double kb_w = 20.0;
      double row_w = label_w + 10.0 + kb_w;
      double row_h = 18.0;
      double rx = lw - 32.0 - row_w;
      double ry = lh - 32.0 - row_h;

      draw_text_px(r, &cv, label, font_px, rx * s, (ry + row_h * 0.5) * s, tint);
      draw_keyboard(&cv, (rx + label_w + 10.0) * s, (ry + (row_h - kb_h) * 0.5) * s, kb_h * s, tint);
      if (out_layout_rect) {
        *out_layout_rect = (Rect){ rx - 8.0, ry - 8.0, row_w + 16.0, row_h + 16.0 };
      }
    }
  }

  /* Message under the field or logo; the unlock prompt's goes once it is answered */
  if (state->message[0] && state->phase != PHASE_PROGRESS) {
    int font_px = (int)lround(16.0 * s);
    double max_w = (lw - 80.0) * s;
    char buf[MAX_MESSAGE_BYTES];
    snprintf(buf, sizeof(buf), "%s", state->message);
    double tw = measure_text_px(r, buf, font_px);
    if (tw > max_w && max_w > 40.0) {
      size_t len = strlen(buf);
      while (len > 3) {
        len--;
        while (len > 0 && ((unsigned char)buf[len] & 0xc0) == 0x80) len--;
        buf[len] = '\0';
        char tmp[MAX_MESSAGE_BYTES];
        snprintf(tmp, sizeof(tmp), "%s...", buf);
        if (measure_text_px(r, tmp, font_px) <= max_w) {
          snprintf(buf, sizeof(buf), "%s", tmp);
          tw = measure_text_px(r, buf, font_px);
          break;
        }
      }
    }
    double mx = (width - tw) * 0.5;
    double my = (field_y + field_h + 24.0 + 8.0) * s;
    draw_text_px(r, &cv, buf, font_px, mx, my, state->colors.foreground);
  }

  /* Pointer cursor */
  if (draw_cursor && state->pointer_visible && state->phase == PHASE_PASSWORD) {
    draw_cursor_arrow(&cv, state->pointer_x * s, state->pointer_y * s, scale);
  }
}

bool renderer_write_ppm(const char *path, const uint32_t *pixels, int width, int height) {
  FILE *f = fopen(path, "wb");
  if (!f) return false;
  bool ok = fprintf(f, "P6\n%d %d\n255\n", width, height) > 0;
  uint8_t *row = ok ? malloc((size_t)width * 3) : NULL;
  if (!row) {
    fclose(f);
    return false;
  }
  size_t row_bytes = (size_t)width * 3;
  for (int y = 0; y < height && ok; y++) {
    for (int x = 0; x < width; x++) {
      uint32_t p = pixels[y * width + x];
      row[x * 3 + 0] = (uint8_t)((p >> 16) & 0xff);
      row[x * 3 + 1] = (uint8_t)((p >> 8) & 0xff);
      row[x * 3 + 2] = (uint8_t)(p & 0xff);
    }
    if (fwrite(row, 1, row_bytes, f) != row_bytes) {
      ok = false;
    }
  }
  free(row);
  if (ferror(f)) ok = false;
  if (fclose(f) != 0) ok = false;
  return ok;
}
