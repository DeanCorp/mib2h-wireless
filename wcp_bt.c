/*
 * wcp_bt.c - wireless CarPlay, step 1: the talk over Bluetooth (TEST ONLY).
 *
 * Started by wlaa_start.sh when CarPlay is switched on. It first asks the
 * unit's Apple chip for its certificate; without an answer it ends and the car
 * offers nothing. Then it listens on 127.0.0.1 for wcp_bridge.h (in btstack),
 * and for each iPhone that opens the iAP2 channel it:
 *   1. brings up the iAP2 link,
 *   2. says who the car is (IdentificationInformation),
 *   3. proves it with the Apple chip (certificate, signed challenge),
 *   4. gives the hotspot's name, password and channel when the iPhone asks.
 * That is the whole step: nothing receives CarPlay's picture over Wi-Fi yet, so
 * the iPhone joins the hotspot at most. No session is started (no 0x4301).
 *
 * Link, messages, identification and chip access: iap2/ (GPL-3.0-or-later,
 * chrzanowy/mhi2-wireless-carplay). Log: /tmp/wcp.log. The hotspot's name and
 * password, Bluetooth addresses, the serial number, certificate and signatures
 * are never logged.
 */
#include <stddef.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdarg.h>
#include <stdint.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <time.h>
#include <unistd.h>
#include "wlaa_ap.h"
#include "wlaa_uap.h"
#include "iap2/iap2_auth.h"
#include "iap2/iap2_ident.h"
#include "iap2/iap2_link.h"
#include "iap2/mfi_signer.h"
#include "iap2/wlcp_log.h"

#ifndef WLAA_DIR
#define WLAA_DIR "/tmp"
#endif
#ifndef IAP2_CFG
#define IAP2_CFG "/etc/mm/iap2.cfg"
#endif
#define PORT    57342
#define STATUS  WLAA_DIR "/wcp.status"
#define LOG_CAP (256 * 1024)

void wlcp_log(int level, const char *fmt, ...)
{
    char line[400];
    struct timespec t;
    struct stat st;
    va_list ap;
    int n, fd;
    if (level > WL_INFO) return;
    clock_gettime(CLOCK_MONOTONIC, &t);
    n = snprintf(line, sizeof line, "[%5ld.%03ld] ", (long)t.tv_sec, t.tv_nsec / 1000000);
    va_start(ap, fmt); n += vsnprintf(line + n, sizeof line - n - 1, fmt, ap); va_end(ap);
    if (n > (int)sizeof line - 2) n = sizeof line - 2;
    line[n++] = '\n';
    if (stat(WLAA_DIR "/wcp.log", &st) == 0 && st.st_size > LOG_CAP) return;
    fd = open(WLAA_DIR "/wcp.log", O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0) return;
    if (write(fd, line, n) < 0) { /* nothing to do */ }
    close(fd);
}
#define lg(...) wlcp_log(WL_INFO, __VA_ARGS__)

static void put_file(const char *path, const char *text)
{
    int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) return;
    if (write(fd, text, strlen(text)) < 0) { /* nothing to do */ }
    close(fd);
}
static void result(const char *text)
{
    char b[200];
    lg("RESULT: %s", text);
    snprintf(b, sizeof b, "%s\n", text);
    put_file(STATUS, b);
}

/* ---- who the car is ------------------------------------------------------- */
/* name, model and maker as the unit's own cable driver gives them; the serial
 * number is our own (WL + the Bluetooth address), so that the iPhone does not
 * mix this up with CarPlay over the cable. */
static void cfg_line(const char *l, const char *key, char *out, size_t cap)
{
    size_t n = strlen(key), len;
    if (strncmp(l, key, n) != 0 || l[n] != '=') return;
    l += n + 1; len = strcspn(l, "\r\n");
    if (len == 0 || len >= cap) return;
    memcpy(out, l, len); out[len] = 0;
}

static int who_we_are(iap2_ident *d)
{
    static const uint16_t recv_ids[] = { 0x4300, IAP2_ID_REQUEST_ACC_WIFI_CONFIG, 0x4E09, 0x4E0A, 0x4E0B, 0x4E0C, 0x4E0D, 0x4E0E };
    char l[200];
    unsigned m[6], i;
    FILE *f;
    memset(d, 0, sizeof *d);
    strcpy(d->name, "VOLKSWAGEN"); strcpy(d->model, "MIB2"); strcpy(d->manufacturer, "HARMAN");
    strcpy(d->firmware, "1.0.0"); strcpy(d->hardware, "1.0.0");
    f = fopen(IAP2_CFG, "r");
    if (f) {
        int in = 0;
        while (fgets(l, sizeof l, f)) {
            if (l[0] == '[') in = strncmp(l, "[accessory]", 11) == 0;
            if (!in) continue;
            cfg_line(l, "name", d->name, sizeof d->name);
            cfg_line(l, "model", d->model, sizeof d->model);
            cfg_line(l, "manufacturer", d->manufacturer, sizeof d->manufacturer);
        }
        fclose(f);
    }
    l[0] = 0;
    f = fopen(WLAA_DIR "/wcp.bt", "r");
    if (f) { if (!fgets(l, sizeof l, f)) l[0] = 0; fclose(f); }
    if (sscanf(l, "%2x:%2x:%2x:%2x:%2x:%2x", &m[0], &m[1], &m[2], &m[3], &m[4], &m[5]) != 6) return 0;
    snprintf(d->serial, sizeof d->serial, "WL%02X%02X%02X%02X%02X%02X", m[0], m[1], m[2], m[3], m[4], m[5]);
    d->sent[d->n_sent++] = IAP2_ID_ACC_WIFI_CONFIG;
    d->sent[d->n_sent++] = 0x4301;
    for (i = 0; i < sizeof recv_ids / sizeof recv_ids[0]; i++) d->recv[d->n_recv++] = recv_ids[i];
    d->has_power = d->has_current = 1; d->max_current = 20;     /* power source 0: none */
    strcpy(d->cur_lang, "en"); strcpy(d->sup_lang[0], "en"); d->n_sup_lang = 1;
    d->bt.present = d->wifi.present = 1;
    d->bt.id = 1; d->wifi.id = 2;
    strcpy(d->bt.name, "Bluetooth"); strcpy(d->wifi.name, "Wi-Fi");
    d->bt.iap2 = d->wifi.iap2 = d->bt.dup_params = d->wifi.dup_params = 1;
    d->bt.has_mac = 1;
    for (i = 0; i < 6; i++) d->bt.mac[i] = (uint8_t)m[i];
    d->wifi.carplay = 1;
    return 1;
}

/* ---- one iPhone ------------------------------------------------------------ */
struct phone {
    int fd, end, rejected, told;
    uint64_t now;
    iap2_link link;
    iap2_auth auth;
    uint8_t out[8192];
};

static void to_phone(void *ctx, const uint8_t *d, size_t n)
{
    struct phone *p = ctx;
    int tries = 0;
    while (n && !p->end) {
        ssize_t k = send(p->fd, d, n, 0);
        if (k > 0) { d += k; n -= (size_t)k; continue; }
        if (k < 0 && (errno == EINTR || errno == EAGAIN) && tries++ < 100) { struct timeval tv = { 0, 20000 }; select(0, NULL, NULL, NULL, &tv); continue; }
        p->end = 1;
    }
}

static void say(struct phone *p, int n, const char *what)
{
    int rc = n > 0 ? iap2_link_send_control(&p->link, p->out, (size_t)n, p->now) : -99;
    lg("we send %s: %s", what, rc == 0 ? "ok" : "FAILED");
    if (rc != 0) { lg("  (%d bytes, code %d)", n, rc); p->end = 1; }
}

static void give_wifi(struct phone *p)
{
    struct wlaa_ap a;
    struct uap_radio r;
    iap2_wifi_cfg w;
    if (!ap_read(AP_CFG, &a)) {
        result("The iPhone asked for the hotspot, but its details are missing. Is the hotspot on?");
        memset(&a, 0, sizeof a);
        return;
    }
    memset(&w, 0, sizeof w);
    strcpy(w.ssid, a.ssid); strcpy(w.passphrase, a.key);
    /* the channel it really runs on: the file may say 0 (automatic), and the car's own Wi-Fi can move it */
    if (uap_radio_get(&r) && r.channel > 0) a.channel = r.channel;
    w.security = IAP2_SEC_WPA2; w.channel = (uint8_t)a.channel;
    lg("hotspot channel %d", a.channel);
    say(p, iap2_wifi_build_reply(&w, p->out, sizeof p->out), "the hotspot's details (not logged)");
    memset(&w, 0, sizeof w); memset(&a, 0, sizeof a); memset(p->out, 0, 256);
    p->told = 1;
    if (!p->end) result("STEP 1 WORKS: the iPhone knows the car and has the hotspot's details");
}

static void on_data(void *ctx, uint8_t session, const uint8_t *d, size_t n)
{
    struct phone *p = ctx;
    iap2_msg_view m;
    iap2_ident id;
    size_t len = 0;
    if (p->end) return;
    if (!p->link.have_control || session != p->link.control_id) { lg("data on session %u, %u bytes", session, (unsigned)n); return; }
    if (iap2_msg_parse(d, n, &m) != 0) { lg("message not understood, %u bytes", (unsigned)n); return; }
    switch (m.id) {
    case IAP2_ID_START_IDENTIFICATION:
        if (!who_we_are(&id)) { result("The car's Bluetooth address is missing: cannot identify"); p->end = 1; return; }
        say(p, iap2_ident_build(&id, p->out, sizeof p->out), "who we are");
        return;
    case IAP2_ID_IDENTIFICATION_ACCEPTED:
        result("the iPhone accepts who we are");
        return;
    case IAP2_ID_IDENTIFICATION_REJECTED: {
        const uint8_t *c = m.params;
        iap2_param q;
        while (iap2_param_next(&c, m.params + m.params_len, &q) == 1) lg("  refused: item %u, %u bytes", q.id, (unsigned)q.len);
        result("THE IPHONE REFUSES WHO WE ARE: see the log");
        if (p->rejected++) p->end = 1;
        return;
    }
    case IAP2_ID_REQUEST_ACC_WIFI_CONFIG:
        lg("the iPhone asks for the hotspot");
        give_wifi(p);
        return;
    case 0x4300: {
        iap2_param g, v;
        uint8_t on = 0;
        if (iap2_param_find(m.params, m.params_len, 1, &g) == 1 && iap2_param_find(g.data, g.len, 0, &v) == 1) iap2_param_u8(&v, &on);
        lg("the iPhone says CarPlay over Wi-Fi is %s", on ? "available" : "not available");
        return;
    }
    }
    switch (iap2_auth_handle(&p->auth, &m, p->out, sizeof p->out, &len)) {
    case IAP2_AUTH_REPLY:
        say(p, (int)len, m.id == IAP2_ID_REQUEST_AUTH_CERTIFICATE ? "the Apple chip's certificate" : "the signed challenge");
        return;
    case IAP2_AUTH_DONE_OK: result("the iPhone accepts the Apple chip"); return;
    case IAP2_AUTH_DONE_FAIL: result("THE IPHONE REFUSES THE APPLE CHIP'S ANSWER"); p->end = 1; return;
    case IAP2_AUTH_ERROR: result("THE APPLE CHIP DID NOT SIGN: see the log"); p->end = 1; return;
    default: break;
    }
    lg("message %04x, %u bytes", m.id, (unsigned)m.params_len);
}

static void on_state(void *ctx, iap2_link_state st, int why)
{
    struct phone *p = ctx;
    lg("link: %s (reason %d)", st == IAP2_LINK_UP ? "up" : st == IAP2_LINK_DEAD ? "ended" : st == IAP2_LINK_SLEEP ? "asleep" : "starting", why);
    if (st == IAP2_LINK_DEAD) p->end = 1;
}

static void serve(int fd, const iap2_signer *signer)
{
    static struct phone p;
    iap2_link_params prm;
    iap2_link_cb cb = { &p, to_phone, on_data, on_state };
    uint8_t b[4096];
    uint64_t t0;
    int syn = 0;
    memset(&p, 0, sizeof p);
    p.fd = fd; p.now = t0 = wl_mono_ms();
    iap2_link_bt_params(&prm);
    iap2_auth_init(&p.auth, signer, 0);
    if (iap2_link_init(&p.link, &prm, &cb, (uint8_t)(t0 & 0xff)) != 0) { lg("no memory for the link"); return; }
    lg("an iPhone is on the channel");
    iap2_link_detect_start(&p.link, p.now);
    while (!p.end) {
        int left = iap2_link_poll(&p.link, p.now = wl_mono_ms());
        struct timeval tv;
        fd_set r;
        if (iap2_link_get_state(&p.link) != IAP2_LINK_UP) {
            if (!syn && p.now - t0 > 2000 && iap2_link_get_state(&p.link) == IAP2_LINK_IDLE) { syn = 1; iap2_link_start(&p.link, p.now); continue; }
            if (p.now - t0 > 20000) { result("The iPhone opened the channel but does not talk"); break; }
            if (left < 0 || left > 200) left = 200;
        }
        if (left < 0 || left > 1000) left = 1000;
        tv.tv_sec = left / 1000; tv.tv_usec = left % 1000 * 1000;
        FD_ZERO(&r); FD_SET(fd, &r);
        if (select(fd + 1, &r, NULL, NULL, &tv) > 0) {
            ssize_t k = recv(fd, b, sizeof b, 0);
            if (k == 0) { lg("the iPhone has left"); break; }
            if (k < 0) { if (errno == EINTR || errno == EAGAIN) continue; break; }
            iap2_link_input(&p.link, b, (size_t)k, p.now = wl_mono_ms());
        }
    }
    memset(b, 0, sizeof b);
    iap2_link_free(&p.link);
    lg("finished with this iPhone%s", p.told ? "" : ", it never got the hotspot's details");
}

#ifndef WCP_HOST_TEST
int main(void)
{
    static mfi_signer chip;
    static uint8_t cert[IAP2_AUTH_CERT_MAX];
    struct sockaddr_in a;
    mfi_dev dev;
    mfi_params mp;
    iap2_signer signer;
    size_t n = 0;
    int s, one = 1, i;
    char port[16];
    setsid();
    signal(SIGPIPE, SIG_IGN); signal(SIGHUP, SIG_IGN);
    for (i = 3; i < 64; i++) close(i);
    unlink(WLAA_DIR "/wcp.ready");
    lg("wireless CarPlay, step 1 (%s %s)", __DATE__, __TIME__);
    mfi_default_params(&mp);
    if (mfi_i2c_qnx_open_dev(&dev, "/dev/i2c8", 0x11) != 0) return 1;
    mfi_signer_init(&chip, &dev, &mp);
    signer = mfi_signer_iface(&chip);
    if (signer.get_certificate(signer.ctx, cert, sizeof cert, &n) != 0 || n < 100) {
        result("THE APPLE CHIP DOES NOT ANSWER: CarPlay is not offered");
        return 1;
    }
    lg("the Apple chip answers: certificate of %u bytes", (unsigned)n);
    s = socket(AF_INET, SOCK_STREAM, 0);
    memset(&a, 0, sizeof a);
    a.sin_family = AF_INET; a.sin_port = htons(PORT); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (s < 0 || setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one) != 0 ||
        bind(s, (struct sockaddr *)&a, sizeof a) != 0 || listen(s, 2) != 0) {
        result("cannot listen for the Bluetooth half");
        return 1;
    }
    result("Apple chip ok, waiting for an iPhone");
    snprintf(port, sizeof port, "%d\n", PORT);
    put_file(WLAA_DIR "/wcp.ready", port);
    for (;;) {
        int c = accept(s, NULL, NULL);
        if (c < 0) { sleep(1); continue; }
        serve(c, &signer);
        close(c);
    }
}
#endif
