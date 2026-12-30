#pragma once

#include <chrono>
#include <deque>
#include <optional>
#include <string>

// What the pointer's path means: whether it is being shaken, and how an effect
// leans the cursor for it, and which way a resize arrow points. Knows nothing of
// Hyprland.
namespace Perk {
  using Clock = std::chrono::steady_clock;

  struct Point {
    double x = 0, y = 0;
  };

  struct Sample {
    Clock::time_point at;
    Point pos;
  };

  class Shake {
  public:
    // Takes the pointer's place, and says whether it is being shaken. `needed`
    // is how many times over the pointer crosses its own ground.
    bool add(Clock::time_point now, Point pos, double needed);
    void reset();

  private:
    std::deque<Sample> m_samples;
  };

  enum class Effect { None, Tilt, Rotate, Stretch };

  Effect effectNamed(const std::string &name);

  // How the cursor is drawn: turned about its hotspot, then stretched along
  // the direction `along`. Angles are clockwise, in radians.
  struct Pose {
    double turn = 0;
    double along = 0;
    double longer = 1, thinner = 1;

    bool upright() const;
    bool near(const Pose &other) const;
  };

  class Lean {
  public:
    Pose add(Clock::time_point now, Point pos, Effect effect);
    // Whether the pose stays as it is until the pointer moves again.
    bool settled() const;
    void reset();

  private:
    std::deque<Sample> m_samples;
    Point m_stick;
    bool m_held = false;
  };

  struct Area {
    double x = 0, y = 0, width = 0, height = 0;
  };

  // The way a one-ended resize arrow of this name points, clockwise from up in
  // radians, or nothing for any other shape.
  std::optional<double> headingOf(const std::string &shape);

  // The way out of `area` from a place on its edge: straight out along a side, and
  // round a corner square to its curve. That is Hyprland's: `radius` long, a circle
  // at a `power` of 2 and squarer above. Past a sharp corner, with no radius, it
  // sweeps from the one side to the other. Nothing for a place further in.
  std::optional<double> headingAt(Point pos, const Area &area, double radius, double power);

  // How far `a` is clockwise of `b`, the short way round.
  double between(double a, double b);

  // Brings the arrow to where it should point without a jerk, wherever it was
  // and however fast it was turning.
  class Turning {
  public:
    double add(Clock::time_point now, double to);
    // Has it stand somewhere to begin from.
    void start(Clock::time_point now, double heading);
    double at() const { return m_heading; }
    bool settled() const;
    void reset();

  private:
    std::optional<Clock::time_point> m_at;
    double m_heading = 0, m_speed = 0, m_to = 0;
  };
}
