/* Bench probe: inject a tap/swipe/long-press on the Beluga touchscreen.
 * usage: touchgest X1 Y1 X2 Y2 DURATION_MS [HOLD_END_MS]
 *        touchgest watch         wait for a real finger or button, then exit
 *        touchgest button CODE   press and release the PMIC button CODE
 * Coordinates are panel pixels (x 0-319, y 0-359). Equal start and end
 * points make a tap (short DURATION_MS) or a long press (long HOLD_END_MS). */
#include <fcntl.h>
#include <linux/input.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* Marks our own touches, so that "watch" can tell them from a finger. */
#define TRACKING_ID 88
/* Exists while "button" presses, for the same reason. */
#define OWN_PRESS "/tmp/watch-regress-press"

static int fd;

static void ev(int type, int code, int value)
{
    struct input_event e;
    memset(&e, 0, sizeof(e));
    e.type = type;
    e.code = code;
    e.value = value;
    if (write(fd, &e, sizeof(e)) != sizeof(e))
        perror("write");
}

static void move(int x, int y)
{
    ev(EV_ABS, ABS_MT_POSITION_X, x);
    ev(EV_ABS, ABS_MT_POSITION_Y, y);
    ev(EV_SYN, SYN_REPORT, 0);
}

static int watch(void)
{
    static const char *const nodes[] = {
        "/dev/input/event0", "/dev/input/event1", "/dev/input/event2"
    };
    struct pollfd p[3];
    struct input_event e;

    for (int i = 0; i < 3; ++i) {
        p[i].fd = open(nodes[i], O_RDONLY);
        p[i].events = POLLIN;
        if (p[i].fd < 0) { perror(nodes[i]); return 1; }
    }
    while (poll(p, 3, -1) > 0) {
        for (int i = 0; i < 3; ++i) {
            if (!p[i].revents)
                continue;
            if (read(p[i].fd, &e, sizeof(e)) != sizeof(e)) {
                perror(nodes[i]);
                return 1;
            }
            if (e.type == EV_KEY && e.code != BTN_TOUCH
                && access(OWN_PRESS, F_OK))
                return 0;
            if (e.type == EV_ABS && e.code == ABS_MT_TRACKING_ID
                && e.value >= 0 && e.value != TRACKING_ID)
                return 0;
        }
    }
    perror("poll");
    return 1;
}

static int button(int code)
{
    int own = open(OWN_PRESS, O_CREAT | O_WRONLY, 0600);

    if (own >= 0)
        close(own);
    fd = open("/dev/input/event0", O_RDWR);
    if (fd < 0) { perror("open"); return 1; }
    for (int down = 1; down >= 0; --down) {
        ev(EV_KEY, code, down);
        ev(EV_SYN, SYN_REPORT, 0);
        usleep(80000);
    }
    unlink(OWN_PRESS);
    return 0;
}

int main(int argc, char **argv)
{
    if (argc == 2 && !strcmp(argv[1], "watch"))
        return watch();
    if (argc == 3 && !strcmp(argv[1], "button"))
        return button(atoi(argv[2]));
    if (argc < 6) {
        fprintf(stderr, "usage: %s X1 Y1 X2 Y2 DURATION_MS [HOLD_END_MS]\n",
                argv[0]);
        return 2;
    }
    int x1 = atoi(argv[1]), y1 = atoi(argv[2]);
    int x2 = atoi(argv[3]), y2 = atoi(argv[4]);
    int dur = atoi(argv[5]);
    int hold = argc > 6 ? atoi(argv[6]) : 0;

    fd = open("/dev/input/event1", O_RDWR);
    if (fd < 0) { perror("open"); return 1; }

    ev(EV_ABS, ABS_MT_SLOT, 0);
    ev(EV_ABS, ABS_MT_TRACKING_ID, TRACKING_ID);
    /* The kernel drops a position equal to the last touch, and a shell started
     * since then has never seen it: always send a different one first. */
    ev(EV_ABS, ABS_MT_POSITION_X, x1 + 1);
    ev(EV_ABS, ABS_MT_POSITION_Y, y1 + 1);
    move(x1, y1);
    int steps = dur / 16 > 0 ? dur / 16 : 1;
    for (int i = 1; i <= steps; ++i) {
        usleep(16000);
        move(x1 + (x2 - x1) * i / steps, y1 + (y2 - y1) * i / steps);
    }
    for (int t = 0; t < hold; t += 40)
        usleep(40000);
    ev(EV_ABS, ABS_MT_SLOT, 0);
    ev(EV_ABS, ABS_MT_TRACKING_ID, -1);
    ev(EV_SYN, SYN_REPORT, 0);
    close(fd);
    return 0;
}
