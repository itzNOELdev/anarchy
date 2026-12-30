#pragma once

#include "picture.hpp"

#include <memory>
#include <optional>
#include <string>
#include <vector>

namespace Perk {
  // One of the theme's shapes as something another can be turned into: how far
  // each place is from its outline and from the fill inside it, and the color of
  // the fill nearest to it. Places are measured from the middle of the shape,
  // which is drawn standing up.
  struct Form {
    // Units of the theme's drawings, 24 to a cursor, from the middle to a side.
    static constexpr double HALF = 19;
    static constexpr int FINE = 3;
    static constexpr int SIDE = 2 * int(HALF) * FINE;
    enum Field { Outline, Fill, Red, Green, Blue, FIELDS };

    std::vector<float> cells; // FIELDS of SIDE x SIDE
    float tip[2]{};           // the hotspot
    float edge[3]{};          // the color of the outline
  };

  // How a shape stands on screen: which drawing it is, and how far that is turned,
  // clockwise in radians.
  struct Stance {
    std::string drawing;
    double turn = 0;
    // Looks the same upside down.
    bool even = false;
  };

  // The theme's own name for a shape, which apps know under many.
  std::string named(const std::string &shape);

  Stance stanceOf(const std::string &shape);

  // The cursor on its way from one shape to another. It keeps what it looks like
  // now, not where it came from, so it can be sent elsewhere at any time, back
  // included, and goes on from there.
  class Melt {
  public:
    bool active() const { return !!m_to; }
    // False when the theme's drawing can't be read.
    bool start(const std::string &drawing);
    bool send(const std::string &drawing);
    void step(double seconds);
    bool settled() const;
    void reset();

    // As it looks now, turned about its hotspot.
    Picture draw(double turn) const;

  private:
    std::shared_ptr<const Form> m_to;
    // Two in a row make it set off as gently as it arrives.
    Form m_ahead, m_now;
    double m_since = 0;
    float m_soft = 0; // how much it is neither the one nor the other
  };
}
