/* SPDX-License-Identifier: MIT */
/* Automated CapsLock-across-keymap-switch probe.
 *
 * 1. Creates a uinput keyboard and presses CapsLock -> compositor locks Caps.
 * 2. Reads the device's caps-lock LED (compositor -> libinput -> LED).
 * 3. Switches the keymap through zwp_virtual_keyboard_manager_v1 (send a key
 *    from a fresh virtual keyboard with its own keymap).
 * 4. Reads the LED again. Fixed cosmic-comp keeps it at 1; buggy clears it.
 * 5. Presses CapsLock again to confirm the LED is still live.
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <dirent.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <wayland-client.h>
#include <xkbcommon/xkbcommon.h>
#include "virtual-keyboard-unstable-v1-client-protocol.h"

#define DEV_NAME "vk caps probe"

static int uinput_fd = -1;
static char led_path[256];

static void emit(int fd, int type, int code, int val) {
    struct input_event ev;
    memset(&ev, 0, sizeof(ev));
    ev.type = type;
    ev.code = code;
    ev.value = val;
    if (write(fd, &ev, sizeof(ev)) < 0) perror("write uinput");
}

static void syn(int fd) {
    emit(fd, EV_SYN, SYN_REPORT, 0);
}

static int create_uinput(void) {
    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) { perror("open /dev/uinput"); return -1; }
    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    ioctl(fd, UI_SET_EVBIT, EV_LED);
    ioctl(fd, UI_SET_EVBIT, EV_SYN);
    ioctl(fd, UI_SET_KEYBIT, KEY_CAPSLOCK);
    ioctl(fd, UI_SET_KEYBIT, KEY_A);
    ioctl(fd, UI_SET_LEDBIT, LED_CAPSL);

    struct uinput_setup setup;
    memset(&setup, 0, sizeof(setup));
    setup.id.bustype = BUS_USB;
    setup.id.vendor = 0x1234;
    setup.id.product = 0x5678;
    strncpy(setup.name, DEV_NAME, UINPUT_MAX_NAME_SIZE - 1);
    if (ioctl(fd, UI_DEV_SETUP, &setup) < 0) { perror("UI_DEV_SETUP"); return -1; }
    if (ioctl(fd, UI_DEV_CREATE) < 0) { perror("UI_DEV_CREATE"); return -1; }
    return fd;
}

static int find_led_path(void) {
    for (int attempt = 0; attempt < 40; ++attempt) {
        DIR *dir = opendir("/sys/class/input");
        if (!dir) return -1;
        struct dirent *de;
        while ((de = readdir(dir)) != NULL) {
            if (strncmp(de->d_name, "input", 5) != 0) continue;
            char name_path[256], name[128] = {0};
            snprintf(name_path, sizeof(name_path), "/sys/class/input/%s/name", de->d_name);
            FILE *f = fopen(name_path, "r");
            if (!f) continue;
            if (fgets(name, sizeof(name), f)) {
                name[strcspn(name, "\n")] = 0;
            }
            fclose(f);
            if (strcmp(name, DEV_NAME) == 0) {
                snprintf(led_path, sizeof(led_path),
                         "/sys/class/leds/%s::capslock/brightness", de->d_name);
                closedir(dir);
                return access(led_path, R_OK) == 0 ? 0 : -1;
            }
        }
        closedir(dir);
        usleep(50000);
    }
    return -1;
}

static int read_led(void) {
    FILE *f = fopen(led_path, "r");
    if (!f) return -1;
    int v = -1;
    if (fscanf(f, "%d", &v) != 1) v = -1;
    fclose(f);
    return v;
}

static void caps_tap(void) {
    emit(uinput_fd, EV_KEY, KEY_CAPSLOCK, 1);
    syn(uinput_fd);
    emit(uinput_fd, EV_KEY, KEY_CAPSLOCK, 0);
    syn(uinput_fd);
}

/* ---- Wayland virtual keyboard ---- */
static struct zwp_virtual_keyboard_manager_v1 *mgr;
static struct wl_seat *seat;

static void reg_global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t v) {
    (void)d; (void)v;
    if (!strcmp(iface, zwp_virtual_keyboard_manager_v1_interface.name))
        mgr = wl_registry_bind(r, name, &zwp_virtual_keyboard_manager_v1_interface, 1);
    else if (!strcmp(iface, wl_seat_interface.name) && !seat)
        seat = wl_registry_bind(r, name, &wl_seat_interface, 7);
}
static void reg_remove(void *d, struct wl_registry *r, uint32_t n) { (void)d;(void)r;(void)n; }
static const struct wl_registry_listener rl = { reg_global, reg_remove };

static int keymap_switch_key(void) {
    struct wl_display *dpy = wl_display_connect(NULL);
    if (!dpy) { fprintf(stderr, "no wayland display\n"); return -1; }
    struct wl_registry *reg = wl_display_get_registry(dpy);
    wl_registry_add_listener(reg, &rl, NULL);
    if (wl_display_roundtrip(dpy) < 0 || !mgr || !seat) {
        fprintf(stderr, "virtual keyboard manager/seat missing\n");
        return -1;
    }
    struct zwp_virtual_keyboard_v1 *kbd =
        zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(mgr, seat);
    wl_display_roundtrip(dpy);

    struct xkb_context *ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    struct xkb_rule_names names = { .rules = NULL, .model = "pc105", .layout = "us",
                                    .variant = NULL, .options = NULL };
    struct xkb_keymap *km = xkb_keymap_new_from_names(ctx, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
    if (!km) { fprintf(stderr, "keymap build failed\n"); return -1; }
    char *str = xkb_keymap_get_as_string(km, XKB_KEYMAP_FORMAT_TEXT_V1);
    uint32_t len = (uint32_t)strlen(str) + 1;
    int fd = memfd_create("probe-keymap", 0);
    if (write(fd, str, len) != (ssize_t)len) { perror("memfd write"); return -1; }
    lseek(fd, 0, SEEK_SET);
    zwp_virtual_keyboard_v1_keymap(kbd, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, len);
    close(fd);
    wl_display_roundtrip(dpy);

    zwp_virtual_keyboard_v1_key(kbd, 1, KEY_LEFTSHIFT, 1);
    zwp_virtual_keyboard_v1_key(kbd, 2, KEY_LEFTSHIFT, 0);
    wl_display_flush(dpy);
    wl_display_roundtrip(dpy);

    zwp_virtual_keyboard_v1_destroy(kbd);
    wl_display_flush(dpy);
    wl_display_disconnect(dpy);
    return 0;
}

int main(void) {
    uinput_fd = create_uinput();
    if (uinput_fd < 0) return 1;
    usleep(300000);
    if (find_led_path() < 0) {
        fprintf(stderr, "capslock LED for %s not found\n", DEV_NAME);
        return 2;
    }
    printf("led_path=%s\n", led_path);

    int initial = read_led();
    printf("led_initial=%d\n", initial);
    if (initial != 0) {
        caps_tap();
        usleep(700000);
        initial = read_led();
        printf("led_normalized=%d\n", initial);
    }
    if (initial != 0) {
        fprintf(stderr, "could not normalize CapsLock to OFF; toggle it manually and rerun\n");
        return 5;
    }

    caps_tap();
    usleep(700000);
    int after_caps = read_led();
    printf("led_after_caps=%d\n", after_caps);

    if (keymap_switch_key() != 0) return 3;
    usleep(700000);
    int after_switch = read_led();
    printf("led_after_keymap_switch=%d\n", after_switch);

    caps_tap();
    usleep(700000);
    int after_second_caps = read_led();
    printf("led_after_second_caps=%d\n", after_second_caps);

    if (keymap_switch_key() != 0) return 4;
    usleep(700000);
    int after_off_switch = read_led();
    printf("led_after_off_switch=%d\n", after_off_switch);

    printf("RESULT: %s\n",
           (after_caps == 1 && after_switch == 1 &&
            after_second_caps == 0 && after_off_switch == 0)
               ? "PATCH_OK (CapsLock survives keymap switch in both directions)"
               : (after_caps == 1 && after_switch == 0)
                     ? "BUG_PRESENT (CapsLock cleared by keymap switch after ON)"
                     : (after_second_caps == 0 && after_off_switch == 1)
                           ? "BUG_PRESENT (CapsLock re-enabled by keymap switch after OFF)"
                           : "INCONCLUSIVE");

    ioctl(uinput_fd, UI_DEV_DESTROY);
    close(uinput_fd);
    return 0;
}
