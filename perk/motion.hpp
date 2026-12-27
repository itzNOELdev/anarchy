#pragma once

#include <chrono>
#include <deque>
#include <string>

// What the pointer's path means: whether it is being shaken, and how an effect
// leans the cursor for it. Knows nothing of Hyprland.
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
}
