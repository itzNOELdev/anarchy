#pragma once

#include "hyprland.hpp"
#include "motion.hpp"

namespace Perk {
  // A cursor's picture, premultiplied ARGB, on the CPU.
  struct Picture {
    SP<Pointer::Cursor::CCursorBuffer> buffer;
    Vector2D hotspot; // pixels
    // Pixels to one unit of the cursor's normal size on screen: the scale the
    // picture is shown at for the cursor to look as big as it always does.
    double scale = 1;

    explicit operator bool() const { return !!buffer; }
  };

  std::string themeName();

  // What the theme calls the shape it draws for this name.
  std::string themesName(const std::string &shape);

  // The theme's own `shape` for showing at `zoom` times its size on the
  // sharpest monitor: drawn from its SVG when it has one, or its largest
  // picture up to that size.
  Picture themed(const std::string &shape, double zoom);

  // The theme's shape an app's own cursor picture is a copy of, or nothing.
  std::string shapeOf(const std::vector<uint8_t> &pixels, const Vector2D &size);

  // The theme's resize arrow pointing any way, clockwise from up in radians, or
  // the one for an edge that can't be moved. For a theme whose arrows are one
  // drawing, as Kite's are.
  Picture arrow(double heading, bool fixed);

  // What the theme calls the arrow for an edge that can't be moved: its resize
  // arrow if it has no other.
  std::string fixedEdge();

  // `pixels` (`size`, tightly packed, hotspot in pixels) drawn in `pose`.
  Picture posed(const uint8_t *pixels, int stride, const Vector2D &size, const Vector2D &hotspot, double scale, const Pose &pose);
}
