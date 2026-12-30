#include "melt.hpp"

#include <drm_fourcc.h>

#include <algorithm>
#include <cmath>
#include <limits>
#include <map>
#include <numbers>

namespace {
  using Perk::Form;

  // How quickly a shape gives way: most of it in a tenth of a second.
  constexpr double PACE = 38;
  // Drawn this much finer than the cells while the distances are measured.
  constexpr int FINER = 2;
  // How wide an outline is, in units.
  constexpr float RIM = 1.3;
  constexpr int WIDE = Form::SIDE * FINER;

  // For every place the nearest one in `in`, as Felzenszwalb and Huttenlocher do
  // it: along each column, then along each row. -1 when there is none.
  std::vector<int> nearest(const std::vector<char> &in) {
    constexpr double FAR = 1e12;
    std::vector<int> found(WIDE * WIDE, -1), row(WIDE);
    std::vector<double> off(WIDE * WIDE, FAR);
    for (int x = 0; x < WIDE; ++x) {
      for (int y = 0, last = -1; y < WIDE; ++y) {
        if (in[y * WIDE + x])
          last = y;
        if (last >= 0) {
          found[y * WIDE + x] = last * WIDE + x;
          off[y * WIDE + x] = double(y - last) * (y - last);
        }
      }
      for (int y = WIDE - 1, last = -1; y >= 0; --y) {
        if (in[y * WIDE + x])
          last = y;
        if (last >= 0 && double(last - y) * (last - y) < off[y * WIDE + x]) {
          found[y * WIDE + x] = last * WIDE + x;
          off[y * WIDE + x] = double(last - y) * (last - y);
        }
      }
    }
    std::vector<int> at(WIDE);
    std::vector<double> until(WIDE + 1);
    for (int y = 0; y < WIDE; ++y) {
      const auto *f = &off[y * WIDE];
      int k = -1;
      for (int q = 0; q < WIDE; ++q) {
        if (f[q] >= FAR)
          continue;
        double from = -std::numeric_limits<double>::infinity();
        while (k >= 0) {
          from = ((f[q] + double(q) * q) - (f[at[k]] + double(at[k]) * at[k])) / (2.0 * (q - at[k]));
          if (from > until[k])
            break;
          --k;
        }
        if (k < 0)
          from = -std::numeric_limits<double>::infinity();
        at[++k] = q;
        until[k] = from;
      }
      if (k < 0)
        continue;
      for (int x = 0, i = 0; x < WIDE; ++x) {
        while (i < k && until[i + 1] < x)
          ++i;
        row[x] = found[y * WIDE + at[i]];
      }
      std::copy(row.begin(), row.end(), &found[y * WIDE]);
    }
    return found;
  }

  // How far outside `in` every cell is, negative inside, in units.
  std::vector<float> distances(const std::vector<char> &in) {
    std::vector<char> out(in.size());
    std::ranges::transform(in, out.begin(), [](char c) { return !c; });
    const auto inside = nearest(in), outside = nearest(out);
    std::vector<float> cells(Form::SIDE * Form::SIDE);
    for (int cy = 0; cy < Form::SIDE; ++cy)
      for (int cx = 0; cx < Form::SIDE; ++cx) {
        const int x = cx * FINER, y = cy * FINER, i = y * WIDE + x;
        const auto to = [&](int j) { return j < 0 ? double(WIDE) : std::hypot(j % WIDE - x, j / WIDE - y); };
        cells[cy * Form::SIDE + cx] = (in[i] ? 0.5 - to(outside[i]) : to(inside[i]) - 0.5) / (FINER * Form::FINE);
      }
    return cells;
  }

  struct Pixels {
    int width, height, stride;
    std::vector<uint8_t> data;

    const uint8_t *at(int x, int y) const { return &data[y * stride + 4 * x]; }
  };

  std::optional<Pixels> pixelsOf(const Perk::Picture &picture) {
    if (!picture)
      return std::nullopt;
    const auto [data, format, bytes] = picture.buffer->beginDataPtr(0);
    const int stride = picture.buffer->shm().stride, width = picture.buffer->size.x, height = picture.buffer->size.y;
    std::optional<Pixels> pixels;
    if (data && format == DRM_FORMAT_ARGB8888)
      pixels = Pixels{width, height, stride, {data, data + size_t(stride) * height}};
    picture.buffer->endDataPtr();
    return pixels;
  }

  struct Drawing {
    Pixels pixels;
    double unit; // pixels to one
    double tip[2], middle[2];
  };

  std::optional<Drawing> drawingOf(const std::string &shape) {
    // Eight pixels to a unit, whatever the size in use.
    const auto &cursors = Pointer::Cursor::mgr();
    const double size = cursors->m_size > 0 ? cursors->m_size : 24, scale = cursors->m_cursorScale > 0 ? cursors->m_cursorScale : 1;
    const auto picture = Perk::themed(shape, 24 * 8 / (size * scale));
    auto pixels = pixelsOf(picture);
    if (!pixels)
      return std::nullopt;
    Drawing drawing{std::move(*pixels), picture.scale * size / 24, {picture.hotspot.x, picture.hotspot.y}, {}};
    double sum = 0, x = 0, y = 0;
    for (int j = 0; j < drawing.pixels.height; ++j)
      for (int i = 0; i < drawing.pixels.width; ++i) {
        const double alpha = drawing.pixels.at(i, j)[3];
        sum += alpha;
        x += alpha * i;
        y += alpha * j;
      }
    if (sum == 0)
      return std::nullopt;
    drawing.middle[0] = x / sum;
    drawing.middle[1] = y / sum;
    return drawing;
  }

  // The way the theme's arrow points, from its middle to its tip.
  double arrowsWay() {
    const auto drawing = drawingOf("default");
    return drawing ? std::atan2(drawing->tip[0] - drawing->middle[0], drawing->middle[1] - drawing->tip[1]) : 0;
  }

  std::shared_ptr<const Form> formed(const std::string &shape, double upright) {
    const auto drawing = drawingOf(shape);
    if (!drawing)
      return nullptr;
    const auto &pixels = drawing->pixels;
    const double s = std::sin(upright), c = std::cos(upright), unit = drawing->unit / (FINER * Form::FINE);

    std::vector<std::array<uint8_t, 4>> seen(WIDE * WIDE);
    std::vector<char> outline(WIDE * WIDE), fill(WIDE * WIDE);
    for (int j = 0; j < WIDE; ++j)
      for (int i = 0; i < WIDE; ++i) {
        const double u = (i - WIDE / 2) * unit, v = (j - WIDE / 2) * unit;
        const int x = std::lround(drawing->middle[0] + u * c - v * s), y = std::lround(drawing->middle[1] + u * s + v * c);
        if (x >= 0 && y >= 0 && x < pixels.width && y < pixels.height)
          std::copy_n(pixels.at(x, y), 4, seen[j * WIDE + i].begin());
        outline[j * WIDE + i] = seen[j * WIDE + i][3] >= 128;
      }

    auto form = std::make_shared<Form>();
    const auto around = distances(outline);

    // The outline is the color a little way in from the rim.
    double rim[3]{}, count = 0;
    for (int j = 0; j < Form::SIDE; ++j)
      for (int i = 0; i < Form::SIDE; ++i)
        if (const auto d = around[j * Form::SIDE + i]; d < -0.35 && d > -0.75) {
          const auto &pixel = seen[j * FINER * WIDE + i * FINER];
          for (int k = 0; k < 3; ++k)
            rim[k] += pixel[k];
          ++count;
        }
    if (count == 0)
      return nullptr;
    for (auto &value : rim)
      value /= count;

    const auto off = [&](const std::array<uint8_t, 4> &p) { return std::hypot(p[0] - rim[0], p[1] - rim[1], p[2] - rim[2]); };
    double most = 1;
    for (size_t i = 0; i < seen.size(); ++i)
      if (seen[i][3] == 255)
        most = std::max(most, off(seen[i]));
    for (size_t i = 0; i < seen.size(); ++i)
      fill[i] = seen[i][3] == 255 && off(seen[i]) > most * 0.3;
    // Colors are taken from where no outline is mixed in.
    std::vector<char> pure(fill.size());
    for (int j = 2; j < WIDE - 2; ++j)
      for (int i = 2; i < WIDE - 2; ++i)
        pure[j * WIDE + i] = fill[j * WIDE + i] && fill[j * WIDE + i - 2] && fill[j * WIDE + i + 2] && fill[(j - 2) * WIDE + i] && fill[(j + 2) * WIDE + i];
    const auto source = nearest(pure);

    constexpr size_t CELLS = Form::SIDE * Form::SIDE;
    form->cells.resize(Form::FIELDS * CELLS);
    std::ranges::copy(around, form->cells.begin());
    std::ranges::copy(distances(fill), form->cells.begin() + CELLS);
    for (int j = 0; j < Form::SIDE; ++j)
      for (int i = 0; i < Form::SIDE; ++i) {
        const int from = source[j * FINER * WIDE + i * FINER];
        for (int k = 0; k < 3; ++k)
          form->cells[(Form::Red + k) * CELLS + j * Form::SIDE + i] = from < 0 ? rim[2 - k] : seen[from][2 - k];
      }
    const double x = (drawing->tip[0] - drawing->middle[0]) / drawing->unit, y = (drawing->tip[1] - drawing->middle[1]) / drawing->unit;
    form->tip[0] = x * c + y * s;
    form->tip[1] = y * c - x * s;
    for (int k = 0; k < 3; ++k)
      form->edge[k] = rim[2 - k];
    return form;
  }

  // What is read from the theme, kept for as long as it is in use.
  struct Theme {
    std::string name;
    double arrow = 0;
    std::map<std::string, std::string> names;
    std::map<std::string, std::shared_ptr<const Form>> forms;
  };

  Theme &theme() {
    static Theme theme;
    if (const auto name = Perk::themeName(); name != theme.name) {
      theme = {.name = name};
      theme.arrow = arrowsWay();
    }
    return theme;
  }

  // The arrow, and those with something at its side.
  bool isArrow(const std::string &shape) {
    constexpr std::array<std::string_view, 7> ARROWS{"default", "progress", "copy", "alias", "context-menu", "help", "no-drop"};
    return std::ranges::contains(ARROWS, shape);
  }

  std::shared_ptr<const Form> formOf(const std::string &drawing) {
    auto &known = theme();
    if (const auto found = known.forms.find(drawing); found != known.forms.end())
      return found->second;
    return known.forms[drawing] = formed(drawing, isArrow(drawing) ? known.arrow : 0);
  }

  void approach(Form &from, const Form &to, float by) {
    for (size_t i = 0; i < from.cells.size(); ++i)
      from.cells[i] += (to.cells[i] - from.cells[i]) * by;
    for (int k = 0; k < 2; ++k)
      from.tip[k] += (to.tip[k] - from.tip[k]) * by;
    for (int k = 0; k < 3; ++k)
      from.edge[k] += (to.edge[k] - from.edge[k]) * by;
  }
}

namespace Perk {
  std::string named(const std::string &shape) {
    auto &names = theme().names;
    if (const auto found = names.find(shape); found != names.end())
      return found->second;
    return names[shape] = themesName(shape);
  }

  Stance stanceOf(const std::string &shape) {
    constexpr double EIGHTH = std::numbers::pi / 4;
    if (const auto heading = headingOf(shape))
      return {"n-resize", *heading, true};
    for (const auto &[name, turn] : {std::pair{"ns-resize", 0}, std::pair{"nesw-resize", 1}, std::pair{"ew-resize", 2}, std::pair{"nwse-resize", 3}})
      if (shape == name)
        return {"n-resize", turn * EIGHTH, true};
    for (const auto &[name, turn] : {std::pair{"col-resize", 0}, std::pair{"row-resize", 2}})
      if (shape == name)
        return {"col-resize", turn * EIGHTH, true};
    return {shape, isArrow(shape) ? theme().arrow : 0};
  }

  bool Melt::start(const std::string &drawing) {
    const auto form = formOf(drawing);
    if (!form)
      return false;
    m_ahead = m_now = *form;
    m_to = form;
    m_since = std::numeric_limits<double>::infinity();
    m_soft = 0;
    return true;
  }

  bool Melt::send(const std::string &drawing) {
    const auto form = formOf(drawing);
    if (!form)
      return false;
    if (form != m_to)
      m_since = 0;
    m_to = form;
    return true;
  }

  void Melt::step(double seconds) {
    const float by = 1 - std::exp(-PACE * std::min(seconds, 0.05));
    approach(m_ahead, *m_to, by);
    approach(m_now, m_ahead, by);
    m_since += seconds;

    // Nothing at either end, and the most halfway.
    constexpr size_t CELLS = Form::SIDE * Form::SIDE;
    float apart = 0;
    for (size_t i = 0; i < CELLS; ++i)
      apart += std::abs(m_ahead.cells[i] - m_now.cells[i]);
    m_soft = std::min(apart / CELLS * 4, 1.F);
  }

  // Less than a fiftieth of the way is left.
  bool Melt::settled() const { return m_since * PACE > 5.8; }

  void Melt::reset() { m_to.reset(); }

  Picture Melt::draw(double turn) const {
    const auto &cursors = Pointer::Cursor::mgr();
    const double scale = cursors->m_cursorScale > 0 ? cursors->m_cursorScale : 1;
    const double unit = (cursors->m_size > 0 ? cursors->m_size : 24) / 24.0 * scale; // pixels to one
    const int middle = std::ceil((Form::HALF + std::hypot(m_now.tip[0], m_now.tip[1])) * unit) + 1, side = 2 * middle;
    std::vector<uint32_t> pixels(side * side);
    const double s = std::sin(turn), c = std::cos(turn);
    constexpr size_t CELLS = Form::SIDE * Form::SIDE;
    for (int y = 0; y < side; ++y)
      for (int x = 0; x < side; ++x) {
        const double u = (x + 0.5 - middle) / unit, v = (y + 0.5 - middle) / unit;
        const double i = (u * c + v * s + m_now.tip[0] + Form::HALF) * Form::FINE, j = (v * c - u * s + m_now.tip[1] + Form::HALF) * Form::FINE;
        if (i < 0 || j < 0 || i >= Form::SIDE - 1 || j >= Form::SIDE - 1)
          continue;
        const int left = i, top = j;
        const float a = i - left, b = j - top;
        const auto at = [&](int field) {
          const float *cell = &m_now.cells[field * CELLS + top * Form::SIDE + left];
          return std::lerp(std::lerp(cell[0], cell[1], a), std::lerp(cell[Form::SIDE], cell[Form::SIDE + 1], a), b);
        };
        const float shown = std::clamp(0.5 - at(Form::Outline) * unit, 0.0, 1.0);
        if (shown == 0)
          continue;
        // Two fills that hardly meet leave nothing but outline between them, so on
        // the way everything within the outline is filled.
        const float inside = at(Form::Fill);
        const float filled = std::clamp(0.5 - std::lerp(inside, std::min(inside, at(Form::Outline) + RIM), m_soft) * unit, 0.0, 1.0);
        uint32_t pixel = uint32_t(std::lround(shown * 255)) << 24;
        for (int k = 0; k < 3; ++k)
          pixel |= uint32_t(std::lround(std::clamp(std::lerp(m_now.edge[k], filled > 0 ? at(Form::Red + k) : 0.F, filled), 0.F, 255.F) * shown)) << (16 - 8 * k);
        pixels[y * side + x] = pixel;
      }
    const Vector2D center(middle, middle);
    return {.buffer = makeShared<Pointer::Cursor::CCursorBuffer>(reinterpret_cast<const uint8_t *>(pixels.data()), Vector2D(side, side), center), .hotspot = center, .scale = scale};
  }
}
