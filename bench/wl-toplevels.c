
/* wl-toplevels: list Wayland toplevels via zwlr_foreign_toplevel_manager_v1.
 * Output: "<app_id>\t<title>\t<flags>" where flags: A=activated, m=minimized,
 * M=maximized, F=fullscreen.  phoc (wlroots) supports the protocol.
 * Build: wayland-scanner client-header wlr-foreign-toplevel-management-unstable-v1.xml wlr-ftm-client.h
 *        wayland-scanner private-code  wlr-foreign-toplevel-management-unstable-v1.xml wlr-ftm-protocol.c
 *        gcc -O2 -o wl-toplevels wl-toplevels.c wlr-ftm-protocol.c -lwayland-client
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wayland-client.h>
#include "wlr-ftm-client.h"

#define MAXROWS 64
struct row {
    struct zwlr_foreign_toplevel_handle_v1 *h;
    char app_id[128];
    char title[256];
    unsigned activated, minimized, maximized, fullscreen;
};

static struct row rows[MAXROWS];
static int nrows = 0;
static struct zwlr_foreign_toplevel_manager_v1 *mgr;
static int done = 0;

static void h_title(void *d, struct zwlr_foreign_toplevel_handle_v1 *h, const char *t) {
    struct row *r = d; snprintf(r->title, sizeof r->title, "%s", t ? t : "");
}
static void h_app_id(void *d, struct zwlr_foreign_toplevel_handle_v1 *h, const char *a) {
    struct row *r = d; snprintf(r->app_id, sizeof r->app_id, "%s", a ? a : "");
}
static void h_state(void *d, struct zwlr_foreign_toplevel_handle_v1 *h, struct wl_array *st) {
    struct row *r = d;
    r->activated = r->minimized = r->maximized = r->fullscreen = 0;
    uint32_t *p;
    for (p = st->data; (void *)p < st->data + st->size; p++) {
        switch (*p) {
        case ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_MAXIMIZED: r->maximized = 1; break;
        case ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_MINIMIZED: r->minimized = 1; break;
        case ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_ACTIVATED: r->activated = 1; break;
        case ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_FULLSCREEN: r->fullscreen = 1; break;
        }
    }
}
static void h_done(void *d, struct zwlr_foreign_toplevel_handle_v1 *h) {}
static void h_closed(void *d, struct zwlr_foreign_toplevel_handle_v1 *h) {
    struct row *r = d; r->app_id[0] = 0; r->title[0] = 0;
}
static void h_parent(void *d, struct zwlr_foreign_toplevel_handle_v1 *h, struct zwlr_foreign_toplevel_handle_v1 *p) {}
static void h_oe(void *d, struct zwlr_foreign_toplevel_handle_v1 *h, struct wl_output *o) {}
static void h_ol(void *d, struct zwlr_foreign_toplevel_handle_v1 *h, struct wl_output *o) {}

static const struct zwlr_foreign_toplevel_handle_v1_listener h_listener = {
    .title = h_title, .app_id = h_app_id, .output_enter = h_oe, .output_leave = h_ol,
    .state = h_state, .done = h_done, .closed = h_closed, .parent = h_parent,
};

static void m_toplevel(void *d, struct zwlr_foreign_toplevel_manager_v1 *m, struct zwlr_foreign_toplevel_handle_v1 *h) {
    if (nrows >= MAXROWS) return;
    struct row *r = &rows[nrows++];
    r->h = h; r->app_id[0] = 0; r->title[0] = 0;
    zwlr_foreign_toplevel_handle_v1_add_listener(h, &h_listener, r);
}
static void m_finished(void *d, struct zwlr_foreign_toplevel_manager_v1 *m) { done = 1; }

static const struct zwlr_foreign_toplevel_manager_v1_listener m_listener = {
    .toplevel = m_toplevel, .finished = m_finished,
};

static void reg_global(void *d, struct wl_registry *reg, uint32_t name, const char *iface, uint32_t ver) {
    if (strcmp(iface, zwlr_foreign_toplevel_manager_v1_interface.name) == 0) {
        mgr = wl_registry_bind(reg, name, &zwlr_foreign_toplevel_manager_v1_interface, ver < 3 ? ver : 3);
        zwlr_foreign_toplevel_manager_v1_add_listener(mgr, &m_listener, NULL);
    }
}
static void reg_remove(void *d, struct wl_registry *reg, uint32_t name) {}

static const struct wl_registry_listener reg_listener = { .global = reg_global, .global_remove = reg_remove };

int main(int argc, char **argv) {
    struct wl_display *dpy = wl_display_connect(NULL);
    if (!dpy) { fprintf(stderr, "no wayland display\n"); return 1; }
    struct wl_registry *reg = wl_display_get_registry(dpy);
    wl_registry_add_listener(reg, &reg_listener, NULL);
    wl_display_roundtrip(dpy);
    wl_display_roundtrip(dpy);
    if (!mgr) { fprintf(stderr, "no foreign-toplevel-manager\n"); return 2; }
    for (int i = 0; i < 4; i++) wl_display_roundtrip(dpy);
    if (argc > 2 && strcmp(argv[1], "close") == 0) {
        for (int i = 0; i < nrows; i++) {
            struct row *r = &rows[i];
            if (strcmp(r->app_id, argv[2]) == 0)
                zwlr_foreign_toplevel_handle_v1_close(r->h);
        }
        wl_display_roundtrip(dpy);
        return 0;
    }
    for (int i = 0; i < nrows; i++) {
        struct row *r = &rows[i];
        if (!r->app_id[0]) continue;
        printf("%s\t%s\t%s%s%s%s\n", r->app_id, r->title,
               r->activated ? "A" : "", r->minimized ? "m" : "",
               r->maximized ? "M" : "", r->fullscreen ? "F" : "");
    }
    return 0;
}
