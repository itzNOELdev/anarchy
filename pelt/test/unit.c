#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include "config.h"
#include "shell.h"
#include "strutil.h"
#include "xdg.h"

static int failures = 0;

#define CHECK(cond, msg)                                                                           \
    do {                                                                                           \
        if (!(cond)) {                                                                             \
            printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, msg);                                    \
            failures++;                                                                            \
        }                                                                                          \
    } while (0)

static void test_kind(void) {
    CHECK(pelt_kind_from_path("a.mp4") == PELT_KIND_VIDEO, "mp4 is video");
    CHECK(pelt_kind_from_path("A.MP4") == PELT_KIND_VIDEO, "MP4 is video");
    CHECK(pelt_kind_from_path("a.webm") == PELT_KIND_VIDEO, "webm is video");
    CHECK(pelt_kind_from_path("a.mkv") == PELT_KIND_VIDEO, "mkv is video");
    CHECK(pelt_kind_from_path("a.mov") == PELT_KIND_VIDEO, "mov is video");
    CHECK(pelt_kind_from_path("a.avi") == PELT_KIND_VIDEO, "avi is video");
    CHECK(pelt_kind_from_path("a.m4v") == PELT_KIND_VIDEO, "m4v is video");
    CHECK(pelt_kind_from_path("a.mpeg") == PELT_KIND_VIDEO, "mpeg is video");
    CHECK(pelt_kind_from_path("a.mpg") == PELT_KIND_VIDEO, "mpg is video");
    CHECK(pelt_kind_from_path("a.ts") == PELT_KIND_VIDEO, "ts is video");
    CHECK(pelt_kind_from_path("a.m2ts") == PELT_KIND_VIDEO, "m2ts is video");
    CHECK(pelt_kind_from_path("a.mts") == PELT_KIND_VIDEO, "mts is video");
    CHECK(pelt_kind_from_path("a.wmv") == PELT_KIND_VIDEO, "wmv is video");
    CHECK(pelt_kind_from_path("a.asf") == PELT_KIND_VIDEO, "asf is video");
    CHECK(pelt_kind_from_path("a.flv") == PELT_KIND_VIDEO, "flv is video");
    CHECK(pelt_kind_from_path("a.f4v") == PELT_KIND_VIDEO, "f4v is video");
    CHECK(pelt_kind_from_path("a.ogv") == PELT_KIND_VIDEO, "ogv is video");
    CHECK(pelt_kind_from_path("a.3gp") == PELT_KIND_VIDEO, "3gp is video");
    CHECK(pelt_kind_from_path("a.3g2") == PELT_KIND_VIDEO, "3g2 is video");
    CHECK(pelt_kind_from_path("a.apng") == PELT_KIND_VIDEO, "apng is video");
    CHECK(pelt_kind_from_path("a.TS") == PELT_KIND_VIDEO, "TS is video");
    CHECK(pelt_kind_from_path("a.gif") == PELT_KIND_GIF, "gif is gif");
    CHECK(pelt_kind_from_path("a.GIF") == PELT_KIND_GIF, "GIF is gif");
    CHECK(pelt_kind_from_path("a.png") == PELT_KIND_STILL, "png is still");
    CHECK(pelt_kind_from_path("a.jpg") == PELT_KIND_STILL, "jpg is still");
    CHECK(pelt_kind_from_path("a.webp") == PELT_KIND_STILL, "webp is still");
    CHECK(pelt_kind_from_path("a.avif") == PELT_KIND_STILL, "avif is still");
    CHECK(pelt_kind_from_path("a.txt") == PELT_KIND_UNKNOWN, "txt is unknown");
    CHECK(pelt_kind_from_path("") == PELT_KIND_UNKNOWN, "empty is unknown");
    CHECK(pelt_kind_from_path(NULL) == PELT_KIND_UNKNOWN, "null is unknown");
    CHECK(strcmp(pelt_kind_to_string(PELT_KIND_VIDEO), "video") == 0, "kind video string");
    CHECK(strcmp(pelt_kind_to_string(PELT_KIND_GIF), "gif") == 0, "kind gif string");
    CHECK(strcmp(pelt_kind_to_string(PELT_KIND_STILL), "still") == 0, "kind still string");
}

static void test_trim(void) {
    char a[] = "  hello  ";
    char b[] = "x";
    char c[] = "   ";
    pelt_trim(a);
    pelt_trim(b);
    pelt_trim(c);
    CHECK(strcmp(a, "hello") == 0, "trim spaces");
    CHECK(strcmp(b, "x") == 0, "trim single");
    CHECK(strcmp(c, "") == 0, "trim all");
}

static void test_config_defaults(void) {
    pelt_config_t cfg;
    pelt_config_defaults(&cfg);
    CHECK(cfg.pause_fullscreen, "default pause fullscreen");
    CHECK(!cfg.pause_occupied_workspace, "default do not pause occupied");
    CHECK(!cfg.battery_poster, "default no battery poster");
    CHECK(strcmp(cfg.battery_mode, "play") == 0, "default battery mode");
    CHECK(strcmp(cfg.loops_mode, "auto") == 0, "default loops mode");
    CHECK(cfg.gif_fps == 20, "default gif fps");
    CHECK(cfg.gif_crf == 20, "default gif crf");
    CHECK(cfg.cache_max_mb == 512, "default cache budget");
    CHECK(cfg.fade_ms == 250, "default fade");
}

static void test_config_multiline(void) {
    char path[] = "/tmp/pelt-config-multiline-XXXXXX";
    int fd = mkstemp(path);
    pelt_config_t cfg;
    FILE *f;
    CHECK(fd >= 0, "mkstemp");
    f = fdopen(fd, "w");
    fprintf(f, "[pause]\nblocklist = [\n  \"obs\",\n  'steam',\n]\n"
               "[transcode]\ncache_max_mb = 128\n"
               "[unknown]\nkey = 1\n");
    fclose(f);
    pelt_config_defaults(&cfg);
    CHECK(pelt_config_load(&cfg, path) == 0, "multiline config loads");
    CHECK(cfg.blocklist_count == 2, "multiline blocklist count");
    CHECK(strcmp(cfg.blocklist[0], "obs") == 0, "multiline blocklist 0");
    CHECK(strcmp(cfg.blocklist[1], "steam") == 0, "multiline blocklist 1");
    CHECK(cfg.cache_max_mb == 128, "cache budget parsed");
    unlink(path);
}

static void test_config_load(void) {
    char path[] = "/tmp/pelt-config-test-XXXXXX";
    int fd = mkstemp(path);
    pelt_config_t cfg;
    FILE *f;
    CHECK(fd >= 0, "mkstemp");
    f = fdopen(fd, "w");
    fprintf(f, "# comment\n[pause]\nfullscreen = false\noccupied_workspace = no\n"
               "battery_poster = false\nbattery_mode = \"pause\"\n"
               "blocklist = [obs, steam]\n[loops]\nmode = \"on\"\n[transcode]\ngif_fps = 15\ngif_crf = 23\n"
               "[render]\nfade_ms = 100\n");
    fclose(f);
    pelt_config_defaults(&cfg);
    CHECK(pelt_config_load(&cfg, path) == 0, "config load");
    CHECK(!cfg.pause_fullscreen, "parse fullscreen false");
    CHECK(!cfg.pause_occupied_workspace, "parse occupied false");
    CHECK(!cfg.battery_poster, "parse battery poster false");
    CHECK(strcmp(cfg.battery_mode, "pause") == 0, "parse battery mode");
    CHECK(strcmp(cfg.loops_mode, "on") == 0, "parse loops mode");
    CHECK(cfg.gif_fps == 15, "parse gif fps");
    CHECK(cfg.gif_crf == 23, "parse gif crf");
    CHECK(cfg.fade_ms == 100, "parse fade");
    CHECK(cfg.blocklist_count == 2, "parse blocklist count");
    CHECK(strcmp(cfg.blocklist[0], "obs") == 0, "parse blocklist 0");
    CHECK(strcmp(cfg.blocklist[1], "steam") == 0, "parse blocklist 1");
    unlink(path);
}

static void test_loops_mode(void) {
    char path[] = "/tmp/pelt-loops-mode-XXXXXX";
    int fd = mkstemp(path);
    pelt_config_t cfg;
    FILE *f;
    CHECK(fd >= 0, "mkstemp loops mode");
    pelt_config_defaults(&cfg);
    CHECK(pelt_loops_should_play(&cfg, false, false), "auto plays on AC");
    CHECK(!pelt_loops_should_play(&cfg, false, true), "auto pauses on battery");
    CHECK(!pelt_loops_should_play(&cfg, true, false), "auto respects animations off");

    f = fdopen(fd, "w");
    fprintf(f, "[loops]\nmode = \"on\"\n");
    fclose(f);
    CHECK(pelt_config_load(&cfg, path) == 0, "loops mode on loads");
    CHECK(pelt_loops_should_play(&cfg, false, false), "on plays on AC");
    CHECK(pelt_loops_should_play(&cfg, false, true), "on plays on battery");
    CHECK(!pelt_loops_should_play(&cfg, true, true), "on respects animations off");

    f = fopen(path, "w");
    fprintf(f, "[loops]\nmode = \"off\"\n");
    fclose(f);
    CHECK(pelt_config_load(&cfg, path) == 0, "loops mode off loads");
    CHECK(!pelt_loops_should_play(&cfg, false, false), "off stays on still on AC");
    CHECK(!pelt_loops_should_play(&cfg, false, true), "off stays on still on battery");

    f = fopen(path, "w");
    fprintf(f, "[loops]\nmode = \"bogus\"\n");
    fclose(f);
    CHECK(pelt_config_load(&cfg, path) != 0, "invalid loops mode fails");
    CHECK(strcmp(cfg.loops_mode, "off") == 0, "failed reload preserves loops mode");
    unlink(path);
}

static void test_theme_loop_for(void) {
    char dir[] = "/tmp/pelt-loop-test-XXXXXX", path[512], loop[512];
    FILE *f;
    CHECK(mkdtemp(dir) != NULL, "mkdtemp");
    snprintf(path, sizeof(path), "%s/loops", dir);
    mkdir(path, 0700);
    snprintf(path, sizeof(path), "%s/loops/road.mp4", dir);
    f = fopen(path, "w");
    fclose(f);
    snprintf(path, sizeof(path), "%s/road.webp", dir);
    CHECK(pelt_theme_loop_for(path, loop, sizeof(loop)) == 0, "a still finds its loop");
    snprintf(path, sizeof(path), "%s/loops/road.mp4", dir);
    CHECK(strcmp(loop, path) == 0, "the loop is loops/<stem>.mp4 beside the still");
    snprintf(path, sizeof(path), "%s/sky.webp", dir);
    CHECK(pelt_theme_loop_for(path, loop, sizeof(loop)) != 0, "a still without a loop finds none");
    snprintf(path, sizeof(path), "%s/loops/road.mp4", dir);
    unlink(path);
    snprintf(path, sizeof(path), "%s/loops", dir);
    rmdir(path);
    rmdir(dir);
}

static void test_shell_reply_accepted(void) {
    CHECK(peltd_shell_reply_accepted("ok"), "ok is accepted");
    CHECK(peltd_shell_reply_accepted("ok\n"), "ok with newline is accepted");
    CHECK(peltd_shell_reply_accepted(" ok \r\n"), "ok with whitespace is accepted");
    CHECK(peltd_shell_reply_accepted(""), "empty reply is accepted");
    CHECK(peltd_shell_reply_accepted(NULL), "null reply is accepted");
    CHECK(!peltd_shell_reply_accepted("unknown"), "unknown is rejected");
    CHECK(!peltd_shell_reply_accepted("unknown\n"), "unknown with newline is rejected");
    CHECK(!peltd_shell_reply_accepted("error"), "error is rejected");
}

int main(void) {
    test_kind();
    test_trim();
    test_config_defaults();
    test_config_load();
    test_config_multiline();
    test_loops_mode();
    test_theme_loop_for();
    test_shell_reply_accepted();
    if (failures == 0) {
        printf("all unit tests passed\n");
        return 0;
    }
    printf("%d failures\n", failures);
    return 1;
}
