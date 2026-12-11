#include "../src/render/render_ipc.c"

#define CHECK(x) do { if (!(x)) { fprintf(stderr, "%s:%d: %s\n", __FILE__, __LINE__, #x); exit(1); } } while (0)

struct pelt_mpv { bool muted; bool stopped; bool paused; int resumes; };
struct pelt_still { int result; };
struct pelt_feed { bool active; bool has_clients; };
static pelt_app_t app;
static int render_requests;
static bool still_busy = true;
static int reload_width;
static int reload_height;
static bool cancelled;

pelt_app_t *pelt_app_get(void) { return &app; }
void pelt_app_request_render(void) { render_requests++; }
void pelt_feed_start(struct pelt_feed *feed) { feed->active = true; }
void pelt_feed_stop(struct pelt_feed *feed) { feed->active = false; }
bool pelt_feed_has_clients(struct pelt_feed *feed) { return feed && feed->has_clients; }
void pelt_mpv_set_muted(struct pelt_mpv *mpv, bool muted) { mpv->muted = muted; }
void pelt_mpv_set_paused(struct pelt_mpv *mpv, bool paused) {
    mpv->paused = paused;
    if (!paused) mpv->resumes++;
}
void pelt_mpv_stop(struct pelt_mpv *mpv) { mpv->stopped = true; }
void pelt_still_unload(struct pelt_still *still) { (void)still; }
void pelt_still_cancel(struct pelt_still *still) { cancelled = true; still->result = 0; }
bool pelt_still_busy(struct pelt_still *still) { (void)still; return still_busy; }
int pelt_still_poll(struct pelt_still *still) { return still->result; }
bool pelt_still_has_image(struct pelt_still *still) { (void)still; return true; }
const char *pelt_still_path(struct pelt_still *still) { (void)still; return "/still.png"; }
int pelt_still_decoded_max(struct pelt_still *still, int *w, int *h) {
    (void)still; *w = 1280; *h = 720; return 0;
}
void pelt_wayland_outputs_max_size(struct pelt_wayland *wl, int *w, int *h) {
    (void)wl; *w = 3840; *h = 2160;
}
int pelt_still_start(struct pelt_still *still, const char *path, int w, int h) {
    (void)still; (void)path; reload_width = w; reload_height = h; return 0;
}

int main(void) {
    struct pelt_mpv mpv = {.muted = true};
    struct pelt_still still = {0};
    struct pelt_feed feed = {.active = true};
    struct pelt_render_ipc ipc = {.pending_client = -1};
    app.mpv = &mpv;
    app.still = &still;
    app.feed = &feed;
    app.feeding = true;
    strcpy(ipc.pending_path, "/still.png");

    pelt_render_ipc_poll_still(&ipc);
    CHECK(app.feeding && feed.active && mpv.muted && !mpv.stopped && render_requests == 0);
    still.result = -1;
    pelt_render_ipc_poll_still(&ipc);
    CHECK(app.feeding && feed.active && mpv.muted && !mpv.stopped && render_requests == 0);
    still.result = 1;
    strcpy(ipc.pending_path, "/still.png");
    pelt_render_ipc_poll_still(&ipc);
    CHECK(!app.feeding && !feed.active && !mpv.muted && mpv.stopped && render_requests == 1);
    CHECK(strcmp(app.current_path, "/still.png") == 0 && strcmp(app.current_kind, "still") == 0);
    stop_feed(&app);
    CHECK(render_requests == 1);
    puts("renderer feed-to-still transition checks passed");

    /* No feed clients can pause mpv without a desktop pause request. */
    app.feeding = feed.active = true;
    mpv.paused = true;
    stop_feed(&app);
    CHECK(!mpv.paused && !app.feeding && !feed.active);
    app.feeding = feed.active = true;
    app.paused = true;
    stop_feed(&app);
    CHECK(mpv.paused);

    /* Starting a feed with no clients and pausing or stopping an active feed
     * must not spuriously resume mpv. */
    mpv.paused = true;
    mpv.resumes = 0;
    feed.has_clients = false;
    start_feed(&app);
    CHECK(app.feeding && feed.active && mpv.paused && mpv.resumes == 0);
    pause_playback(&app);
    CHECK(!app.feeding && !feed.active && app.paused && mpv.paused && mpv.resumes == 0);
    feed.has_clients = true;
    start_feed(&app);
    CHECK(app.feeding && !mpv.paused && mpv.resumes == 1);
    mpv.paused = true;
    stop_feed_only(&app);
    CHECK(!app.feeding && !feed.active && mpv.resumes == 1);
    app.paused = false;

    /* Expired asynchronous loads cannot replace the previous image. */
    still.result = 1;
    strcpy(ipc.pending_path, "/late.png");
    ipc.pending_deadline_ms = pelt_ipc_now_ms() - 1;
    pelt_render_ipc_poll_still(&ipc);
    CHECK(cancelled && !*ipc.pending_path && *ipc.load_error);
    CHECK(strcmp(app.current_path, "/still.png") == 0);

    /* A late decode reply belongs to the original connection only. */
    int first[2], replacement[2];
    CHECK(socketpair(AF_UNIX, SOCK_STREAM, 0, first) == 0);
    ipc.clients[0].fd = -1;
    pelt_ipc_client_open(&ipc.clients[0], first[0]);
    ipc.pending_client = 0;
    ipc.pending_generation = ipc.clients[0].generation;
    client_remove(&ipc, 0);
    close(first[1]);
    CHECK(socketpair(AF_UNIX, SOCK_STREAM, 0, replacement) == 0);
    pelt_ipc_client_open(&ipc.clients[0], replacement[0]);
    pending_reply(&ipc, 1, NULL);
    char reply[64];
    CHECK(recv(replacement[1], reply, sizeof(reply), MSG_DONTWAIT) < 0 && errno == EAGAIN);
    ipc.pending_client = 0;
    ipc.pending_generation = ipc.clients[0].generation;
    pending_reply(&ipc, 1, NULL);
    CHECK(recv(replacement[1], reply, sizeof(reply), 0) > 0);
    client_remove(&ipc, 0);
    close(replacement[1]);
    puts("still replies follow connection generations");
    CHECK(!pelt_render_ipc_reload_still(&ipc));
    CHECK(reload_width == 0);
    still_busy = false;
    CHECK(pelt_render_ipc_reload_still(&ipc));
    CHECK(reload_width == 3840 && reload_height == 2160);
    puts("output growth retries after the current still decode");
    return 0;
}
