#include "iconMatch.hpp"

#include <algorithm>
#include <cmath>
#include <fstream>

namespace IconMatch {
  namespace {
    constexpr float TURN = 6.2831853f;
    // How much of its square a drawing fills, as Papercraft's do.
    constexpr float FILL = 0.82f;

    SLab operator+(SLab a, SLab b) { return {a.L + b.L, a.a + b.a, a.b + b.b}; }
    SLab operator-(SLab a, SLab b) { return {a.L - b.L, a.a - b.a, a.b - b.b}; }
    SLab operator*(SLab a, float k) { return {a.L * k, a.a * k, a.b * k}; }

    float mix(float a, float b, float t) { return a + (b - a) * t; }
    SLab  mix(SLab a, SLab b, float t) { return a * (1 - t) + b * t; }
    float distance(SLab a, SLab b) { return std::sqrt((a.L - b.L) * (a.L - b.L) + (a.a - b.a) * (a.a - b.a) + (a.b - b.b) * (a.b - b.b)); }

    float smoothstep(float from, float to, float x) {
      const float t = std::clamp((x - from) / (to - from), 0.f, 1.f);
      return t * t * (3 - 2 * t);
    }

    float toLinear(float c) { return c <= .04045f ? c / 12.92f : std::pow((c + .055f) / 1.055f, 2.4f); }
    float toGamma(float c) {
      c = std::clamp(c, 0.f, 1.f);
      return c <= .0031308f ? 12.92f * c : 1.055f * std::pow(c, 1 / 2.4f) - .055f;
    }

    const std::array<float, 256>& linearTable() {
      static const auto TABLE = [] {
        std::array<float, 256> table{};
        for (int i = 0; i < 256; i++)
          table[i] = toLinear(i / 255.f);
        return table;
      }();
      return TABLE;
    }

    SLab toLab(float r, float g, float b) {
      const float l = std::cbrt(.4122214708f * r + .5363325363f * g + .0514459929f * b);
      const float m = std::cbrt(.2119034982f * r + .6806995451f * g + .1073969566f * b);
      const float s = std::cbrt(.0883024619f * r + .2817188376f * g + .6299787005f * b);
      return {.2104542553f * l + .7936177850f * m - .0040720468f * s, 1.9779984951f * l - 2.4285922050f * m + .4505937099f * s,
              .0259040371f * l + .7827717662f * m - .8086757660f * s};
    }

    // Linear red, green and blue.
    std::array<float, 3> fromLab(SLab c) {
      float l = c.L + .3963377774f * c.a + .2158037573f * c.b, m = c.L - .1055613458f * c.a - .0638541728f * c.b, s = c.L - .0894841775f * c.a - 1.2914855480f * c.b;
      l *= l * l;
      m *= m * m;
      s *= s * s;
      return {4.0767416621f * l - 3.3077115913f * m + .2309699292f * s, -1.2684380046f * l + 2.6097574011f * m - .3413193965f * s,
              -.0041960863f * l - .7034186147f * m + 1.7076147010f * s};
    }

    float hueDistance(float a, float b) {
      const float d = std::fabs(std::fmod(a - b, TURN));
      return std::min(d, TURN - d);
    }

    // How far a pixel counts as colored rather than as a white, grey or black.
    float colored(float L, float chroma) {
      return smoothstep(.02f, .045f, chroma * (1 + .5f * (1 - smoothstep(.15f, .5f, L))) * (1 - .55f * smoothstep(.72f, .88f, L)));
    }

    // The glow or soft shadow an icon came with goes; see-through light parts
    // firm up.
    float solid(float L, float alpha) {
      const float dark = 1 - smoothstep(.12f, .3f, L);
      return mix(std::pow(alpha, mix(1, .65f, smoothstep(.55f, .8f, L))), smoothstep(.45f, .85f, alpha), dark);
    }

    // The share of pixels that are detail too small for paper: those that
    // change when each takes the calmest of the four squares around it.
    float fineDetail(const SImage& icon) {
      constexpr int       REACH = 2;
      const int           n = icon.size, W = n + 1;
      std::vector<double> sums(W * W * 6, 0.);
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          const auto*  p = &icon.rgba[4 * (y * n + x)];
          const double a = p[3] / 255., L = (.3 * p[0] + .59 * p[1] + .11 * p[2]) / 255.;
          const double v[6] = {p[0] * a, p[1] * a, p[2] * a, a, L * a, L * L * a};
          for (int k = 0; k < 6; k++)
            sums[((y + 1) * W + x + 1) * 6 + k] = v[k] + sums[(y * W + x + 1) * 6 + k] + sums[((y + 1) * W + x) * 6 + k] - sums[(y * W + x) * 6 + k];
        }
      }

      int changed = 0, count = 0;
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          const auto* p = &icon.rgba[4 * (y * n + x)];
          if (p[3] < 128)
            continue;
          double calmest = 1e9;
          int    calm[3] = {p[0], p[1], p[2]};
          for (int q = 0; q < 4; q++) {
            const int x0 = std::max(0, q & 1 ? x : x - REACH), x1 = std::min(n, (q & 1 ? x + REACH : x) + 1);
            const int y0 = std::max(0, q & 2 ? y : y - REACH), y1 = std::min(n, (q & 2 ? y + REACH : y) + 1);
            double    v[6];
            for (int k = 0; k < 6; k++)
              v[k] = sums[(y1 * W + x1) * 6 + k] - sums[(y0 * W + x1) * 6 + k] - sums[(y1 * W + x0) * 6 + k] + sums[(y0 * W + x0) * 6 + k];
            if (v[3] < .5)
              continue;
            const double mean = v[4] / v[3], variance = v[5] / v[3] - mean * mean + .02 * (1 - v[3] / ((x1 - x0) * (y1 - y0)));
            if (variance < calmest) {
              calmest = variance;
              for (int k = 0; k < 3; k++)
                calm[k] = static_cast<int>(std::min(255., v[k] / v[3] + .5));
            }
          }
          int difference = 0;
          for (int k = 0; k < 3; k++)
            difference = std::max(difference, std::abs(p[k] - calm[k]));
          changed += difference > 38;
          count++;
        }
      }
      return count ? static_cast<float>(changed) / count : 0;
    }

    // Everything that depends only on the icon and the theme.
    struct STones {
      std::array<SLab, 4> role;
      SLab                dark, paper, low, main, mark;
      // Dark details turn to paper, on a theme whose main color is dark itself.
      bool  flip   = false;
      float plate  = 0, paperHeight = 2;
    };

    STones tones(const SStudy& icon, const STheme& theme) {
      STones              k;
      std::array<SLab, 4> colors = {theme.main, theme.mark, theme.orange, theme.main};

      // Some themes highlight in nearly their main color: the clearest other
      // one goes second then.
      const auto hueApart = [](SLab a, SLab b) { return std::hypot(a.a - b.a, a.b - b.b); };
      if (hueApart(theme.mark, theme.main) < .07f) {
        const SLab other = hueApart(theme.orange, theme.main) > hueApart(theme.red, theme.main) ? theme.orange : theme.red;
        if (hueApart(other, theme.main) > .1f) {
          colors[1] = other;
          colors[2] = theme.mark;
        }
      }

      k.paper = theme.paper;
      k.dark  = mix(theme.contrast, theme.ink, .25f);
      k.flip  = std::fabs(k.dark.L - theme.main.L) < .2f;
      k.plate = smoothstep(.2f, .4f, icon.plate) * (1 - icon.mono);

      for (int i = 0; i < 4; i++) {
        SLab c = colors[i];
        if (i && i < icon.hues) {
          // Colors that were light and dark beside each other stay so.
          const float apart = icon.lightness[i] - icon.lightness[0], side = apart > 0 ? 1 : -1;
          const float want = (theme.main.L < .35f ? .36f : .18f) * smoothstep(.25f, .45f, std::fabs(apart));
          if ((c.L - theme.main.L) * side < want)
            c.L = theme.main.L + side * want;
          if (std::fabs(c.L - theme.main.L) < .06f && hueApart(c, theme.main) < .06f)
            c.L += theme.main.L > .6f ? -.12f : .12f;
        }
        if (k.plate > 0) {
          const float side = theme.paper.L > .6f ? -1 : 1, need = .2f * k.plate;
          if ((c.L - theme.paper.L) * side < need)
            c = {theme.paper.L + side * need, c.a * .95f, c.b * .95f};
        }
        k.role[i] = c;
      }

      k.low = k.flip ? mix(theme.paper, theme.ink, smoothstep(.02f, .08f, icon.above)) : k.dark;
      if (k.flip) {
        k.dark = icon.plate > .5f ? mix(theme.contrast, theme.ink, .25f) : mix(theme.paper, mix(theme.main, theme.paper, .5f), smoothstep(.03f, .1f, icon.light));
        k.dark = mix(k.dark, theme.ink, icon.rimDark * smoothstep(.03f, .1f, icon.light));
      }

      // A plate as dark, or as light, as what it lies on takes a tone that shows.
      const auto lift = [&](SLab c, float amount) {
        const float hidden = 1 - smoothstep(.06f, .16f, std::fabs(c.L - theme.background.L));
        return mix(c, mix(theme.background, theme.ink, theme.background.L < .5f ? .42f : .38f), hidden * amount);
      };
      k.dark  = lift(k.dark, icon.rimDark);
      k.low   = lift(k.low, k.flip ? icon.rimDark * .6f : icon.rimDark);
      k.paper = lift(k.paper, icon.plate);

      k.main = theme.main;
      k.mark = colors[1];
      if (std::fabs(k.mark.L - theme.main.L) < .12f)
        k.mark.L = theme.main.L + (theme.main.L > .7f ? -.1f : .1f);
      k.paperHeight = k.plate > .5f ? -1 : 2;
      return k;
    }

    // Shading stays, but shallow, as on matt paper.
    float shallow(float difference, float spread) {
      const float wide = std::clamp(spread - .09f, 0.f, .13f), most = .085f + .95f * wide;
      return most * std::tanh(difference * (.62f + 2.6f * wide) / most);
    }

    // A color, how much of it covers, and how high its sheet lies.
    struct SSample {
      SLab  color;
      float alpha = 0, height = 0;
    };

    class CDrawing {
    public:
      CDrawing(const SImage& source, const SStudy& icon, const STheme& theme) : m_source(source), m_icon(icon), m_theme(theme), m_tones(tones(icon, theme)) {}

      // The theme's take on one of the icon's colors.
      SSample color(SLab c, float diagonal) const {
        const auto& u = m_icon;
        const auto& k = m_tones;
        const auto& T = m_theme;

        const float chroma = std::hypot(c.a, c.b), hue = std::atan2(c.b, c.a);
        const float w    = colored(c.L, chroma) * (1 - u.mono);
        SLab        role = k.role[0];
        float       L0 = u.lightness[0], spread = u.spread[0], height = 0;

        if (u.hues > 1 && w > 0) {
          float nearest = 9;
          for (int i = 0; i < u.hues; i++)
            nearest = std::min(nearest, hueDistance(hue, u.hue[i]));
          SLab  sum;
          float total = 0, L = 0, s = 0, h = 0;
          for (int i = 0; i < u.hues; i++) {
            const float e = 1 - smoothstep(0, .22f, hueDistance(hue, u.hue[i]) - nearest);
            sum           = sum + k.role[i] * e;
            L += u.lightness[i] * e;
            s += u.spread[i] * e;
            h += (i ? 1.f : 0.f) * e;
            total += e;
          }
          role   = sum * (1 / total);
          L0     = L / total;
          spread = s / total;
          height = h / total;
        }
        if (u.rainbow > 0 && w > 0) {
          role   = mix(role, mix(k.main, k.mark, .5f - .5f * std::cos(hue - u.hue[0])), u.rainbow);
          height = mix(height, 1.7f, u.rainbow);
          L0     = mix(L0, c.L, u.rainbow * .5f);
        }

        const SLab gradient = (T.mainEnd - T.main) * (diagonal * .9f);
        SLab       hued     = role + gradient;
        hued.L += shallow(c.L - L0, spread) * (1 - u.busy) + u.busy * .07f * (smoothstep(.07f, .12f, c.L - L0) - smoothstep(.07f, .12f, L0 - c.L));
        // The same color but far lighter or darker is a detail on it: it goes
        // most of the way to paper or ink.
        {
          const float d = c.L - L0, up = k.plate > .5f ? 0 : .8f * smoothstep(.2f, .36f, d), down = .7f * smoothstep(.24f, .42f, -d);
          hued   = mix(mix(hued, k.paper, up), k.low, down);
          height = mix(height, k.paperHeight, up);
          if (!k.flip)
            height = mix(height, -1, down);
        }

        // Whites, greys and blacks run from ink to paper.
        float       t     = smoothstep(.3f, .62f, c.L);
        const float three = .5f * (smoothstep(.36f, .42f, c.L) + smoothstep(.68f, .74f, c.L));
        t                 = mix(t, three, u.busy);
        // Grey details on a light plate stay apart from it.
        t *= 1 - smoothstep(.2f, .4f, u.plate) * (1 - u.busy) * (.3f * (1 - smoothstep(.72f, .84f, c.L)) + .16f * (1 - smoothstep(.86f, .94f, c.L)));
        SLab  grey       = mix(k.dark, k.paper, t);
        float greyHeight = mix(k.flip ? 2 : -1, k.paperHeight, t);

        // In an icon without color the commonest tone takes the main color.
        if (u.mono > 0) {
          const float up = smoothstep(.09f, .26f, c.L - u.tone), down = smoothstep(.14f, .34f, u.tone - c.L);
          SLab        body = T.main + gradient;
          body.L += shallow(c.L - u.tone, .05f) * .6f;
          grey       = mix(grey, mix(mix(body, k.paper, up), k.low, down), u.mono);
          greyHeight = mix(greyHeight, up * 2 - down, u.mono);
        }

        SSample out = {mix(grey, hued, w), 1, mix(greyHeight, height, w)};
        // A real spot of color on an icon without any others takes the highlight.
        if (u.mono > 0) {
          const float spot = u.mono * smoothstep(.075f, .11f, chroma);
          SLab        mark = k.mark;
          mark.L += shallow(c.L - .6f, .05f) * .6f;
          out.color  = mix(out.color, mark, spot);
          out.height = mix(out.height, 1, spot);
        }
        return out;
      }

      // One clean sample. Pixels between two colors belong to neither, so an
      // edge is colored as its two sides, blended by how far across it we are.
      SSample sample(float x, float y, float diagonal) const {
        const float pixel = 1.f / m_source.size;
        float       a;
        const SLab  c = texel(x, y, a);
        if (a < .004f)
          return {{}, 0, -2};

        const float step = .8f * pixel;
        float       aRight, aLeft, aDown, aUp;
        const SLab  right = texel(x + step, y, aRight), left = texel(x - step, y, aLeft), down = texel(x, y + step, aDown), up = texel(x, y - step, aUp);

        // The way color changes most: the strongest of the three channels, each
        // with its own sign.
        float gx = 0, gy = 0;
        {
          const bool  across = aRight > .05f && aLeft > .05f, along = aDown > .05f && aUp > .05f;
          const SLab  dx = right - left, dy = down - up;
          const float X[3] = {dx.L, dx.a * 1.6f, dx.b * 1.6f}, Y[3] = {dy.L, dy.a * 1.6f, dy.b * 1.6f};
          float       best = 0;
          for (int i = 0; i < 3; i++) {
            const float xx = across ? X[i] : 0, yy = along ? Y[i] : 0, strength = xx * xx + yy * yy;
            if (strength > best) {
              best = strength;
              gx   = xx;
              gy   = yy;
            }
          }
        }
        const float slope = std::hypot(gx, gy);

        // Toward the solid side, to tell an icon's edge from a glow around it.
        const float ax = aRight - aLeft, ay = aDown - aUp, rise = std::hypot(ax, ay);
        float       near = std::max({a, aRight, aLeft, aDown, aUp});
        if (rise > .02f && near < .97f) {
          float b;
          texel(x + ax / rise * 1.8f * pixel, y + ay / rise * 1.8f * pixel, b);
          near = std::max(near, b);
        }
        // An outline pixel takes the color just inside it.
        if (a < .9f && rise > .05f) {
          float      b;
          const SLab inside = texel(x + ax / rise * 1.5f * pixel, y + ay / rise * 1.5f * pixel, b);
          if (b > a + .08f) {
            SSample     out   = color(inside, diagonal);
            const float glass = smoothstep(.5f, .75f, inside.L);
            out.alpha         = std::pow(a, mix(1, .65f, b < .9f ? glass : 0)) * mix(smoothstep(.45f, .85f, near), 1, glass);
            return out;
          }
        }

        SSample out = color(c, diagonal);
        if (slope >= .02f) {
          const float reach = 1.35f * pixel;
          float       aHigh, aLow;
          SLab        high = texel(x + gx / slope * reach, y + gy / slope * reach, aHigh), low = texel(x - gx / slope * reach, y - gy / slope * reach, aLow);
          if (aHigh < .35f)
            high = c;
          if (aLow < .35f)
            low = c;
          const float apart = distance(high, low);
          if (apart >= .03f) {
            const SLab    v = high - low, w = c - low;
            const float   at   = std::clamp((v.L * w.L + v.a * w.a + v.b * w.b) / (apart * apart), 0.f, 1.f);
            const float   off  = distance(c, mix(low, high, at));
            const float   over = smoothstep(.12f, .88f, at);
            const SSample H = color(high, diagonal), L = color(low, diagonal);
            // A line thinner than the reach stays itself.
            const float line = smoothstep(.05f, .11f, off);
            out              = {mix(mix(L.color, H.color, over), out.color, line), 1, mix(mix(L.height, H.height, over), out.height, line)};
          }
        }
        const float glass = smoothstep(.5f, .75f, c.L);
        out.alpha         = std::pow(a, mix(1, .65f, glass)) * mix(smoothstep(.45f, .85f, near), 1, glass);
        return out;
      }

    private:
      // The source between its pixels, blended in linear light by coverage.
      SLab texel(float x, float y, float& alpha) const {
        const auto& table = linearTable();
        const int   n     = m_source.size;
        x                 = x * n - .5f;
        y                 = y * n - .5f;
        const int   X = static_cast<int>(std::floor(x)), Y = static_cast<int>(std::floor(y));
        const float fx = x - X, fy = y - Y;
        float       r = 0, g = 0, b = 0;
        alpha = 0;
        for (int j = 0; j < 2; j++) {
          for (int i = 0; i < 2; i++) {
            const int px = X + i, py = Y + j;
            if (px < 0 || py < 0 || px >= n || py >= n)
              continue;
            const auto* p = &m_source.rgba[4 * (py * n + px)];
            const float w = (i ? fx : 1 - fx) * (j ? fy : 1 - fy) * p[3] / 255.f;
            r += table[p[0]] * w;
            g += table[p[1]] * w;
            b += table[p[2]] * w;
            alpha += w;
          }
        }
        if (alpha < 1e-4f)
          return {};
        return toLab(r / alpha, g / alpha, b / alpha);
      }

      const SImage& m_source;
      const SStudy& m_icon;
      const STheme& m_theme;
      const STones  m_tones;
    };

    SImage halve(const SImage& image) {
      SImage out{image.size / 2, {}};
      out.rgba.resize(4 * out.size * out.size);
      for (int y = 0; y < out.size; y++) {
        for (int x = 0; x < out.size; x++) {
          int v[4] = {};
          for (int j = 0; j < 2; j++) {
            for (int i = 0; i < 2; i++) {
              const auto* p = &image.rgba[4 * ((y * 2 + j) * image.size + x * 2 + i)];
              for (int k = 0; k < 3; k++)
                v[k] += p[k] * p[3];
              v[3] += p[3];
            }
          }
          auto* q = &out.rgba[4 * (y * out.size + x)];
          for (int k = 0; k < 3; k++)
            q[k] = v[3] ? v[k] / v[3] : 0;
          q[3] = v[3] / 4;
        }
      }
      return out;
    }
  }

  std::optional<SLab> parseColor(const std::string& hex) {
    if (hex.size() != 7 || hex[0] != '#' || hex.find_first_not_of("0123456789abcdefABCDEF", 1) != std::string::npos)
      return std::nullopt;
    const auto channel = [&](int at) { return linearTable()[std::stoi(hex.substr(at, 2), nullptr, 16)]; };
    return toLab(channel(1), channel(3), channel(5));
  }

  SStudy study(const SImage& icon) {
    constexpr int BINS = 36;
    struct SPixel {
      SLab  c;
      float alpha, chroma, colored, hue;
    };

    SStudy              u;
    const int           n     = icon.size;
    const auto&         table = linearTable();
    std::vector<SPixel> pixels;
    std::vector<float>  greyRim, hueAbove(n, 0), coloredAbove(n, 0);
    float               bins[BINS] = {}, histogram[20] = {};
    float               total = 0, vivid = 0, x0 = 1, y0 = 1, x1 = 0, y1 = 0;
    float               rim = 0, rimLight = 0, rimDark = 0, smooth = 0, turning = 0;

    const auto alphaAt = [&](int x, int y) { return x < 0 || y < 0 || x >= n || y >= n ? 0 : icon.rgba[4 * (y * n + x) + 3]; };

    for (int y = 0; y < n; y++) {
      for (int x = 0; x < n; x++) {
        const auto* p = &icon.rgba[4 * (y * n + x)];
        if (p[3] < 26)
          continue;
        const SLab  c     = toLab(table[p[0]], table[p[1]], table[p[2]]);
        const float alpha = solid(c.L, p[3] / 255.f);
        if (alpha < .3f)
          continue;

        x0 = std::min(x0, static_cast<float>(x) / n);
        x1 = std::max(x1, static_cast<float>(x + 1) / n);
        y0 = std::min(y0, static_cast<float>(y) / n);
        y1 = std::max(y1, static_cast<float>(y + 1) / n);

        const float chroma = std::hypot(c.a, c.b), w = colored(c.L, chroma);
        float       hue = std::atan2(c.b, c.a);
        if (hue < 0)
          hue += TURN;

        if (alphaAt(x - 3, y) < 60 || alphaAt(x + 3, y) < 60 || alphaAt(x, y - 3) < 60 || alphaAt(x, y + 3) < 60) {
          rim += 1;
          if (w < .5f) {
            rimLight += c.L > .75f;
            rimDark += c.L < .42f;
            greyRim.push_back(c.L);
          }
        }

        // How much of the change from one hue to the next is gradual.
        if (w > .5f) {
          for (const int beside : {x - 1, x}) {
            if (beside < 0 || coloredAbove[beside] <= 0)
              continue;
            const float turn = hueDistance(hue, hueAbove[beside]);
            smooth += turn < .45f ? turn : 0;
            turning += turn;
          }
          hueAbove[x]     = hue;
          coloredAbove[x] = 1;
        } else
          coloredAbove[x] = 0;

        pixels.push_back({c, alpha, chroma, w, hue});
        total += alpha;
        vivid += std::min(chroma, .2f) * alpha * w;
        bins[std::min(BINS - 1, static_cast<int>(hue / TURN * BINS))] += alpha * w * std::min(chroma, .2f);
        histogram[std::clamp(static_cast<int>(c.L * 20), 0, 19)] += alpha;
      }
    }
    if (pixels.empty()) {
      u.extent = 0;
      return u;
    }

    u.centerX = (x0 + x1) / 2;
    u.centerY = (y0 + y1) / 2;
    u.extent  = std::max(x1 - x0, y1 - y0);
    total     = std::max(total, 1e-4f);
    u.mono    = 1 - smoothstep(.0115f, .0135f, vivid / total);

    // Up to four hues, each clear of the ones before it.
    float spreadBins[BINS];
    for (int i = 0; i < BINS; i++)
      spreadBins[i] = bins[i] + .8f * (bins[(i + 1) % BINS] + bins[(i + BINS - 1) % BINS]) + .4f * (bins[(i + 2) % BINS] + bins[(i + BINS - 2) % BINS]);
    float most = 0;
    while (u.hues < 4) {
      int best = -1;
      for (int i = 0; i < BINS; i++) {
        const float hue   = (i + .5f) * TURN / BINS;
        bool        clear = true;
        for (int k = 0; k < u.hues; k++)
          clear &= hueDistance(hue, u.hue[k]) > (u.hues < 2 ? .96f : .8f);
        if (clear && (best < 0 || spreadBins[i] > spreadBins[best]))
          best = i;
      }
      if (best < 0 || spreadBins[best] <= 0)
        break;
      if (!u.hues)
        most = spreadBins[best];
      else if (spreadBins[best] < (u.hues == 1 ? .022f : .13f) * most)
        break;
      u.hue[u.hues++] = (best + .5f) * TURN / BINS;
    }

    // Each hue's own lightness, and how far it ranges.
    float mean[4] = {}, squares[4] = {}, weight[4] = {}, greys = 0, lightGreys = 0, plateGreys = 0, above = 0;
    int   tone = 0;
    float commonest = -1;
    for (int i = 0; i < 20; i++) {
      const float t = histogram[i] + .6f * ((i ? histogram[i - 1] : 0) + (i < 19 ? histogram[i + 1] : 0));
      if (t > commonest) {
        commonest = t;
        tone      = i;
      }
    }
    u.tone = (tone + .5f) / 20;
    for (const auto& p : pixels) {
      above += p.c.L > u.tone + .18f ? p.alpha : 0;
      if (p.colored > .5f && u.hues) {
        int k = 0;
        for (int i = 1; i < u.hues; i++) {
          if (hueDistance(p.hue, u.hue[i]) < hueDistance(p.hue, u.hue[k]))
            k = i;
        }
        mean[k] += p.c.L * p.alpha;
        squares[k] += p.c.L * p.c.L * p.alpha;
        weight[k] += p.alpha;
      } else {
        greys += p.alpha;
        lightGreys += p.c.L > .7f ? p.alpha : 0;
        plateGreys += p.c.L > .75f ? p.alpha : 0;
      }
    }
    for (int k = 0; k < 4; k++) {
      u.lightness[k] = weight[k] ? mean[k] / weight[k] : .5f;
      u.spread[k]    = weight[k] ? std::sqrt(std::max(0.f, squares[k] / weight[k] - u.lightness[k] * u.lightness[k])) : 0;
    }
    u.above = above / total;
    u.light = greys ? lightGreys / greys : 0;

    if (u.mono > .5f)
      rimDark = std::ranges::count_if(greyRim, [&](float L) { return L < std::max(.42f, u.tone - .3f) && L < u.tone - .12f; });
    u.rimDark = rim > 0 ? smoothstep(.15f, .45f, rimDark / rim) : 0;
    u.plate   = std::min(1.f, plateGreys / total * 2) * (rim > 0 ? smoothstep(.2f, .5f, rimLight / rim) : 0);

    // A rainbow: most of the color wheel is there, and one hue runs smoothly
    // into the next.
    float strongest = 0;
    for (int i = 0; i < 12; i++)
      strongest = std::max(strongest, bins[3 * i] + bins[3 * i + 1] + bins[3 * i + 2]);
    int present = 0;
    for (int i = 0; i < 12; i++)
      present += bins[3 * i] + bins[3 * i + 1] + bins[3 * i + 2] > .08f * strongest;
    u.rainbow = smoothstep(8, 11, present) * smoothstep(.45f, .7f, turning > 0 ? smooth / turning : 0);
    u.busy    = smoothstep(.15f, .21f, fineDetail(icon));
    return u;
  }

  SImage draw(const SImage& source, const SStudy& icon, const STheme& theme, int size) {
    SImage out{size, std::vector<uint8_t>(4 * size * size, 0)};
    if (icon.extent <= 0)
      return out;

    const CDrawing DRAWING(source, icon, theme);
    // The shadow is never thinner than a pixel, and a small icon takes more
    // samples a pixel, so none of the source falls between them.
    const float drop    = std::max(.021f, 1.f / size), scale = icon.extent / FILL;
    const int   samples = std::clamp(static_cast<int>(std::ceil(96.f / size)), 2, 4);
    const auto  shadow  = fromLab(theme.shadow);
    const auto  clamped = [](float v) { return std::clamp(v, 0.f, 1.f); };

    for (int y = 0; y < size; y++) {
      for (int x = 0; x < size; x++) {
        float sum[3] = {}, alpha = 0;
        for (int j = 0; j < samples; j++) {
          for (int i = 0; i < samples; i++) {
            const float X = (x + (i + .5f) / samples) / size, Y = (y + (j + .5f) / samples) / size;
            const float sx = icon.centerX + (X - .5f) * scale, sy = icon.centerY + (Y - .5f + drop * .5f) * scale;
            const float diagonal = std::clamp((X + Y) * .75f - .25f, 0.f, 1.f);

            const SSample top = DRAWING.sample(sx, sy, diagonal), over = DRAWING.sample(sx, sy - drop * scale, diagonal);
            if (top.alpha < .004f && over.alpha < .004f)
              continue;
            // A raised piece shades the one below it, unless it is thinner than
            // the shadow it would cast.
            float cast = top.alpha > .004f ? smoothstep(.35f, .95f, over.height - top.height) * over.alpha * (1 - icon.busy) : 0;
            if (cast > .01f) {
              const SSample beyond = DRAWING.sample(sx, sy - 1.9f * drop * scale, diagonal);
              cast *= beyond.alpha > .004f ? smoothstep(.35f, .95f, beyond.height - top.height) : 0;
            }
            const auto  rgb    = fromLab(mix(top.color, theme.shadow, cast * .92f));
            const float behind = over.alpha * (1 - top.alpha);
            for (int k = 0; k < 3; k++)
              sum[k] += clamped(rgb[k]) * top.alpha + clamped(shadow[k]) * behind;
            alpha += top.alpha + behind;
          }
        }
        if (alpha <= 0)
          continue;
        auto* q = &out.rgba[4 * (y * size + x)];
        for (int k = 0; k < 3; k++)
          q[k] = static_cast<uint8_t>(std::lround(255 * toGamma(sum[k] / alpha)));
        q[3] = static_cast<uint8_t>(std::lround(255 * clamped(alpha / (samples * samples))));
      }
    }
    return out;
  }

  SImage match(const SImage& source, const STheme& theme, int size) {
    if (source.size != SOURCE_SIZE || source.rgba.size() != 4u * SOURCE_SIZE * SOURCE_SIZE || size < 1)
      return {};
    const auto icon = study(halve(source));
    return icon.extent > 0 ? draw(source, icon, theme, size) : SImage{};
  }

  std::optional<SWanted> readWanted(const std::string& path) {
    std::ifstream file(path);
    if (!file)
      return std::nullopt;

    SWanted                                             wanted;
    const std::array<std::pair<const char*, SLab*>, 10> roles{{
        {"main", &wanted.theme.main},
        {"main_end", &wanted.theme.mainEnd},
        {"mark", &wanted.theme.mark},
        {"paper", &wanted.theme.paper},
        {"ink", &wanted.theme.ink},
        {"shadow", &wanted.theme.shadow},
        {"orange", &wanted.theme.orange},
        {"red", &wanted.theme.red},
        {"contrast", &wanted.theme.contrast},
        {"background", &wanted.theme.background},
    }};
    std::array<bool, 10>                                found{};

    std::string line;
    while (std::getline(file, line)) {
      if (line.starts_with("skip "))
        wanted.skipped.insert(line.substr(5));
      else if (line.starts_with("drawn "))
        wanted.drawn.insert(line.substr(6));
      else if (line.starts_with("color ")) {
        const auto gap = line.find(' ', 6);
        if (gap == std::string::npos)
          continue;
        const auto role  = line.substr(6, gap - 6);
        const auto color = parseColor(line.substr(gap + 1));
        for (size_t i = 0; color && i < roles.size(); i++) {
          if (role == roles[i].first) {
            *roles[i].second = *color;
            found[i]         = true;
          }
        }
      }
    }

    if (!std::ranges::all_of(found, [](bool it) { return it; }))
      return std::nullopt;
    return wanted;
  }
}
