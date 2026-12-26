#pragma once

#include <array>
#include <cstdint>
#include <optional>
#include <string>
#include <unordered_set>
#include <vector>

// Draws an app's own icon in the theme's colors, as a Papercraft drawing would
// have them: a few flat tones, a light paper, a hard shadow. The launcher and
// the dock do the same on the GPU, so this is kept in step with
// anarchy/shell/services/IconMatch.js (study and tones) and
// anarchy/shell/Ui/shaders/match-icon.frag (color and sample). The
// icon-match test holds the two against each other.
namespace IconMatch {
  // A color as OKLab has it: lightness, then two axes of hue.
  struct SLab {
    float L = 0, a = 0, b = 0;
  };

  // The icon roles anarchy-theme-icon-palette derives from a theme.
  struct STheme {
    SLab main, mainEnd, mark, paper, ink, shadow, orange, red, contrast, background;
  };

  // Straight (not premultiplied) RGBA, square.
  struct SImage {
    int                  size = 0;
    std::vector<uint8_t> rgba;
  };

  // The side an icon is studied at, and the side it is drawn from.
  constexpr int STUDY_SIZE  = 64;
  constexpr int SOURCE_SIZE = 128;

  // "#rrggbb".
  std::optional<SLab> parseColor(const std::string& hex);

  // What an icon is made of, whatever the theme.
  struct SStudy {
    int                  hues = 0;
    std::array<float, 4> hue{}, lightness{}, spread{};
    float                mono = 0, tone = 0, light = 0, plate = 0, busy = 0, rimDark = 0, rainbow = 0, above = 0;
    float                centerX = 0.5f, centerY = 0.5f, extent = 1;
  };

  SStudy study(const SImage& icon);

  // The icon at `size` pixels a side.
  SImage draw(const SImage& source, const SStudy& icon, const STheme& theme, int size);

  // Both, from a source of SOURCE_SIZE. Empty when the icon has nothing in it.
  SImage match(const SImage& source, const STheme& theme, int size);

  // What anarchy-icons-match says to draw: the theme's colors, the icons the
  // set in use draws itself, and the apps the user left alone.
  struct SWanted {
    STheme                          theme;
    std::unordered_set<std::string> drawn, skipped;
  };

  // Nothing when nothing is to be matched, or when a color is missing.
  std::optional<SWanted> readWanted(const std::string& path);
}
