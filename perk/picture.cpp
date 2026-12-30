#include "picture.hpp"

// Xlib and Hyprland both have a Time.
#define Time XTime
#include <X11/Xcursor/Xcursor.h>
#undef Time

#include <cairo/cairo.h>
#include <hyprland/src/config/ConfigValue.hpp>
#include <librsvg/rsvg.h>

#include <cmath>
#include <filesystem>
#include <memory>
#include <numbers>
#include <string_view>

using Pointer::Cursor::CCursorBuffer;

namespace {
  // A cursor buffer has to be a texture the GPU takes, and nobody needs more.
  constexpr double LARGEST = 512;

  struct CairoDeleter {
    void operator()(cairo_surface_t *s) const { cairo_surface_destroy(s); }
    void operator()(cairo_t *c) const { cairo_destroy(c); }
  };
  using Surface = std::unique_ptr<cairo_surface_t, CairoDeleter>;
  using Context = std::unique_ptr<cairo_t, CairoDeleter>;

  Surface canvas(int width, int height) { return Surface(cairo_image_surface_create(CAIRO_FORMAT_ARGB32, width, height)); }

  SP<CCursorBuffer> buffered(cairo_surface_t *surface, const Vector2D &hotspot) {
    cairo_surface_flush(surface);
    if (cairo_surface_status(surface) != CAIRO_STATUS_SUCCESS)
      return nullptr;
    const Vector2D size(cairo_image_surface_get_width(surface), cairo_image_surface_get_height(surface));
    return makeShared<CCursorBuffer>(surface, size, hotspot);
  }

  // Where the theme's file for a shape may be named otherwise.
  std::vector<std::string> spellings(const std::string &shape) {
    auto legacy = shape;
    std::ranges::replace(legacy, '-', '_');
    return {shape, legacy, "default", "left_ptr"};
  }

  Surface fromSvg(const Hyprcursor::SCursorRawShapeImage &image, int size) {
    GError *error = nullptr;
    auto *handle = rsvg_handle_new_from_data(image.data.data(), image.data.size(), &error);
    if (!handle) {
      g_error_free(error);
      return nullptr;
    }
    auto surface = canvas(size, size);
    Context cairo(cairo_create(surface.get()));
    const RsvgRectangle viewport{0, 0, double(size), double(size)};
    const bool drawn = rsvg_handle_render_document(handle, cairo.get(), &viewport, &error);
    if (!drawn)
      g_error_free(error);
    g_object_unref(handle);
    return drawn ? std::move(surface) : nullptr;
  }

  Surface fromPng(const Hyprcursor::SCursorRawShapeImage &image) {
    std::string_view left(reinterpret_cast<const char *>(image.data.data()), image.data.size());
    Surface surface(cairo_image_surface_create_from_png_stream(
        [](void *closure, unsigned char *out, unsigned int length) {
          auto &rest = *static_cast<std::string_view *>(closure);
          if (rest.size() < length)
            return CAIRO_STATUS_READ_ERROR;
          std::copy_n(rest.data(), length, out);
          rest.remove_prefix(length);
          return CAIRO_STATUS_SUCCESS;
        },
        &left));
    return cairo_surface_status(surface.get()) == CAIRO_STATUS_SUCCESS && cairo_image_surface_get_format(surface.get()) == CAIRO_FORMAT_ARGB32
               ? std::move(surface)
               : nullptr;
  }

  Perk::Picture fromHyprcursor(const std::string &shape, double wanted, double themeSize) {
    auto &theme = Pointer::Cursor::mgr()->m_hyprcursor;
    static auto PENABLED = CConfigValue<Config::INTEGER>("cursor:enable_hyprcursor");
    if (!*PENABLED || !theme || !theme->valid())
      return {};

    for (auto name : spellings(shape)) {
      auto raw = theme->getRawShapeData(name.c_str());
      if (!raw.overridenBy.empty())
        raw = theme->getRawShapeData(raw.overridenBy.c_str());
      if (raw.images.empty())
        continue;

      Surface surface;
      if (raw.type == HC_DATA_SVG)
        surface = fromSvg(raw.images.front(), std::lround(wanted));
      else {
        // The smallest that is big enough, or the biggest.
        const auto better = [&](const auto &a, const auto &b) {
          const bool aFits = a.size >= wanted, bFits = b.size >= wanted;
          return aFits != bFits ? aFits : aFits ? a.size < b.size : a.size > b.size;
        };
        surface = fromPng(*std::ranges::min_element(raw.images, better));
      }
      if (!surface)
        continue;

      const Vector2D size(cairo_image_surface_get_width(surface.get()), cairo_image_surface_get_height(surface.get()));
      const Vector2D hotspot = size * Vector2D(raw.hotspotX, raw.hotspotY);
      return {.buffer = buffered(surface.get(), hotspot), .hotspot = hotspot, .scale = size.y / themeSize};
    }
    return {};
  }

  Perk::Picture fromXcursor(const std::string &shape, double wanted, double themeSize) {
    const auto theme = Perk::themeName();
    for (const auto &name : spellings(shape)) {
      const std::unique_ptr<XcursorImage, decltype(&XcursorImageDestroy)> image(XcursorLibraryLoadImage(name.c_str(), theme.c_str(), std::lround(wanted)),
                                                                                XcursorImageDestroy);
      if (!image || !image->size)
        continue;
      const Vector2D size(double(image->width), double(image->height)), hotspot(double(image->xhot), double(image->yhot));
      return {.buffer = makeShared<CCursorBuffer>(reinterpret_cast<const uint8_t *>(image->pixels), size, hotspot),
              .hotspot = hotspot,
              .scale = image->size / themeSize};
    }
    return {};
  }

  // Where the theme's X11 pictures are, or nothing when it has none.
  std::filesystem::path cursorsFolder() {
    const std::string paths = XcursorLibraryPath();
    for (const auto part : std::views::split(paths, ':')) {
      std::string root(std::string_view(part.begin(), part.end()));
      if (root.starts_with("~/"))
        root.replace(0, 1, getenv("HOME") ? getenv("HOME") : "");
      const auto folder = std::filesystem::path(root) / Perk::themeName() / "cursors";
      if (std::error_code error; std::filesystem::is_directory(folder, error))
        return folder;
    }
    return {};
  }

  size_t fingerprint(const void *pixels, size_t bytes) { return std::hash<std::string_view>{}({static_cast<const char *>(pixels), bytes}); }
}

namespace Perk {
  std::string themeName() {
    const auto &named = Pointer::Cursor::mgr()->m_theme;
    const auto *env = getenv("XCURSOR_THEME");
    return !named.empty() ? named : env ? env : "default";
  }

  std::string themesName(const std::string &shape) {
    if (const auto &theme = Pointer::Cursor::mgr()->m_hyprcursor; theme && theme->valid())
      for (const auto &name : spellings(shape)) {
        const auto raw = theme->getRawShapeData(name.c_str());
        if (!raw.overridenBy.empty())
          return raw.overridenBy;
        if (!raw.images.empty())
          return name;
      }
    // In an X11 one the other names are links to it.
    if (const auto folder = cursorsFolder(); !folder.empty())
      for (const auto &name : spellings(shape)) {
        std::error_code error;
        if (const auto file = std::filesystem::canonical(folder / name, error); !error)
          return file.filename();
      }
    return "default";
  }

  Picture themed(const std::string &shape, double zoom) {
    const auto &cursors = Pointer::Cursor::mgr();
    const double size = cursors->m_size > 0 ? cursors->m_size : 24;
    const double wanted = std::min(size * zoom * cursors->m_cursorScale, LARGEST);
    auto picture = fromHyprcursor(shape, wanted, size);
    return picture ? picture : fromXcursor(shape, wanted, size);
  }

  std::string shapeOf(const std::vector<uint8_t> &pixels, const Vector2D &size) {
    // Every picture in the theme, read once for as long as the theme is in use:
    // a few milliseconds, the first time an app's own cursor is enlarged.
    static std::string known;
    static std::unordered_map<size_t, std::string> shapes;
    if (const auto theme = themeName(); theme != known) {
      known = theme;
      shapes.clear();
      std::error_code error;
      for (const auto &file : std::filesystem::directory_iterator(cursorsFolder(), error)) {
        // The links are the same shapes under their old names.
        if (file.is_symlink(error) || !file.is_regular_file(error))
          continue;
        if (auto *images = XcursorFilenameLoadAllImages(file.path().c_str())) {
          for (int i = 0; i < images->nimage; ++i) {
            const auto *image = images->images[i];
            // Kite draws a side and what goes both ways alike. The side says more.
            const auto shape = file.path().filename().string();
            const auto print = fingerprint(image->pixels, size_t(4) * image->width * image->height);
            if (headingOf(shape))
              shapes.insert_or_assign(print, shape);
            else
              shapes.emplace(print, shape);
          }
          XcursorImagesDestroy(images);
        }
      }
    }
    const size_t bytes = 4 * size.x * size.y;
    if (pixels.size() < bytes)
      return "";
    const auto found = shapes.find(fingerprint(pixels.data(), bytes));
    return found == shapes.end() ? "" : found->second;
  }

  namespace {
    // `picture` at `scale`, turned about its hotspot, which ends in the middle.
    Surface turned(const Picture &picture, double scale, double by) {
      const auto [pixels, format, bytes] = picture.buffer->beginDataPtr(0);
      const auto &size = picture.buffer->size, &tip = picture.hotspot;
      const double smaller = scale / picture.scale;
      const double reach = std::hypot(std::max(tip.x, size.x - tip.x), std::max(tip.y, size.y - tip.y)) * smaller;
      const int middle = std::ceil(reach) + 1;
      auto surface = canvas(2 * middle, 2 * middle);
      const Surface source(cairo_image_surface_create_for_data(pixels, CAIRO_FORMAT_ARGB32, size.x, size.y, picture.buffer->shm().stride));
      const Context cairo(cairo_create(surface.get()));
      cairo_translate(cairo.get(), middle, middle);
      cairo_rotate(cairo.get(), by);
      cairo_scale(cairo.get(), smaller, smaller);
      cairo_set_source_surface(cairo.get(), source.get(), -tip.x, -tip.y);
      cairo_pattern_set_filter(cairo_get_source(cairo.get()), CAIRO_FILTER_GOOD);
      cairo_paint(cairo.get());
      cairo_surface_flush(surface.get());
      picture.buffer->endDataPtr();
      return surface;
    }
  }

  std::string fixedEdge() { return themesName("fixed-edge") == "fixed-edge" ? "fixed-edge" : "n-resize"; }

  Picture arrow(double heading, bool fixed) {
    // Drawn larger than it is shown, so it stays sharp at every angle.
    constexpr double FINER = 3;
    static Picture movable, still;
    static std::string known;
    static double drawn = 0;
    const auto &cursors = Pointer::Cursor::mgr();
    const double scale = cursors->m_cursorScale > 0 ? cursors->m_cursorScale : 1;
    if (const auto theme = themeName(); theme != known || drawn != scale * cursors->m_size) {
      known = theme;
      drawn = scale * cursors->m_size;
      movable = themed("n-resize", FINER);
      still = themed(fixedEdge(), FINER);
    }
    const auto &up = fixed ? still : movable;
    if (!up)
      return {};
    const auto surface = turned(up, scale, heading);
    const double middle = cairo_image_surface_get_width(surface.get()) / 2.0;
    return {.buffer = buffered(surface.get(), {middle, middle}), .hotspot = {middle, middle}, .scale = scale};
  }

  Picture posed(const uint8_t *pixels, int stride, const Vector2D &size, const Vector2D &hotspot, double scale, const Pose &pose) {
    // Room for the farthest corner to swing all the way round the hotspot.
    const double reach = std::hypot(std::max(hotspot.x, size.x - hotspot.x), std::max(hotspot.y, size.y - hotspot.y)) * std::max(pose.longer, 1.0);
    const int middle = std::ceil(reach) + 1;
    auto surface = canvas(2 * middle, 2 * middle);
    const Surface source(cairo_image_surface_create_for_data(const_cast<uint8_t *>(pixels), CAIRO_FORMAT_ARGB32, size.x, size.y, stride));
    const Context cairo(cairo_create(surface.get()));
    cairo_translate(cairo.get(), middle, middle);
    cairo_rotate(cairo.get(), pose.along);
    cairo_scale(cairo.get(), pose.longer, pose.thinner);
    cairo_rotate(cairo.get(), pose.turn - pose.along);
    cairo_set_source_surface(cairo.get(), source.get(), -hotspot.x, -hotspot.y);
    cairo_pattern_set_filter(cairo_get_source(cairo.get()), CAIRO_FILTER_BILINEAR);
    cairo_paint(cairo.get());
    const Vector2D center(middle, middle);
    return {.buffer = buffered(surface.get(), center), .hotspot = center, .scale = scale};
  }
}
