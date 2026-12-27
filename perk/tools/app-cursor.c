// A window whose app draws its own cursor, for verify.sh: `theme <shape>` a
// copy of the theme's, `brush` a ring of its own, `busy` a ring redrawn on
// every frame, `hidden` none at all. Prints a line for each frame the
// compositor asks of the cursor.
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>
#include <wayland-cursor.h>
#include "xdg-shell-protocol.h"

static struct wl_compositor *compositor;
static struct wl_shm *shm;
static struct wl_seat *seat;
static struct xdg_wm_base *shell;
static struct wl_surface *window, *cursor;
static const char *mode, *shape;
static int width = 800, height = 600;

static struct wl_buffer *paint(int w, int h, int ring) {
  int fd = memfd_create("app-cursor", 0);
  if (ftruncate(fd, w * h * 4) < 0)
    exit(1);
  unsigned *p = mmap(NULL, w * h * 4, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
  for (int y = 0; y < h; y++)
    for (int x = 0; x < w; x++) {
      int d = (x - 16) * (x - 16) + (y - 16) * (y - 16);
      p[y * w + x] = !ring ? 0xff204060 : d < 225 && d > 150 ? 0xffff00ff : 0;
    }
  struct wl_shm_pool *pool = wl_shm_create_pool(shm, fd, w * h * 4);
  struct wl_buffer *buffer = wl_shm_pool_create_buffer(pool, 0, w, h, w * 4, WL_SHM_FORMAT_ARGB8888);
  wl_shm_pool_destroy(pool);
  close(fd);
  return buffer;
}

static void frame(void *data, struct wl_callback *callback, uint32_t time);
static const struct wl_callback_listener frame_listener = {frame};

static void draw(void) {
  wl_surface_attach(cursor, paint(32, 32, 1), 0, 0);
  wl_surface_damage(cursor, 0, 0, 32, 32);
  if (!strcmp(mode, "busy"))
    wl_callback_add_listener(wl_surface_frame(cursor), &frame_listener, NULL);
  wl_surface_commit(cursor);
}

static void frame(void *data, struct wl_callback *callback, uint32_t time) {
  wl_callback_destroy(callback);
  puts("frame");
  fflush(stdout);
  draw();
}

static void enter(void *data, struct wl_pointer *pointer, uint32_t serial, struct wl_surface *surface, wl_fixed_t x, wl_fixed_t y) {
  if (!strcmp(mode, "hidden")) {
    wl_pointer_set_cursor(pointer, serial, NULL, 0, 0);
  } else if (!strcmp(mode, "theme")) {
    struct wl_cursor *c = wl_cursor_theme_get_cursor(wl_cursor_theme_load(getenv("XCURSOR_THEME"), 48, shm), shape);
    if (!c)
      exit(2);
    wl_surface_set_buffer_scale(cursor, 2);
    wl_surface_attach(cursor, wl_cursor_image_get_buffer(c->images[0]), 0, 0);
    wl_surface_damage(cursor, 0, 0, 999, 999);
    wl_surface_commit(cursor);
    wl_pointer_set_cursor(pointer, serial, cursor, c->images[0]->hotspot_x / 2, c->images[0]->hotspot_y / 2);
  } else {
    draw();
    wl_pointer_set_cursor(pointer, serial, cursor, 16, 16);
  }
}
static void leave(void *d, struct wl_pointer *p, uint32_t s, struct wl_surface *w) {}
static void motion(void *d, struct wl_pointer *p, uint32_t t, wl_fixed_t x, wl_fixed_t y) {}
static void button(void *d, struct wl_pointer *p, uint32_t s, uint32_t t, uint32_t b, uint32_t st) {}
static void axis(void *d, struct wl_pointer *p, uint32_t t, uint32_t a, wl_fixed_t v) {}
static const struct wl_pointer_listener pointer_listener = {enter, leave, motion, button, axis};

static void ping(void *d, struct xdg_wm_base *b, uint32_t serial) { xdg_wm_base_pong(b, serial); }
static const struct xdg_wm_base_listener shell_listener = {ping};
static void configured(void *d, struct xdg_surface *s, uint32_t serial) {
  xdg_surface_ack_configure(s, serial);
  wl_surface_attach(window, paint(width, height, 0), 0, 0);
  wl_surface_damage(window, 0, 0, width, height);
  wl_surface_commit(window);
}
static const struct xdg_surface_listener surface_listener = {configured};
static void sized(void *d, struct xdg_toplevel *t, int32_t w, int32_t h, struct wl_array *states) {
  if (w > 0 && h > 0)
    width = w, height = h;
}
static void closed(void *d, struct xdg_toplevel *t) { exit(0); }
static const struct xdg_toplevel_listener toplevel_listener = {sized, closed};

static void global(void *d, struct wl_registry *r, uint32_t name, const char *interface, uint32_t version) {
  if (!strcmp(interface, "wl_compositor"))
    compositor = wl_registry_bind(r, name, &wl_compositor_interface, 4);
  else if (!strcmp(interface, "wl_shm"))
    shm = wl_registry_bind(r, name, &wl_shm_interface, 1);
  else if (!strcmp(interface, "wl_seat"))
    seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
  else if (!strcmp(interface, "xdg_wm_base"))
    shell = wl_registry_bind(r, name, &xdg_wm_base_interface, 1);
}
static void removed(void *d, struct wl_registry *r, uint32_t name) {}
static const struct wl_registry_listener registry_listener = {global, removed};

int main(int argc, char **argv) {
  mode = argc > 1 ? argv[1] : "brush";
  shape = argc > 2 ? argv[2] : "default";
  struct wl_display *display = wl_display_connect(NULL);
  if (!display)
    return 1;
  wl_registry_add_listener(wl_display_get_registry(display), &registry_listener, NULL);
  wl_display_roundtrip(display);
  if (!compositor || !shm || !seat || !shell)
    return 1;
  xdg_wm_base_add_listener(shell, &shell_listener, NULL);
  wl_pointer_add_listener(wl_seat_get_pointer(seat), &pointer_listener, NULL);
  cursor = wl_compositor_create_surface(compositor);
  window = wl_compositor_create_surface(compositor);
  struct xdg_surface *surface = xdg_wm_base_get_xdg_surface(shell, window);
  xdg_surface_add_listener(surface, &surface_listener, NULL);
  xdg_toplevel_add_listener(xdg_surface_get_toplevel(surface), &toplevel_listener, NULL);
  wl_surface_commit(window);
  while (wl_display_dispatch(display) != -1)
    ;
  return 0;
}
