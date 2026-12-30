#pragma once

#include "melt.hpp"
#include "motion.hpp"
#include "picture.hpp"

#include <hyprland/src/config/values/types/BoolValue.hpp>
#include <hyprland/src/config/values/types/FloatValue.hpp>
#include <hyprland/src/config/values/types/StringValue.hpp>
#include <hyprland/src/helpers/signal/Signal.hpp>

namespace Perk {
  // Shows the cursor bigger while the mouse is shaken, or leaning as it moves,
  // turns a resize arrow the way the edge under it goes, and melts one shape into
  // the next.
  // It puts its own picture of the cursor up through Hyprland's own calls and
  // the real one back after, so while neither is happening Hyprland draws the
  // cursor exactly as it would without a plugin.
  class Cursor {
  public:
    explicit Cursor(HANDLE plugin);
    ~Cursor();

    // Grows the cursor as a shake would, to show the size.
    void preview();

  private:
    // The cursor the app or Hyprland set, which is the one to put back.
    struct Real {
      bool isSurface = false;
      WP<Desktop::View::CWLSurface> surface;
      SP<Aquamarine::IBuffer> buffer;
      Vector2D hotspot; // logical
      double scale = 1;
      Vector2D size; // pixels
    };

    void onMove();
    void onChanged();
    void onTimer();

    // Each answers when the timer is next needed, or nothing.
    std::optional<Time::steady_dur> grow(Clock::time_point now);
    std::optional<Time::steady_dur> lean(Clock::time_point now);
    std::optional<Time::steady_dur> turn(Clock::time_point now, double to);
    std::optional<Time::steady_dur> melt(Clock::time_point now);

    // Where the resize arrow that is up should point, or nothing for any other
    // cursor.
    std::optional<double> heading() const;
    // Whether the edge under the pointer is one no drag can move.
    bool fixed() const;
    Stance stance(const std::string &shape, bool fixed) const;
    // The same way, or the opposite when that looks the same and is nearer.
    double nearer(double to) const;
    // What the theme calls the real cursor, or nothing when it isn't the theme's.
    std::string shapeNow() const;
    // Sends the cursor on from the shape it had. False when it can only be swapped.
    bool changeTo(std::string shape);

    bool paused() const;
    bool take();
    void putBack();
    void show(const Picture &picture, double zoom);
    bool showLeaning(const Pose &pose);
    void loadLarge();
    void lock();
    void unlock();
    std::vector<uint8_t> *surfacePixels() const;
    Time::steady_dur frame() const;

    SP<Config::Values::CBoolValue> m_shakeOn, m_fluid, m_melts;
    SP<Config::Values::CFloatValue> m_size, m_needed;
    SP<Config::Values::CStringValue> m_effectName;
    Effect m_effect = Effect::None;

    Shake m_shake;
    Lean m_lean;
    Pose m_pose;
    Turning m_turning;
    std::optional<double> m_heading; // as it is on screen
    Melt m_melt;
    std::string m_shape;
    bool m_fixed = false;
    Clock::time_point m_melted;
    Clock::time_point m_sampled;

    Real m_real;
    // Ours is on screen in place of the real one.
    bool m_shown = false;
    // Set around our own calls, so the change they announce isn't taken for the
    // app's.
    bool m_ours = false;

    bool m_enlarging = false;
    Picture m_large;
    double m_zoom = 1, m_from = 1, m_to = 1;
    Clock::time_point m_started, m_until;
    std::chrono::milliseconds m_over{0};
    std::vector<PHLMONITORREF> m_locked;

    SP<CEventLoopTimer> m_timer;
    CHyprSignalListener m_moveListener, m_changeListener, m_commitListener;
  };
}
