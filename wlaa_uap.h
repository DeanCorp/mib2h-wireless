/* The running hotspot's channel and width, with the unit's own Wi-Fi tool
 * (uaputl), and a safe way to run a tool of the unit: it never keeps us longer
 * than the seconds given. Shared by wlaa_hotspot.c and the CarPlay helper.
 * Never sys_cfg_scan_channels here (rule of this project). */
#ifndef WLAA_UAP_H
#define WLAA_UAP_H
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/select.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#ifndef UAPUTL
#define UAPUTL "/mnt/app/armle/sbin/uaputl"
#endif
#ifndef UAP_WAIT
#define UAP_WAIT 5
#endif

/* Its answer's length, or -1 (not there, silent, or stopped by us). */
static int run_tool(char *const argv[], int wait_s, char *out, size_t cap)
{
    int p[2], st = 0, i, ok = 0;
    size_t n = 0;
    struct timespec t;
    long end;
    pid_t c;
    out[0] = 0;
    if (pipe(p) != 0) return -1;
    c = fork();
    if (c < 0) { close(p[0]); close(p[1]); return -1; }
    if (c == 0) {
        int nul = open("/dev/null", O_RDWR);
        dup2(nul, 0); dup2(p[1], 1); dup2(nul, 2);
        for (i = 3; i < 64; i++) close(i);
        execv(argv[0], argv);
        _exit(127);
    }
    close(p[1]);
    clock_gettime(CLOCK_MONOTONIC, &t);
    end = (long)t.tv_sec + wait_s;
    for (;;) {
        fd_set r;
        struct timeval tv = { 1, 0 };
        ssize_t k;
        clock_gettime(CLOCK_MONOTONIC, &t);
        if ((long)t.tv_sec >= end) break;
        FD_ZERO(&r); FD_SET(p[0], &r);
        if (select(p[0] + 1, &r, NULL, NULL, &tv) <= 0) continue;
        if (n >= cap - 1) break;
        k = read(p[0], out + n, cap - 1 - n);
        if (k <= 0) { ok = k == 0; break; }
        n += (size_t)k;
    }
    out[n] = 0;
    close(p[0]);
    if (!ok) kill(c, SIGKILL);
    if (waitpid(c, &st, 0) != c) return -1;
    if (ok && WIFEXITED(st) && WEXITSTATUS(st) == 127) return -1;
    return ok ? (int)n : -1;
}

static int uap(const char *cmd, const char *a, const char *b, char *out, size_t cap)
{
    char *v[] = { (char *)UAPUTL, (char *)cmd, (char *)a, (char *)b, NULL };
    return run_tool(v, UAP_WAIT, out, cap);
}

/* mode as the tool counts it: 1 automatic, 2 also the channel 4 above, 4 the one
 * 4 below (40 MHz); neither: 20 MHz. */
struct uap_radio { int channel, mode; };
static int uap_radio_get(struct uap_radio *r)
{
    char b[512], *p;
    r->channel = r->mode = -1;
    if (uap("sys_cfg_channel", NULL, NULL, b, sizeof b) <= 0) return 0;
    if ((p = strstr(b, "Channel = ")) == NULL) return 0;
    r->channel = atoi(p + 10);
    if (strstr(b, "no secondary channel")) r->mode = 0;
    else if (strstr(b, "secondary channel is above")) r->mode = 2;
    else if (strstr(b, "secondary channel is below")) r->mode = 4;
    else return 0;
    if (strstr(b, "= ACS")) r->mode |= 1;
    return r->channel >= 0 && r->channel <= 14;
}
#endif
