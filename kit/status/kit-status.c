// A tiny status bar for Reynard's Tiny: the logo and the workspaces on the
// left, the time in the middle, and the battery on the right, drawn like the
// Reynard bar in the current theme's colors.
//
// Usage: kit-status
//
// A plain Wayland client with no toolkit: a layer-shell surface per monitor,
// text drawn with FreeType into shared memory. It wakes only when something it
// shows changes: Hyprland's event socket for the workspaces, a timer on the
// minute for the clock (which reads the battery too), and inotify for the
// theme, the workspace layouts and the monitors' workspace blocks.
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <ft2build.h>
#include FT_FREETYPE_H
#include <limits.h>
#include <linux/input-event-codes.h>
#include <malloc.h>
#include <math.h>
#include <pixman.h>
#include <poll.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/inotify.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/timerfd.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>

#include "fractional-scale-v1-client-protocol.h"
#include "viewporter-client-protocol.h"
#include "wlr-layer-shell-unstable-v1-client-protocol.h"

// The Reynard bar's measures, in logical pixels (shell/Commons/Style.qml).
#define BAR_HEIGHT 26
#define TEXT_SIZE 12      // Style.font.body
#define MARK_SIZE 14.4    // the shown workspace's layout, as the bar sets it
#define LOGO_SIZE 13      // Style.bar.iconFont
#define LOGO_SLOT 27      // Style.bar.iconSlot
#define WORKSPACE_WIDTH 20
#define WORKSPACE_GAP 1
#define GUEST_GAP 6       // sets a visiting monitor's workspaces apart
#define LABEL_MARGIN 8.5  // either side of a text label
#define SLOTS 10          // workspaces per monitor, numbered in blocks of ten

#define LOGO 0xf2000  // the Reynard font's logo
#define GLYPH_DWINDLE 0xf2048
#define GLYPH_SCROLLING 0xf204c
#define GLYPH_FLOATING 0xf204a
#define GLYPH_ORBIT 0xf204e
#define GLYPH_GRID 0xf2050
#define GLYPH_ATLAS 0xf2052
#define GLYPH_CANVAS 0xf2054
#define GLYPH_DECK 0xf2056
#define GLYPH_DUO 0xf2058
#define GLYPH_ZONES 0xf205a

static struct wl_display *display;
static struct wl_compositor *compositor;
static struct wl_shm *shm;
static struct zwlr_layer_shell_v1 *layer_shell;
static struct wp_viewporter *viewporter;
static struct wp_fractional_scale_manager_v1 *fractional_manager;
static struct wl_seat *seat;
static struct wl_pointer *pointer;

// state_dir follows XDG_STATE_HOME, like Hyprland's workspace state;
// reynard-theme-set writes the current theme under ~/.local/state whatever
// XDG_STATE_HOME says.
static char state_dir[PATH_MAX], theme_dir[PATH_MAX], hypr_dir[PATH_MAX], battery[PATH_MAX];
static uint32_t background = 0xff000000, foreground = 0xffffffff;

struct workspace {
  int id, windows;
  char monitor[64], layout[16];
};
static struct workspace workspaces[64];
static int workspace_count;

struct monitor {
  char name[64];
  int active;
};
static struct monitor monitors[16];
static int monitor_count;

// What a click on the bar lands on: the logo (id 0) or a workspace.
struct hit {
  int x0, x1, id;
  bool shown;
};

struct output {
  struct output *next;
  uint32_t name;
  struct wl_output *wl_output;
  char connector[64];
  uint32_t scale120;  // from wp_fractional_scale_v1, 0 until it says
  struct wl_surface *surface;
  struct zwlr_layer_surface_v1 *layer_surface;
  struct wp_viewport *viewport;
  struct wp_fractional_scale_v1 *fractional;
  int width;  // logical, once configured
  struct hit hits[24];
  int hit_count;
};
static struct output *outputs, *pointer_output;
static double pointer_x;

// --- Small helpers -----------------------------------------------------------

// Everything left to read from fd, as a string, closing it; NULL on an error,
// since half an answer is worse than the last whole one.
static char *read_all(int fd) {
  if (fd < 0)
    return NULL;
  size_t size = 0, cap = 4096;
  char *data = malloc(cap);
  ssize_t n = 0;
  while (data && (n = read(fd, data + size, cap - size - 1)) > 0) {
    size += n;
    if (cap - size < 1024) {
      char *bigger = realloc(data, cap *= 2);
      if (!bigger)
        free(data);
      data = bigger;
    }
  }
  close(fd);
  if (n < 0) {
    free(data);
    return NULL;
  }
  if (data)
    data[size] = '\0';
  return data;
}

static char *read_file(const char *path) {
  return read_all(open(path, O_RDONLY | O_CLOEXEC));
}

// Starts a command on its own, through a child that exits at once, so the
// command is nobody's child here and no signal handling is passed down to it.
static void run(const char *command) {
  pid_t child = fork();
  if (child == 0) {
    setsid();
    if (fork() == 0) {
      execl("/bin/sh", "sh", "-c", command, (char *)NULL);
      _exit(127);
    }
    _exit(0);
  }
  if (child > 0)
    waitpid(child, NULL, 0);
}

// --- Theme -------------------------------------------------------------------

static void read_colors(void) {
  char path[PATH_MAX];
  snprintf(path, sizeof path, "%s/theme/colors.toml", theme_dir);
  char *text = read_file(path);
  if (!text)
    return;
  for (char *line = strtok(text, "\n"); line; line = strtok(NULL, "\n")) {
    char key[32];
    unsigned rgb;
    if (sscanf(line, " %31[a-z_] = \"#%6x\"", key, &rgb) != 2)
      continue;
    if (strcmp(key, "background") == 0)
      background = 0xff000000u | rgb;
    else if (strcmp(key, "foreground") == 0)
      foreground = 0xff000000u | rgb;
  }
  free(text);
}

// --- Battery -----------------------------------------------------------------

// The machine's own battery, not a mouse's or a headset's (scope Device).
static void find_battery(void) {
  DIR *dir = opendir("/sys/class/power_supply");
  if (!dir)
    return;
  struct dirent *entry;
  while ((entry = readdir(dir))) {
    char path[PATH_MAX], *type, *scope;
    snprintf(path, sizeof path, "/sys/class/power_supply/%s/type", entry->d_name);
    type = read_file(path);
    snprintf(path, sizeof path, "/sys/class/power_supply/%s/scope", entry->d_name);
    scope = read_file(path);
    bool system = type && strncmp(type, "Battery", 7) == 0 && !(scope && strncmp(scope, "Device", 6) == 0);
    free(type);
    free(scope);
    if (system) {
      snprintf(battery, sizeof battery, "/sys/class/power_supply/%s/capacity", entry->d_name);
      break;
    }
  }
  closedir(dir);
}

static int battery_percent(void) {
  if (!battery[0])
    return -1;
  char *text = read_file(battery);
  int percent = text && text[0] ? atoi(text) : -1;
  free(text);
  return percent;
}

// --- Hyprland ----------------------------------------------------------------

static char *hypr_request(const char *request) {
  struct sockaddr_un addr = {.sun_family = AF_UNIX};
  snprintf(addr.sun_path, sizeof addr.sun_path, "%s/.socket.sock", hypr_dir);
  int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
  if (fd < 0)
    return NULL;
  if (connect(fd, (struct sockaddr *)&addr, sizeof addr) < 0 || send(fd, request, strlen(request), MSG_NOSIGNAL) < 0) {
    close(fd);
    return NULL;
  }
  return read_all(fd);
}

// Just enough JSON for hyprctl's answers: an array of objects. Calls back with
// the item's index, the key of a nested object it's in (or ""), and each
// key's raw value.
typedef void (*json_callback)(int item, const char *parent, const char *key, const char *value);

static void json_walk(const char *s, json_callback callback) {
  char keys[8][64] = {{0}}, string[256];
  int depth = 0, item = -1;
  while (*s) {
    char c = *s;
    if (c == '{' || c == '[') {
      if (depth == 1 && c == '{')
        item++;
      if (++depth < 8)
        keys[depth][0] = '\0';
      s++;
    } else if (c == '}' || c == ']') {
      if (depth > 0)
        depth--;
      s++;
    } else if (c == '"' || (c != ',' && c != ':' && c > ' ')) {
      size_t n = 0;
      if (c == '"') {
        for (s++; *s && *s != '"'; s++) {
          if (*s == '\\' && s[1])
            s++;
          if (n < sizeof string - 1)
            string[n++] = *s;
        }
        if (*s)
          s++;
      } else {
        for (; *s && *s != ',' && *s != '}' && *s != ']' && *s > ' '; s++)
          if (n < sizeof string - 1)
            string[n++] = *s;
      }
      string[n] = '\0';
      const char *next = s;
      while (*next && *next <= ' ')
        next++;
      if (depth > 0 && depth < 8 && *next == ':')
        snprintf(keys[depth], sizeof keys[depth], "%s", string);
      else if (item >= 0 && (depth == 2 || depth == 3))  // an item's fields, and those of objects in it
        callback(item, depth == 3 ? keys[2] : "", keys[depth], string);
    } else {
      s++;
    }
  }
}

static void workspace_field(int item, const char *parent, const char *key, const char *value) {
  if (item >= (int)(sizeof workspaces / sizeof *workspaces) || parent[0])
    return;
  struct workspace *w = &workspaces[item];
  if (item >= workspace_count) {
    memset(w, 0, sizeof *w);
    workspace_count = item + 1;
  }
  if (strcmp(key, "id") == 0)
    w->id = atoi(value);
  else if (strcmp(key, "windows") == 0)
    w->windows = atoi(value);
  else if (strcmp(key, "monitor") == 0)
    snprintf(w->monitor, sizeof w->monitor, "%s", value);
  else if (strcmp(key, "tiledLayout") == 0)
    snprintf(w->layout, sizeof w->layout, "%s", value);
}

static void monitor_field(int item, const char *parent, const char *key, const char *value) {
  if (item >= (int)(sizeof monitors / sizeof *monitors))
    return;
  struct monitor *m = &monitors[item];
  if (item >= monitor_count) {
    memset(m, 0, sizeof *m);
    monitor_count = item + 1;
  }
  if (!parent[0] && strcmp(key, "name") == 0)
    snprintf(m->name, sizeof m->name, "%s", value);
  else if (strcmp(parent, "activeWorkspace") == 0 && strcmp(key, "id") == 0)
    m->active = atoi(value);
}

static void read_hyprland(void) {
  char *json = hypr_request("j/workspaces");
  if (json) {
    workspace_count = 0;
    json_walk(json, workspace_field);
    free(json);
  }
  json = hypr_request("j/monitors");
  if (json) {
    monitor_count = 0;
    json_walk(json, monitor_field);
    free(json);
  }
}

static struct monitor *monitor_named(const char *name) {
  for (int i = 0; i < monitor_count; i++)
    if (strcmp(monitors[i].name, name) == 0)
      return &monitors[i];
  return NULL;
}

static struct workspace *workspace_by_id(int id) {
  for (int i = 0; i < workspace_count; i++)
    if (workspaces[i].id == id)
      return &workspaces[i];
  return NULL;
}

// A workspace's mode: the file reynard-hyprland-workspace-layout-toggle
// keeps, else the default, else the layout Hyprland tiles it with, which has
// lua: before the name of one of Reynard's own. Floating is only ever in the
// files, since it isn't one of Hyprland's layouts.
static uint32_t mode_glyph(int id) {
  char path[PATH_MAX], mode[16] = "";
  snprintf(path, sizeof path, "%s/workspace-layouts/%d.lua", state_dir, id);
  char *text = read_file(path);
  char *found = text ? strstr(text, "mode = \"") : NULL;
  if (found)
    sscanf(found, "mode = \"%15[a-z]", mode);
  free(text);
  if (!mode[0]) {
    snprintf(path, sizeof path, "%s/workspace-layouts/default.lua", state_dir);
    text = read_file(path);
    found = text ? strstr(text, "default = \"") : NULL;
    if (found)
      sscanf(found, "default = \"%15[a-z]", mode);
    free(text);
  }
  if (!mode[0]) {
    struct workspace *w = workspace_by_id(id);
    if (w)
      snprintf(mode, sizeof mode, "%s", strncmp(w->layout, "lua:", 4) == 0 ? w->layout + 4 : w->layout);
  }
  if (strcmp(mode, "floating") == 0)
    return GLYPH_FLOATING;
  if (strcmp(mode, "scrolling") == 0)
    return GLYPH_SCROLLING;
  if (strcmp(mode, "orbit") == 0)
    return GLYPH_ORBIT;
  if (strcmp(mode, "grid") == 0)
    return GLYPH_GRID;
  if (strcmp(mode, "atlas") == 0)
    return GLYPH_ATLAS;
  if (strcmp(mode, "canvas") == 0)
    return GLYPH_CANVAS;
  if (strcmp(mode, "deck") == 0)
    return GLYPH_DECK;
  if (strcmp(mode, "duo") == 0)
    return GLYPH_DUO;
  if (strcmp(mode, "zones") == 0)
    return GLYPH_ZONES;
  return GLYPH_DWINDLE;
}

// Which block of ten a monitor's workspaces are, from the file Hyprland keeps
// them in (default/hypr/monitor-workspaces.lua); until it's written, the block
// of the workspace the monitor shows.
static int block_of(int id) {
  return (id - 1) / SLOTS;
}

static int monitor_block(const char *connector, struct monitor *m) {
  char path[PATH_MAX];
  snprintf(path, sizeof path, "%s/monitors/workspaces", state_dir);
  char *text = read_file(path);
  int block = -1;
  for (char *line = text ? strtok(text, "\n") : NULL; line && block < 0; line = strtok(NULL, "\n")) {
    // block, tab, connector (empty while unplugged), tab, identity
    char *tab = strchr(line, '\t');
    if (!tab)
      continue;
    size_t length = strcspn(tab + 1, "\t");
    if (length > 0 && length == strlen(connector) && strncmp(tab + 1, connector, length) == 0)
      block = atoi(line);
  }
  free(text);
  if (block < 0)
    block = m && m->active > 0 ? block_of(m->active) : 0;
  return block;
}

static int compare_ints(const void *a, const void *b) {
  return *(const int *)a - *(const int *)b;
}

// The first five of the monitor's own, any of the rest that exist, then
// workspaces only visiting from an unplugged monitor. Returns how many are
// its own.
static int workspace_ids(const char *connector, int block, int *ids, int *count) {
  int base = block * SLOTS, own = 0, guests[64], guest_count = 0;
  for (int i = 1; i <= 5; i++)
    ids[own++] = base + i;
  for (int i = 0; i < workspace_count; i++) {
    int id = workspaces[i].id;
    if (id <= 0)
      continue;
    if (block_of(id) == block) {
      if (id > base + 5 && own < 32)
        ids[own++] = id;
    } else if (strcmp(workspaces[i].monitor, connector) == 0 && guest_count < 64) {
      guests[guest_count++] = id;
    }
  }
  qsort(ids, own, sizeof *ids, compare_ints);
  qsort(guests, guest_count, sizeof *guests, compare_ints);
  *count = own;
  for (int i = 0; i < guest_count && *count < 48; i++)
    ids[(*count)++] = guests[i];
  return own;
}

// --- Drawing -----------------------------------------------------------------

// One font for the text, and the Reynard font for the logo and the layout
// marks, opened by path: no fontconfig, and so no font list in memory.
#define TEXT_FONT "/usr/share/fonts/nerd-fonts/JetBrainsMono/JetBrainsMonoNerdFont-Regular.ttf"
#define LOGO_FONT "/usr/share/fonts/reynard/reynard.ttf"

static FT_Library freetype;
static FT_Face text_face, logo_face;

struct glyph {
  pixman_image_t *pix;  // NULL for a glyph with no ink, like a space
  int x, y, width, height, advance;
};

// Renders one character at a pixel size, for drawing once; the caller lets go
// of g->pix. Redraws are rare, so nothing is cached.
static bool render(FT_Face face, int size, uint32_t cp, struct glyph *g) {
  *g = (struct glyph){0};
  if (!face || FT_Set_Pixel_Sizes(face, 0, size) || FT_Load_Char(face, cp, FT_LOAD_RENDER | FT_LOAD_TARGET_LIGHT))
    return false;
  FT_GlyphSlot slot = face->glyph;
  FT_Bitmap *b = &slot->bitmap;
  *g = (struct glyph){NULL, slot->bitmap_left, slot->bitmap_top, b->width, b->rows, slot->advance.x >> 6};
  if (b->pixel_mode != FT_PIXEL_MODE_GRAY || b->width == 0 || b->rows == 0)
    return true;
  // pixman wants rows a multiple of four bytes long.
  int stride = (b->width + 3) & ~3;
  g->pix = pixman_image_create_bits(PIXMAN_a8, b->width, b->rows, NULL, stride);
  if (g->pix) {
    uint8_t *data = (uint8_t *)pixman_image_get_data(g->pix);
    for (unsigned row = 0; row < b->rows; row++)
      memcpy(data + row * stride, b->buffer + row * b->pitch, b->width);
  }
  return true;
}

static pixman_color_t pixman_color(uint32_t argb, double opacity) {
  double a = ((argb >> 24) & 0xff) / 255.0 * opacity;
  return (pixman_color_t){
      .red = (uint16_t)(((argb >> 16) & 0xff) * 257 * a),
      .green = (uint16_t)(((argb >> 8) & 0xff) * 257 * a),
      .blue = (uint16_t)((argb & 0xff) * 257 * a),
      .alpha = (uint16_t)(0xffff * a),
  };
}

// Draws the glyph with its origin at x on the baseline, and lets it go.
static void draw_glyph(pixman_image_t *dst, pixman_image_t *color, struct glyph *g, int x, int baseline) {
  if (!g->pix)
    return;
  pixman_image_composite32(PIXMAN_OP_OVER, color, g->pix, dst, 0, 0, 0, 0, x + g->x, baseline - g->y, g->width, g->height);
  pixman_image_unref(g->pix);
  g->pix = NULL;
}

static int text_width(int size, const char *text) {
  int width = 0;
  struct glyph g;
  for (; *text; text++) {
    if (render(text_face, size, *text, &g)) {
      width += g.advance;
      if (g.pix)
        pixman_image_unref(g.pix);
    }
  }
  return width;
}

static void draw_text(pixman_image_t *dst, pixman_image_t *color, int size, const char *text, int x, int baseline) {
  struct glyph g;
  for (; *text; text++) {
    if (render(text_face, size, *text, &g)) {
      draw_glyph(dst, color, &g, x, baseline);
      x += g.advance;
    }
  }
}

// One glyph centered in a slot, by its own ink, as the bar centers icons.
static void draw_centered(pixman_image_t *dst, pixman_image_t *color, FT_Face face, int size, uint32_t cp, int x, int width, int height) {
  struct glyph g;
  if (render(face, size, cp, &g))
    draw_glyph(dst, color, &g, x + (width - g.width) / 2 - g.x, (height - g.height) / 2 + g.y);
}

static void buffer_release(void *data, struct wl_buffer *buffer) {
  (void)data;
  wl_buffer_destroy(buffer);
}

static const struct wl_buffer_listener buffer_listener = {buffer_release};

static void draw(struct output *o) {
  if (!o->layer_surface || o->width <= 0 || !o->scale120)
    return;
  double s = o->scale120 / 120.0;
  int width = (int)lround(o->width * s), height = (int)lround(BAR_HEIGHT * s), stride = width * 4;
  size_t size = (size_t)stride * height;
  int text_size = (int)lround(TEXT_SIZE * s), logo_size = (int)lround(LOGO_SIZE * s),
      mark_size = (int)lround(MARK_SIZE * s);

  int fd = memfd_create("kit-status", MFD_CLOEXEC);
  if (fd < 0)
    return;
  uint32_t *pixels = ftruncate(fd, size) == 0 ? mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0) : MAP_FAILED;
  if (pixels == MAP_FAILED) {
    close(fd);
    return;
  }

  pixman_image_t *dst = pixman_image_create_bits(PIXMAN_a8r8g8b8, width, height, pixels, stride);
  pixman_color_t fill = pixman_color(background, 1);
  pixman_image_fill_rectangles(PIXMAN_OP_SRC, dst, &fill, 1, &(pixman_rectangle16_t){0, 0, width, height});
  pixman_color_t full = pixman_color(foreground, 1), half = pixman_color(foreground, 0.5);
  pixman_image_t *ink = pixman_image_create_solid_fill(&full), *faint = pixman_image_create_solid_fill(&half);

  // Text sits with its figures centered, as the bar's labels do.
  struct glyph zero;
  int baseline = render(text_face, text_size, '0', &zero) ? (height + zero.y) / 2 : height * 3 / 4;
  if (zero.pix)
    pixman_image_unref(zero.pix);
  o->hit_count = 0;

  // The logo, then the workspaces.
  int x = (int)lround(LOGO_SLOT * s);
  draw_centered(dst, ink, logo_face, logo_size, LOGO, 0, x, height);
  o->hits[o->hit_count++] = (struct hit){0, LOGO_SLOT, 0, false};

  struct monitor *m = monitor_named(o->connector);
  int ids[48], count, block = monitor_block(o->connector, m);
  int own = workspace_ids(o->connector, block, ids, &count);
  // Workspaces show only once there are two to move between: shown or holding
  // windows.
  int active = 0;
  for (int i = 0; i < count; i++) {
    struct workspace *w = workspace_by_id(ids[i]);
    if ((m && m->active == ids[i]) || (w && w->windows > 0))
      active++;
  }
  if (active < 2)
    count = 0;
  double lx = LOGO_SLOT;
  for (int i = 0; i < count; i++) {
    if (i > 0)
      lx += WORKSPACE_GAP + (i == own ? GUEST_GAP : 0);
    struct workspace *w = workspace_by_id(ids[i]);
    bool shown = m && m->active == ids[i];
    int slot = (ids[i] - 1) % SLOTS + 1;
    uint32_t cp = slot == SLOTS ? '0' : '0' + slot;
    pixman_image_t *color = shown || (w && w->windows > 0) ? ink : faint;
    int px = (int)lround(lx * s), pw = (int)lround(WORKSPACE_WIDTH * s);
    if (shown && logo_face) {
      draw_centered(dst, color, logo_face, mark_size, mode_glyph(ids[i]), px, pw, height);
    } else {
      struct glyph g;
      if (render(text_face, text_size, cp, &g))
        draw_glyph(dst, color, &g, px + (pw - g.advance) / 2, baseline);
    }
    if (o->hit_count < 24)
      o->hits[o->hit_count++] = (struct hit){(int)lx, (int)(lx + WORKSPACE_WIDTH), ids[i], shown};
    lx += WORKSPACE_WIDTH;
  }

  // The time in the middle, on the 24-hour clock.
  char text[32];
  time_t now = time(NULL);
  strftime(text, sizeof text, "%H:%M", localtime(&now));
  draw_text(dst, ink, text_size, text, (width - text_width(text_size, text)) / 2, baseline);

  // The battery on the right, on machines that have one.
  int percent = battery_percent();
  if (percent >= 0) {
    snprintf(text, sizeof text, "%d%%", percent);
    draw_text(dst, ink, text_size, text, width - (int)lround(LABEL_MARGIN * s) - text_width(text_size, text), baseline);
  }

  pixman_image_unref(ink);
  pixman_image_unref(faint);
  pixman_image_unref(dst);
  munmap(pixels, size);

  struct wl_shm_pool *pool = wl_shm_create_pool(shm, fd, size);
  struct wl_buffer *buffer = wl_shm_pool_create_buffer(pool, 0, width, height, stride, WL_SHM_FORMAT_ARGB8888);
  wl_shm_pool_destroy(pool);
  close(fd);
  wl_buffer_add_listener(buffer, &buffer_listener, NULL);
  wl_surface_attach(o->surface, buffer, 0, 0);
  wl_surface_damage_buffer(o->surface, 0, 0, INT32_MAX, INT32_MAX);
  wp_viewport_set_destination(o->viewport, o->width, BAR_HEIGHT);
  wl_surface_commit(o->surface);
}

static void draw_all(void) {
  for (struct output *o = outputs; o; o = o->next)
    draw(o);
}

// --- Wayland -----------------------------------------------------------------

static void layer_configure(void *data, struct zwlr_layer_surface_v1 *layer_surface, uint32_t serial, uint32_t width, uint32_t height) {
  struct output *o = data;
  (void)height;
  zwlr_layer_surface_v1_ack_configure(layer_surface, serial);
  o->width = width;
  draw(o);
}

static void hide_on(struct output *o) {
  if (o->fractional)
    wp_fractional_scale_v1_destroy(o->fractional);
  if (o->layer_surface)
    zwlr_layer_surface_v1_destroy(o->layer_surface);
  if (o->viewport)
    wp_viewport_destroy(o->viewport);
  if (o->surface)
    wl_surface_destroy(o->surface);
  o->fractional = NULL;
  o->layer_surface = NULL;
  o->viewport = NULL;
  o->surface = NULL;
  o->width = 0;
  if (pointer_output == o)
    pointer_output = NULL;
}

static void layer_closed(void *data, struct zwlr_layer_surface_v1 *layer_surface) {
  (void)layer_surface;
  hide_on(data);
}

static const struct zwlr_layer_surface_v1_listener layer_listener = {layer_configure, layer_closed};

static void preferred_scale(void *data, struct wp_fractional_scale_v1 *fractional, uint32_t scale) {
  struct output *o = data;
  (void)fractional;
  if (o->scale120 != scale) {
    o->scale120 = scale;
    draw(o);
  }
}

static const struct wp_fractional_scale_v1_listener fractional_listener = {preferred_scale};

static void show_on(struct output *o) {
  o->surface = wl_compositor_create_surface(compositor);
  o->viewport = wp_viewporter_get_viewport(viewporter, o->surface);
  o->fractional = wp_fractional_scale_manager_v1_get_fractional_scale(fractional_manager, o->surface);
  wp_fractional_scale_v1_add_listener(o->fractional, &fractional_listener, o);
  o->layer_surface = zwlr_layer_shell_v1_get_layer_surface(layer_shell, o->surface, o->wl_output, ZWLR_LAYER_SHELL_V1_LAYER_TOP,
                                                           "kit-status");
  zwlr_layer_surface_v1_set_anchor(o->layer_surface, ZWLR_LAYER_SURFACE_V1_ANCHOR_TOP | ZWLR_LAYER_SURFACE_V1_ANCHOR_LEFT |
                                                         ZWLR_LAYER_SURFACE_V1_ANCHOR_RIGHT);
  zwlr_layer_surface_v1_set_size(o->layer_surface, 0, BAR_HEIGHT);
  zwlr_layer_surface_v1_set_exclusive_zone(o->layer_surface, BAR_HEIGHT);
  zwlr_layer_surface_v1_add_listener(o->layer_surface, &layer_listener, o);
  wl_surface_commit(o->surface);
}

static void output_geometry(void *data, struct wl_output *wl_output, int32_t x, int32_t y, int32_t pw, int32_t ph, int32_t subpixel,
                            const char *make, const char *model, int32_t transform) {}
static void output_mode(void *data, struct wl_output *wl_output, uint32_t flags, int32_t width, int32_t height, int32_t refresh) {}
// Shown once the output has said its name.
static void output_done(void *data, struct wl_output *wl_output) {
  struct output *o = data;
  if (!o->surface)
    show_on(o);
}
static void output_scale(void *data, struct wl_output *wl_output, int32_t factor) {}
static void output_name(void *data, struct wl_output *wl_output, const char *name) {
  struct output *o = data;
  snprintf(o->connector, sizeof o->connector, "%s", name);
}
static void output_description(void *data, struct wl_output *wl_output, const char *description) {}

static const struct wl_output_listener output_listener = {output_geometry, output_mode, output_done, output_scale, output_name, output_description};

// Clicks: the logo opens the default terminal, or the default browser on a
// right click (Tiny has no menu); a workspace is focused, and the shown one
// cycles its layout, as on the Reynard bar.
static void pointer_enter(void *data, struct wl_pointer *p, uint32_t serial, struct wl_surface *surface, wl_fixed_t x, wl_fixed_t y) {
  pointer_output = NULL;
  for (struct output *o = outputs; o; o = o->next)
    if (o->surface == surface)
      pointer_output = o;
  pointer_x = wl_fixed_to_double(x);
}
static void pointer_leave(void *data, struct wl_pointer *p, uint32_t serial, struct wl_surface *surface) {
  pointer_output = NULL;
}
static void pointer_motion(void *data, struct wl_pointer *p, uint32_t time, wl_fixed_t x, wl_fixed_t y) {
  pointer_x = wl_fixed_to_double(x);
}

static void pointer_button(void *data, struct wl_pointer *p, uint32_t serial, uint32_t time, uint32_t button, uint32_t state) {
  struct output *o = pointer_output;
  if (!o || state != WL_POINTER_BUTTON_STATE_PRESSED || (button != BTN_LEFT && button != BTN_RIGHT))
    return;
  for (int i = 0; i < o->hit_count; i++) {
    struct hit *h = &o->hits[i];
    if (pointer_x < h->x0 || pointer_x >= h->x1)
      continue;
    char command[512];
    struct monitor *m = monitor_named(o->connector);
    if (h->id == 0) {
      run(button == BTN_RIGHT ? "reynard-launch-browser" : "reynard-launch-terminal");
    } else if (h->shown) {
      // The layout commands act on the focused monitor's workspace.
      snprintf(command, sizeof command, "hyprctl dispatch 'hl.dsp.focus({ monitor = \"%s\" })' >/dev/null && reynard-hyprland-workspace-layout-toggle", o->connector);
      run(command);
    } else {
      if (block_of(h->id) == monitor_block(o->connector, m))
        snprintf(command, sizeof command, "dispatch o.workspaces.focus(%d, \"%s\")", (h->id - 1) % SLOTS + 1, o->connector);
      else
        snprintf(command, sizeof command, "dispatch hl.dsp.focus({ workspace = \"%d\" })", h->id);
      free(hypr_request(command));
    }
    return;
  }
}

static void pointer_axis(void *data, struct wl_pointer *p, uint32_t time, uint32_t axis, wl_fixed_t value) {}

// The seat is bound at version 3, whose pointer sends only these events:
// libwayland aborts on an event it has no handler for.
static const struct wl_pointer_listener pointer_listener = {pointer_enter, pointer_leave, pointer_motion, pointer_button, pointer_axis};

static void seat_capabilities(void *data, struct wl_seat *s, uint32_t caps) {
  if ((caps & WL_SEAT_CAPABILITY_POINTER) && !pointer) {
    pointer = wl_seat_get_pointer(s);
    wl_pointer_add_listener(pointer, &pointer_listener, NULL);
  } else if (!(caps & WL_SEAT_CAPABILITY_POINTER) && pointer) {
    wl_pointer_release(pointer);
    pointer = NULL;
    pointer_output = NULL;
  }
}
static void seat_name(void *data, struct wl_seat *s, const char *name) {}

static const struct wl_seat_listener seat_listener = {seat_capabilities, seat_name};

static void registry_global(void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version) {
  if (strcmp(interface, wl_compositor_interface.name) == 0 && version >= 4) {
    // Version 4 for damage in buffer pixels.
    compositor = wl_registry_bind(registry, name, &wl_compositor_interface, 4);
  } else if (strcmp(interface, wl_shm_interface.name) == 0) {
    shm = wl_registry_bind(registry, name, &wl_shm_interface, 1);
  } else if (strcmp(interface, zwlr_layer_shell_v1_interface.name) == 0) {
    layer_shell = wl_registry_bind(registry, name, &zwlr_layer_shell_v1_interface, 1);
  } else if (strcmp(interface, wp_viewporter_interface.name) == 0) {
    viewporter = wl_registry_bind(registry, name, &wp_viewporter_interface, 1);
  } else if (strcmp(interface, wp_fractional_scale_manager_v1_interface.name) == 0) {
    fractional_manager = wl_registry_bind(registry, name, &wp_fractional_scale_manager_v1_interface, 1);
  } else if (strcmp(interface, wl_seat_interface.name) == 0 && version >= 3 && !seat) {
    seat = wl_registry_bind(registry, name, &wl_seat_interface, 3);
    wl_seat_add_listener(seat, &seat_listener, NULL);
  } else if (strcmp(interface, wl_output_interface.name) == 0 && version >= 4) {
    // Version 4 names the output, which is how Hyprland knows its monitors.
    struct output *o = calloc(1, sizeof *o);
    if (!o)
      return;
    o->name = name;
    o->wl_output = wl_registry_bind(registry, name, &wl_output_interface, 4);
    wl_output_add_listener(o->wl_output, &output_listener, o);
    o->next = outputs;
    outputs = o;
  }
}

static void registry_global_remove(void *data, struct wl_registry *registry, uint32_t name) {
  for (struct output **link = &outputs; *link; link = &(*link)->next) {
    struct output *o = *link;
    if (o->name == name) {
      hide_on(o);
      wl_output_release(o->wl_output);
      *link = o->next;
      free(o);
      return;
    }
  }
}

static const struct wl_registry_listener registry_listener = {registry_global, registry_global_remove};

// --- Main loop ---------------------------------------------------------------

static int hypr_events(void) {
  struct sockaddr_un addr = {.sun_family = AF_UNIX};
  snprintf(addr.sun_path, sizeof addr.sun_path, "%s/.socket2.sock", hypr_dir);
  int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
  if (fd >= 0 && connect(fd, (struct sockaddr *)&addr, sizeof addr) < 0) {
    close(fd);
    fd = -1;
  }
  return fd;
}

// Whether a Hyprland event changes what the workspaces show.
static bool workspace_event(const char *line) {
  static const char *names[] = {"workspacev2>>", "createworkspacev2>>", "destroyworkspacev2>>", "focusedmonv2>>", "moveworkspacev2>>",
                                "renameworkspace>>", "openwindow>>", "closewindow>>", "movewindowv2>>", "changeworkspaceid>>",
                                "monitoraddedv2>>", "monitorremovedv2>>", "configreloaded>>"};
  for (size_t i = 0; i < sizeof names / sizeof *names; i++)
    if (strncmp(line, names[i], strlen(names[i])) == 0)
      return true;
  return false;
}

// The next whole minute, and wake early if the clock is set.
static void arm_clock(int fd) {
  struct timespec now;
  clock_gettime(CLOCK_REALTIME, &now);
  struct itimerspec next = {.it_value = {.tv_sec = now.tv_sec - now.tv_sec % 60 + 60}};
  timerfd_settime(fd, TFD_TIMER_ABSTIME | TFD_TIMER_CANCEL_ON_SET, &next, NULL);
}

int main(void) {
  // Large allocations get memory of their own, given back when freed. glibc
  // would otherwise raise this threshold after the first one and keep the
  // next ones in a heap it never shrinks, a few megabytes for good.
  mallopt(M_MMAP_THRESHOLD, 64 * 1024);

  const char *state = getenv("XDG_STATE_HOME"), *home = getenv("HOME");
  if (state && state[0])
    snprintf(state_dir, sizeof state_dir, "%s/reynard", state);
  else
    snprintf(state_dir, sizeof state_dir, "%s/.local/state/reynard", home ? home : "");
  snprintf(theme_dir, sizeof theme_dir, "%s/.local/state/reynard/current", home ? home : "");
  const char *runtime = getenv("XDG_RUNTIME_DIR"), *signature = getenv("HYPRLAND_INSTANCE_SIGNATURE");
  if (runtime && signature)
    snprintf(hypr_dir, sizeof hypr_dir, "%s/hypr/%s", runtime, signature);

  if (FT_Init_FreeType(&freetype) || FT_New_Face(freetype, TEXT_FONT, 0, &text_face)) {
    fprintf(stderr, "Can't open %s\n", TEXT_FONT);
    return 1;
  }
  if (FT_New_Face(freetype, LOGO_FONT, 0, &logo_face))
    logo_face = NULL;  // the bar without its logo
  read_colors();
  find_battery();
  read_hyprland();

  display = wl_display_connect(NULL);
  if (!display) {
    fprintf(stderr, "No Wayland display\n");
    return 1;
  }
  struct wl_registry *registry = wl_display_get_registry(display);
  wl_registry_add_listener(registry, &registry_listener, NULL);
  wl_display_roundtrip(display);
  if (!compositor || !shm || !layer_shell || !viewporter || !fractional_manager) {
    fprintf(stderr, "The compositor lacks layer shell, viewporter or fractional scale\n");
    return 1;
  }

  // The theme switches by rewriting theme.generation; the layout toggle writes
  // or removes a workspace's file; Hyprland rewrites the monitors' blocks.
  int inotify = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
  // Each directory is made if missing, so a first write into it is seen.
  char path[PATH_MAX];
  int theme_watch = inotify_add_watch(inotify, theme_dir, IN_CLOSE_WRITE | IN_MOVED_TO);
  mkdir(state_dir, 0755);
  snprintf(path, sizeof path, "%s/workspace-layouts", state_dir);
  mkdir(path, 0755);
  inotify_add_watch(inotify, path, IN_CLOSE_WRITE | IN_MOVED_TO | IN_DELETE);
  snprintf(path, sizeof path, "%s/monitors", state_dir);
  mkdir(path, 0755);
  inotify_add_watch(inotify, path, IN_CLOSE_WRITE | IN_MOVED_TO);

  int clock = timerfd_create(CLOCK_REALTIME, TFD_CLOEXEC | TFD_NONBLOCK);
  arm_clock(clock);

  int events = hypr_events();
  char line[4096];
  size_t line_length = 0;

  struct pollfd fds[4] = {
      {.fd = wl_display_get_fd(display), .events = POLLIN},
      {.fd = events, .events = POLLIN},
      {.fd = clock, .events = POLLIN},
      {.fd = inotify, .events = POLLIN},
  };

  for (;;) {
    if (wl_display_dispatch_pending(display) < 0)
      break;
    if (wl_display_prepare_read(display) != 0)
      continue;
    // A full socket finishes sending once it can take more.
    fds[0].events = POLLIN;
    if (wl_display_flush(display) < 0) {
      if (errno != EAGAIN) {
        wl_display_cancel_read(display);
        break;
      }
      fds[0].events |= POLLOUT;
    }
    if (poll(fds, 4, -1) < 0) {
      wl_display_cancel_read(display);
      if (errno == EINTR)
        continue;
      break;
    }
    if (fds[0].revents & POLLIN) {
      if (wl_display_read_events(display) < 0)
        break;
    } else {
      wl_display_cancel_read(display);
    }
    if (fds[0].revents & (POLLERR | POLLHUP))
      break;
    if (wl_display_dispatch_pending(display) < 0)
      break;

    bool redraw = false;

    if (fds[1].revents & (POLLIN | POLLHUP | POLLERR)) {
      char buffer[4096];
      ssize_t n = read(events, buffer, sizeof buffer);
      if (n <= 0) {
        close(events);
        fds[1].fd = events = -1;
      }
      bool changed = false;
      for (ssize_t i = 0; i < n; i++) {
        if (buffer[i] == '\n') {
          line[line_length] = '\0';
          changed |= workspace_event(line);
          line_length = 0;
        } else if (line_length < sizeof line - 1) {
          line[line_length++] = buffer[i];
        }
      }
      if (changed) {
        read_hyprland();
        redraw = true;
      }
    }

    if (fds[2].revents & POLLIN) {
      uint64_t expirations;
      // ECANCELED: the clock was set; either way, draw the time it is now.
      if (read(clock, &expirations, sizeof expirations) < 0 && errno != ECANCELED && errno != EAGAIN && errno != EINTR)
        break;
      arm_clock(clock);
      redraw = true;
    }

    if (fds[3].revents & POLLIN) {
      char buffer[4096] __attribute__((aligned(__alignof__(struct inotify_event))));
      ssize_t n;
      while ((n = read(inotify, buffer, sizeof buffer)) > 0) {
        for (char *p = buffer; p < buffer + n;) {
          struct inotify_event *event = (struct inotify_event *)p;
          if (event->wd == theme_watch) {
            if (event->len && strcmp(event->name, "theme.generation") == 0) {
              read_colors();
              redraw = true;
            }
          } else {
            // A layout or the monitors' blocks: the workspaces may look
            // different, and the layout toggle doesn't tell Hyprland's events.
            read_hyprland();
            redraw = true;
          }
          p += sizeof *event + event->len;
        }
      }
    }

    if (redraw)
      draw_all();
  }
  return 0;
}
