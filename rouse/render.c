#include "splash.h"

#include <ctype.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <ft2build.h>
#include FT_FREETYPE_H

/* The Reynard wordmark from default/splash/ui/Logo.qml: its closed outlines, each a count and
 * that many x, y points, in tenths of a unit of its 840x156 canvas */
#define LOGO_W 840
#define LOGO_H 156
static const short LOGO_OUTLINES[] = {
  48, 12,12, 7,19, 3,26, 1,34, 0,42, 0,1518, 1,1526, 3,1534, 7,1541, 12,1548, 19,1553, 26,1557,
  34,1559, 42,1560, 237,1560, 245,1559, 253,1557, 260,1553, 267,1548, 272,1541, 276,1534,
  278,1526, 279,1518, 279,1046, 281,1032, 284,1026, 292,1015, 304,1007, 310,1005, 974,825,
  981,823, 992,815, 1000,804, 1003,798, 1005,784, 1005,42, 1005,34, 1002,26, 998,19, 993,12,
  987,7, 979,3, 971,1, 963,0, 42,0, 34,1, 26,3, 19,7,
  33, 295,732, 289,725, 283,717, 280,708, 279,698, 279,302, 280,294, 282,286, 286,279, 291,272,
  298,267, 305,263, 313,261, 321,260, 684,260, 693,261, 700,263, 708,267, 714,272, 719,279,
  723,286, 726,294, 726,302, 726,600, 724,613, 718,626, 713,631, 702,638, 695,641, 332,739,
  323,740, 313,740, 304,737,
  100, 1332,7, 1326,12, 1321,19, 1317,26, 1314,34, 1314,42, 1314,1518, 1314,1526, 1317,1534,
  1321,1541, 1326,1548, 1332,1553, 1340,1557, 1347,1559, 1356,1560, 2147,1560, 2155,1559,
  2163,1557, 2170,1553, 2177,1548, 2182,1541, 2186,1534, 2188,1526, 2189,1518, 2189,1342,
  2188,1334, 2186,1326, 2182,1319, 2177,1312, 2170,1307, 2163,1303, 2155,1301, 2147,1300,
  1635,1300, 1626,1299, 1618,1297, 1611,1293, 1605,1288, 1600,1281, 1596,1274, 1593,1266,
  1592,1258, 1592,963, 1595,950, 1601,937, 1611,928, 1624,922, 2126,786, 2138,781, 2148,771,
  2155,759, 2156,753, 2157,594, 2156,584, 2152,575, 2147,567, 2140,560, 2132,556, 2123,553,
  2113,552, 2104,553, 1646,677, 1636,679, 1626,678, 1617,675, 1609,670, 1602,663, 1597,655,
  1594,646, 1592,636, 1592,302, 1593,294, 1596,286, 1600,279, 1605,272, 1611,267, 1618,263,
  1626,261, 1635,260, 2147,260, 2155,259, 2163,257, 2170,253, 2177,248, 2182,241, 2186,234,
  2188,226, 2189,218, 2189,42, 2188,34, 2186,26, 2182,19, 2177,12, 2170,7, 2163,3, 2155,1,
  2147,0, 1356,0, 1347,1, 1340,3,
  61, 3335,27, 3330,18, 3323,11, 3315,5, 3305,1, 3295,0, 3075,0, 3069,1, 3056,5, 3045,13,
  3041,18, 3035,30, 2894,487, 2888,499, 2879,508, 2867,514, 2854,517, 2841,514, 2829,508,
  2820,499, 2814,487, 2673,30, 2670,24, 2663,13, 2658,8, 2646,2, 2633,0, 2413,0, 2403,1, 2393,5,
  2385,11, 2378,18, 2373,27, 2371,37, 2371,48, 2374,57, 2713,941, 2715,950, 2715,1518, 2715,1526,
  2718,1534, 2722,1541, 2727,1548, 2733,1553, 2741,1557, 2749,1559, 2757,1560, 2951,1560,
  2960,1559, 2967,1557, 2975,1553, 2981,1548, 2986,1541, 2990,1534, 2993,1526, 2994,1518,
  2994,950, 2995,941, 3335,57, 3337,48, 3337,37,
  84, 3526,1541, 3531,1548, 3538,1553, 3545,1557, 3553,1559, 3561,1560, 3756,1560, 3764,1559,
  3772,1557, 3779,1553, 3785,1548, 3791,1541, 3795,1534, 3797,1526, 3798,1518, 3798,779,
  3800,765, 3807,752, 3818,743, 3831,738, 3845,737, 3858,741, 3870,749, 3878,761, 4244,1536,
  4251,1546, 4255,1550, 4265,1556, 4276,1560, 4282,1560, 4515,1560, 4523,1559, 4531,1557,
  4538,1553, 4544,1548, 4550,1541, 4554,1534, 4556,1526, 4557,1518, 4557,42, 4556,34, 4554,26,
  4550,19, 4544,12, 4538,7, 4531,3, 4523,1, 4515,0, 4320,0, 4312,1, 4304,3, 4297,7, 4290,12,
  4285,19, 4281,26, 4279,34, 4278,42, 4278,781, 4275,795, 4269,808, 4258,817, 4245,822, 4231,823,
  4217,819, 4206,811, 4198,799, 3832,24, 3825,14, 3816,7, 3811,4, 3805,2, 3793,0, 3561,0, 3553,1,
  3545,3, 3538,7, 3531,12, 3526,19, 3522,26, 3520,34, 3519,42, 3519,1518, 3520,1526, 3522,1534,
  67, 5597,5, 5589,2, 5577,0, 5061,0, 5048,2, 5037,7, 5031,12, 4829,215, 4821,225, 4817,237,
  4816,245, 4816,1518, 4817,1526, 4819,1534, 4823,1541, 4829,1548, 4835,1553, 4842,1557,
  4850,1559, 4858,1560, 5053,1560, 5061,1559, 5069,1557, 5076,1553, 5083,1548, 5088,1541,
  5092,1534, 5094,1526, 5095,1518, 5095,1143, 5096,1136, 5100,1123, 5108,1112, 5114,1108,
  5126,1102, 5490,1004, 5499,1003, 5509,1003, 5518,1006, 5526,1011, 5533,1018, 5538,1026,
  5542,1035, 5543,1045, 5543,1518, 5544,1526, 5546,1534, 5550,1541, 5555,1548, 5561,1553,
  5569,1557, 5577,1559, 5585,1560, 5779,1560, 5788,1559, 5796,1557, 5803,1553, 5809,1548,
  5815,1541, 5818,1534, 5821,1526, 5822,1518, 5821,241, 5818,229, 5815,222, 5809,215, 5607,12,
  32, 5408,262, 5419,267, 5425,272, 5530,378, 5536,384, 5541,395, 5543,408, 5543,697, 5540,711,
  5538,717, 5534,723, 5524,732, 5512,738, 5148,836, 5139,838, 5129,837, 5120,834, 5112,829,
  5105,822, 5099,814, 5096,805, 5095,796, 5095,408, 5096,399, 5100,388, 5107,378, 5213,272,
  5219,267, 5226,263, 5234,261, 5242,260, 5396,260,
  48, 6093,12, 6088,19, 6084,26, 6082,34, 6081,42, 6081,1518, 6082,1526, 6084,1534, 6088,1541,
  6093,1548, 6100,1553, 6107,1557, 6115,1559, 6123,1560, 6318,1560, 6326,1559, 6334,1557,
  6341,1553, 6348,1548, 6353,1541, 6357,1534, 6359,1526, 6360,1518, 6360,1046, 6361,1039,
  6365,1026, 6373,1015, 6379,1011, 6391,1005, 7055,825, 7068,819, 7073,815, 7082,804, 7086,791,
  7086,784, 7086,42, 7086,34, 7083,26, 7079,19, 7074,12, 7068,7, 7060,3, 7053,1, 7044,0, 6123,0,
  6115,1, 6107,3, 6100,7,
  33, 6377,732, 6370,725, 6364,717, 6361,708, 6360,698, 6360,302, 6361,294, 6363,286, 6367,279,
  6372,272, 6379,267, 6386,263, 6394,261, 6402,260, 6765,260, 6774,261, 6782,263, 6789,267,
  6795,272, 6800,279, 6804,286, 6807,294, 6808,302, 6808,600, 6805,613, 6799,626, 6794,631,
  6789,635, 6776,641, 6413,739, 6404,740, 6394,740, 6385,737,
  34, 7402,1541, 7407,1548, 7413,1553, 7421,1557, 7429,1559, 7437,1560, 8156,1560, 8164,1559,
  8175,1555, 8185,1548, 8388,1345, 8395,1335, 8399,1323, 8400,1315, 8400,245, 8399,237, 8395,225,
  8388,215, 8185,12, 8175,5, 8168,2, 8156,0, 7437,0, 7429,1, 7421,3, 7413,7, 7407,12, 7402,19,
  7398,26, 7395,34, 7395,42, 7395,1518, 7395,1526, 7398,1534,
  32, 8067,262, 8075,265, 8082,270, 8112,299, 8118,310, 8121,322, 8121,1234, 8119,1246,
  8116,1254, 8112,1261, 8082,1290, 8071,1297, 8059,1300, 7716,1300, 7707,1299, 7700,1297,
  7692,1293, 7686,1288, 7681,1281, 7677,1274, 7674,1266, 7674,1258, 7674,302, 7674,294, 7677,286,
  7681,279, 7686,272, 7692,267, 7700,263, 7707,261, 7716,260, 8055,260,
  32, 1039,1536, 1043,1527, 1044,1518, 1043,1509, 934,1018, 931,1010, 927,1003, 921,996, 915,991,
  907,988, 899,986, 890,985, 882,987, 686,1040, 678,1043, 671,1047, 665,1053, 660,1059, 657,1067,
  655,1075, 654,1083, 656,1091, 767,1528, 773,1541, 782,1551, 794,1558, 801,1559, 1001,1560,
  1011,1559, 1020,1556, 1028,1551, 1034,1544,
  32, 7120,1536, 7124,1527, 7125,1518, 7124,1509, 7015,1018, 7012,1010, 7008,1003, 7002,996,
  6996,991, 6988,988, 6980,986, 6971,985, 6963,987, 6767,1040, 6759,1043, 6752,1047, 6746,1053,
  6741,1059, 6738,1067, 6736,1075, 6736,1083, 6737,1091, 6848,1528, 6854,1541, 6858,1546,
  6869,1555, 6882,1559, 7083,1560, 7092,1559, 7101,1556, 7109,1551, 7115,1544,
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
  c->foreground = (Color){ 0xc0, 0xca, 0xf5 };
  c->accent = (Color){ 0xa8, 0xcd, 0x76 };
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
  double logo_w = fmin(840.0, lw - 80.0);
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
