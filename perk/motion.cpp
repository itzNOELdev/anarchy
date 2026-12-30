#include "motion.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <numbers>
#include <string_view>

using namespace std::chrono_literals;

namespace {
  constexpr auto SHAKE_WINDOW = 600ms;
  constexpr auto LEAN_WINDOW = 100ms;
  // Logical pixels. A shake smaller than this is a hand resting on the mouse.
  constexpr double SHAKE_GROUND = 100;
  // A turn counts once the pointer has come this far back.
  constexpr double SHAKE_TURN = 12;
  constexpr int SHAKE_TURNS = 3;
  // Pixels per millisecond no hand reaches: the pointer was put there.
  constexpr double WARP_SPEED = 25;

  double distance(Perk::Point a, Perk::Point b) { return std::hypot(a.x - b.x, a.y - b.y); }

  bool warped(const std::deque<Perk::Sample> &samples, Perk::Clock::time_point now, Perk::Point pos) {
    if (samples.empty())
      return false;
    const double ms = std::chrono::duration<double, std::milli>(now - samples.back().at).count();
    return distance(samples.back().pos, pos) / std::max(ms, 8.0) > WARP_SPEED;
  }

  // Counts changes of direction along one axis, leaving out the jitter.
  struct Turns {
    double from = 0, extreme = 0;
    int way = 0, count = 0;

    explicit Turns(double start) : from(start), extreme(start) {}

    void add(double v) {
      if (way == 0) {
        if (std::abs(v - from) >= SHAKE_TURN) {
          way = v > from ? 1 : -1;
          extreme = v;
        }
      } else if ((v - extreme) * way >= 0)
        extreme = v;
      else if (std::abs(v - extreme) >= SHAKE_TURN) {
        way = -way;
        extreme = v;
        ++count;
      }
    }
  };

  // Rises quickly and levels off at 1, where `value` reaches `full`.
  double eased(double value, double full) {
    const double x = std::min(std::abs(value) / full, 1.0);
    return std::copysign(1 - (1 - x) * (1 - x), value);
  }
}

namespace Perk {
  bool Shake::add(Clock::time_point now, Point pos, double needed) {
    if (warped(m_samples, now, pos))
      m_samples.clear();
    m_samples.push_back({now, pos});
    while (now - m_samples.front().at > SHAKE_WINDOW)
      m_samples.pop_front();

    double path = 0;
    Point low = pos, high = pos;
    Turns across(m_samples.front().pos.x), down(m_samples.front().pos.y);
    for (size_t i = 0; i < m_samples.size(); ++i) {
      const auto &p = m_samples[i].pos;
      if (i > 0)
        path += distance(p, m_samples[i - 1].pos);
      low = {std::min(low.x, p.x), std::min(low.y, p.y)};
      high = {std::max(high.x, p.x), std::max(high.y, p.y)};
      across.add(p.x);
      down.add(p.y);
    }

    const double ground = distance(low, high);
    return ground >= SHAKE_GROUND && path >= needed * ground && std::max(across.count, down.count) >= SHAKE_TURNS;
  }

  void Shake::reset() { m_samples.clear(); }

  Effect effectNamed(const std::string &name) {
    if (name == "tilt")
      return Effect::Tilt;
    if (name == "rotate")
      return Effect::Rotate;
    if (name == "stretch")
      return Effect::Stretch;
    return Effect::None;
  }

  bool Pose::upright() const { return near(Pose{}); }

  bool Pose::near(const Pose &other) const {
    const auto turned = std::remainder(turn - other.turn, 2 * std::numbers::pi);
    const bool plain = std::max(std::abs(longer - 1), std::abs(other.longer - 1)) < 0.01;
    return std::abs(turned) < 0.01 && std::abs(longer - other.longer) < 0.01 && std::abs(thinner - other.thinner) < 0.01 &&
           (plain || std::abs(std::remainder(along - other.along, std::numbers::pi)) < 0.02);
  }

  Pose Lean::add(Clock::time_point now, Point pos, Effect effect) {
    if (warped(m_samples, now, pos))
      reset();
    m_samples.push_back({now, pos});
    // One sample from before the window stays, so the speed is measured over
    // the whole of it.
    while (m_samples.size() > 2 && now - m_samples[1].at >= LEAN_WINDOW)
      m_samples.pop_front();

    Pose pose;
    if (effect == Effect::Rotate) {
      // A stick held at the pointer, its far end dragged along behind.
      constexpr double LENGTH = 20;
      if (!m_held)
        m_stick = {pos.x, pos.y + LENGTH};
      m_held = true;
      const double x = m_stick.x - pos.x, y = m_stick.y - pos.y, length = std::hypot(x, y);
      if (length > 0) {
        m_stick = {pos.x + x / length * LENGTH, pos.y + y / length * LENGTH};
        pose.turn = std::atan2(-x, y);
      }
      return pose;
    }

    const auto &first = m_samples.front();
    const double seconds = std::max(std::chrono::duration<double>(now - first.at), std::chrono::duration<double>(LEAN_WINDOW)).count();
    const double x = (pos.x - first.pos.x) / seconds, y = (pos.y - first.pos.y) / seconds;
    if (effect == Effect::Tilt)
      pose.turn = eased(x, 5000) * std::numbers::pi / 3;
    else if (effect == Effect::Stretch) {
      const double much = eased(std::hypot(x, y), 3000);
      pose.along = std::atan2(y, x);
      pose.longer = 1 + much;
      pose.thinner = 1 - much / 2;
    }
    return pose;
  }

  bool Lean::settled() const {
    return m_samples.size() < 2 || std::ranges::all_of(m_samples, [&](const auto &s) { return distance(s.pos, m_samples.back().pos) == 0; });
  }

  void Lean::reset() {
    m_samples.clear();
    m_held = false;
  }

  std::optional<double> headingOf(const std::string &shape) {
    // The names apps use, and the X11 ones Hyprland does.
    constexpr std::array<std::array<std::string_view, 2>, 8> NAMES{{
        {"n-resize", "top_side"}, {"ne-resize", "top_right_corner"}, {"e-resize", "right_side"}, {"se-resize", "bottom_right_corner"},
        {"s-resize", "bottom_side"}, {"sw-resize", "bottom_left_corner"}, {"w-resize", "left_side"}, {"nw-resize", "top_left_corner"},
    }};
    for (size_t i = 0; i < NAMES.size(); ++i)
      if (std::ranges::contains(NAMES[i], shape))
        return i * std::numbers::pi / 4;
    return std::nullopt;
  }

  std::optional<double> headingAt(Point pos, const Area &area, double radius, double power) {
    // From the nearest place on the lines the corners' curves have their middles on.
    const double inX = std::min(radius, area.width / 2), inY = std::min(radius, area.height / 2);
    const double x = pos.x - std::clamp(pos.x, area.x + inX, area.x + area.width - inX);
    const double y = pos.y - std::clamp(pos.y, area.y + inY, area.y + area.height - inY);
    if (x == 0 && y == 0)
      return std::nullopt;
    if (x == 0 || y == 0)
      return std::atan2(x, -y);
    // The curve is |x|^p + |y|^p = r^p. Where it faces `way`, the pointer lies to
    // one side of the line straight out from there, until `way` is right.
    const double p = std::max(power, 1.1), across = std::abs(x), up = std::abs(y);
    double low = 0, high = std::numbers::pi / 2;
    for (int i = 0; i < 16; ++i) {
      const double way = (low + high) / 2, s = std::sin(way), c = std::cos(way);
      const double size = std::min({radius, inX, inY}) / std::pow(std::pow(s, p / (p - 1)) + std::pow(c, p / (p - 1)), 1 / p);
      const double curveX = size * std::pow(s, 1 / (p - 1)), curveY = size * std::pow(c, 1 / (p - 1));
      ((across - curveX) * c > (up - curveY) * s ? low : high) = way;
    }
    return std::atan2(std::copysign(std::sin(low), x), std::copysign(std::cos(low), -y));
  }

  double between(double a, double b) { return std::remainder(a - b, 2 * std::numbers::pi); }

  double Turning::add(Clock::time_point now, double to) {
    // A spring that never overshoots: most of a turn takes a twentieth of a second.
    constexpr double STIFF = 65;
    if (!m_at) {
      m_heading = to;
      m_speed = 0;
    } else {
      const double seconds = std::min(std::chrono::duration<double>(now - *m_at).count(), 0.05);
      const double off = between(m_heading, to), gone = (m_speed + STIFF * off) * seconds, left = std::exp(-STIFF * seconds);
      m_speed = (m_speed - STIFF * gone) * left;
      m_heading = to + (off + gone) * left;
    }
    m_at = now;
    m_to = to;
    return m_heading;
  }

  void Turning::start(Clock::time_point now, double heading) {
    reset();
    add(now, heading);
  }

  bool Turning::settled() const { return std::abs(between(m_heading, m_to)) < 0.003 && std::abs(m_speed) < 0.03; }

  void Turning::reset() { m_at.reset(); }
}
