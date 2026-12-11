/*
 * aabt_probe.c - wireless Android Auto, Bluetooth step 1 (TEST ONLY).
 *
 * Preloaded into the factory btstack of MHI2_ER_VWG13_P4521 (MU1367,
 * btstack 1846503 bytes) by btstack_wrapper.sh. It adds an Android Auto
 * Wireless service (RFCOMM server + SDP record, UUID
 * 4de17a00-52cb-11e6-bdf4-0800200c9a66) to the car's Bluetooth, and when a
 * phone opens it, sends WifiStartRequest (the hotspot's address, port 5288)
 * and logs what the phone answers. It never sends the hotspot name or
 * password (that is step 2), so the phone stops after its WifiInfoRequest.
 *
 * Every address below was read from that one btstack (static, see
 * release/wireless_direct/BTSTACK_MAP.md). The first four instruction words
 * at each one are checked before anything is called; on any other btstack
 * the library logs one line and does nothing. It also does nothing unless
 * the wrapper set AABT_ON=1, so a child process that inherits the preload
 * is untouched.
 *
 * Log: /tmp/aabt.log, and <card>/aabt/aabt.log when a card has an aabt/
 * folder (512 KB cap each). No hotspot name or password is read or logged.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <stdint.h>
#include <unistd.h>
#include <fcntl.h>
#include <time.h>
#include <dirent.h>
#include <pthread.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <net/if.h>
#include <netinet/in.h>
#include <arpa/inet.h>

#define AABT_PORT 5288
#define LOG_CAP (512 * 1024)

/* ---- the btstack functions (Blue SDK) ---------------------------------- */
typedef int (*sdp_add_t)(void *rec);
typedef int (*rf_register_t)(void *chan, void *svc, int credits);
typedef int (*rf_accept_t)(void *chan, int accept);
typedef int (*rf_send_t)(void *chan, void *pkt);
typedef int (*rf_credit_t)(void *chan, int n);
typedef int (*rf_framesize_t)(void *chan);

static const struct { const char *name; uintptr_t addr; uint32_t w[4]; } fns[] = {
    { "sdp_add",      0x20725c, { 0xe92d41f0, 0xe59f40fc, 0xe2505000, 0xe08f4004 } },
    { "rf_register",  0x277a30, { 0xe92d4070, 0xe2504000, 0xe1a05001, 0xe1a06002 } },
    { "rf_accept",    0x277354, { 0xe92d4070, 0xe1a05001, 0xe1a04000, 0xebfe2cb0 } },
    { "rf_send",      0x277210, { 0xe92d41f0, 0xe1a07001, 0xe1a05000, 0xebfe2d01 } },
    { "rf_credit",    0x277174, { 0xe92d4070, 0xe1a06001, 0xe1a05000, 0xebfe2d28 } },
    { "rf_framesize", 0x27708c, { 0xe92d4070, 0xe1a05000, 0xebfe2d63, 0xe59f40cc } },
};
#ifndef AABT_HOST_TEST
#define SDP_ADD      ((sdp_add_t)0x20725c)
#define RF_REGISTER  ((rf_register_t)0x277a30)
#define RF_ACCEPT    ((rf_accept_t)0x277354)
#define RF_SEND      ((rf_send_t)0x277210)
#define RF_CREDIT    ((rf_credit_t)0x277174)
#define RF_FRAMESIZE ((rf_framesize_t)0x27708c)
#endif

/* ---- log --------------------------------------------------------------- */
static pthread_mutex_t log_mx = PTHREAD_MUTEX_INITIALIZER;
static char card_log[256];

static void log_to(const char *path, const char *line, size_t n)
{
    struct stat st;
    int fd;
    if (stat(path, &st) == 0 && st.st_size > LOG_CAP) return;
    fd = open(path, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0) return;
    if (write(fd, line, n) < 0) { /* nothing to do */ }
    close(fd);
}

static void lg(const char *fmt, ...)
{
    char line[600];
    struct timespec ts;
    va_list ap;
    int n;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    n = snprintf(line, sizeof line, "[%5ld.%03ld] ", (long)ts.tv_sec, ts.tv_nsec / 1000000);
    va_start(ap, fmt);
    n += vsnprintf(line + n, sizeof line - n - 1, fmt, ap);
    va_end(ap);
    if (n > (int)sizeof line - 2) n = sizeof line - 2;
    line[n++] = '\n';
    pthread_mutex_lock(&log_mx);
    log_to("/tmp/aabt.log", line, n);
    if (card_log[0]) log_to(card_log, line, n);
    pthread_mutex_unlock(&log_mx);
}

static void lg_hex(const char *what, const uint8_t *p, int n)
{
    char h[3 * 96 + 1];
    int i, m = n < 96 ? n : 96;
    for (i = 0; i < m; i++) sprintf(h + 3 * i, "%02x ", p[i]);
    h[3 * m] = 0;
    lg("%s %d bytes: %s%s", what, n, h, n > m ? "..." : "");
}

/* Any card or stick with an aabt/ folder: no fixed mount point. */
static void find_card(void)
{
    DIR *d = opendir("/fs");
    struct dirent *e;
    struct stat st;
    char p[200];
    if (!d) return;
    while ((e = readdir(d)) != NULL) {
        if (e->d_name[0] == '.') continue;
        snprintf(p, sizeof p, "/fs/%s/aabt", e->d_name);
        if (stat(p, &st) == 0 && S_ISDIR(st.st_mode)) {
            pthread_mutex_lock(&log_mx);
            snprintf(card_log, sizeof card_log, "%s/aabt.log", p);
            pthread_mutex_unlock(&log_mx);
            break;
        }
    }
    closedir(d);
}

/* ---- the Android Auto Wireless service --------------------------------- */
/* Blue SDK structures, zeroed and larger than the stack's own (read from the
 * OBEX, HFP and MAP servers). */
static uint32_t chan_mem[0x200 / 4];    /* RfChannel: +8 callback, +0xc max frame, +0xe priority */
static uint32_t svc_mem[16 / 4];        /* RfService: +0 serviceId (0 = the stack picks) */
static uint32_t rec_mem[0x40 / 4];      /* SdpRecord: +8 count, +0xc attributes, +0x10 class of device */
static uint32_t pkt_mem[0x100 / 4];     /* BtPacket: +8 data, +0xc length, +0xe flags */
static uint8_t tx[64];
static volatile int tx_busy;

struct sdp_attr { uint16_t id, len; const uint8_t *value; uint16_t flags; uint16_t pad; };

static const uint8_t a_class[] = { 0x35, 0x11, 0x1c,
    0x4d, 0xe1, 0x7a, 0x00, 0x52, 0xcb, 0x11, 0xe6, 0xbd, 0xf4, 0x08, 0x00, 0x20, 0x0c, 0x9a, 0x66 };
static uint8_t a_proto[] = { 0x35, 0x0c, 0x35, 0x03, 0x19, 0x01, 0x00,
                             0x35, 0x05, 0x19, 0x00, 0x03, 0x08, 0x00 /* channel */ };
static const uint8_t a_browse[] = { 0x35, 0x03, 0x19, 0x10, 0x02 };
static const uint8_t a_lang[] = { 0x35, 0x09, 0x09, 0x65, 0x6e, 0x09, 0x00, 0x6a, 0x09, 0x01, 0x00 };
static const uint8_t a_name[] = { 0x25, 0x16, 'A','n','d','r','o','i','d',' ','A','u','t','o',' ',
                                  'W','i','r','e','l','e','s','s', 0 };
static struct sdp_attr attrs[] = {
    { 0x0001, sizeof a_class,  a_class,  0, 0 },
    { 0x0004, sizeof a_proto,  a_proto,  0, 0 },
    { 0x0005, sizeof a_browse, a_browse, 0, 0 },
    { 0x0006, sizeof a_lang,   a_lang,   0, 0 },
    { 0x0100, sizeof a_name,   a_name,   0, 0 },
};

static char hotspot_ip[32] = "10.173.189.1";

static void read_hotspot_ip(void)
{
    struct ifreq ifr;
    int s = socket(AF_INET, SOCK_DGRAM, 0);
    if (s < 0) return;
    memset(&ifr, 0, sizeof ifr);
    strncpy(ifr.ifr_name, "uap0", sizeof ifr.ifr_name - 1);
    if (ioctl(s, SIOCGIFADDR, &ifr) == 0) {
        struct sockaddr_in *a = (struct sockaddr_in *)&ifr.ifr_addr;
        snprintf(hotspot_ip, sizeof hotspot_ip, "%s", inet_ntoa(a->sin_addr));
        lg("hotspot uap0 address %s", hotspot_ip);
    } else {
        lg("hotspot uap0 address not readable, using %s", hotspot_ip);
    }
    close(s);
}

/* WifiStartRequest { string ip_address = 1; int32 port = 2; } in a
 * 4-byte frame: u16 BE payload length, u16 BE message id (1). */
static int build_start_request(uint8_t *out)
{
    int ipn = (int)strlen(hotspot_ip), n = 4, len;
    out[n++] = 0x0a; out[n++] = (uint8_t)ipn;
    memcpy(out + n, hotspot_ip, ipn); n += ipn;
    out[n++] = 0x10;
    out[n++] = (uint8_t)(0x80 | (AABT_PORT & 0x7f));
    out[n++] = (uint8_t)(AABT_PORT >> 7);
    len = n - 4;
    out[0] = (uint8_t)(len >> 8); out[1] = (uint8_t)len;
    out[2] = 0; out[3] = 1;
    return n;
}

static const char *msg_name(int id)
{
    switch (id) {
    case 1: return "WifiStartRequest";  case 2: return "WifiInfoRequest";
    case 3: return "WifiInfoResponse";  case 4: return "WifiVersionRequest";
    case 5: return "WifiVersionResponse"; case 6: return "WifiConnectStatus";
    case 7: return "WifiStartResponse"; case 8: return "WifiPingRequest";
    case 9: return "WifiPingResponse";  case 11: return "WifiSetupInfo";
    }
    return "unknown";
}

static void send_frame(void *chan, const uint8_t *buf, int n, const char *what)
{
    uint8_t *pkt = (uint8_t *)pkt_mem;
    int fs, rc;
    if (tx_busy) { lg("send %s skipped: previous packet not sent yet", what); return; }
    fs = RF_FRAMESIZE(chan);
    if (n > fs) { lg("send %s skipped: %d bytes, frame size %d", what, n, fs); return; }
    memcpy(tx, buf, n);
    memset(pkt_mem, 0, sizeof pkt_mem);
    *(uint8_t **)(pkt + 8) = tx;
    *(uint16_t *)(pkt + 0xc) = (uint16_t)n;
    *(uint16_t *)(pkt + 0xe) = 1;            /* as the SIM Access server does */
    tx_busy = 1;
    rc = RF_SEND(chan, pkt);
    lg("send %s (%d bytes, frame size %d): status %d", what, n, fs, rc);
    if (rc != 0 && rc != 2) tx_busy = 0;      /* 0 done, 2 pending: event 6 follows */
}

/* Runs in btstack's own thread, as every RFCOMM callback does. */
static void rf_callback(void *chan, uint8_t *p)
{
    int ev = p[0], rc, n;
    switch (ev) {
    case 1:
        if (!card_log[0]) find_card();    /* the card may have mounted after btstack started */
        rc = RF_ACCEPT(chan, 1);
        lg("phone opens the Android Auto channel: accept status %d", rc);
        break;
    case 2: {
        uint8_t f[64];
        lg("channel open");
        tx_busy = 0;
        n = build_start_request(f);
        lg_hex("WifiStartRequest", f, n);
        send_frame(chan, f, n, "WifiStartRequest");
        break;
    }
    case 3:
        lg("phone closes the channel");
        break;
    case 4:
        lg("channel closed");
        tx_busy = 0;
        break;
    case 5: {
        uint16_t len = *(uint16_t *)(p + 8);
        const uint8_t *d = *(const uint8_t **)(p + 0xc);
        if (d && len >= 4) {
            int id = (d[2] << 8) | d[3];
            lg("from the phone: %s (id %d), payload %d bytes", msg_name(id), id, (d[0] << 8) | d[1]);
        }
        if (d) lg_hex("from the phone", d, len);
        rc = RF_CREDIT(chan, 1);
        if (rc != 0) lg("credit status %d", rc);
        if (d && len >= 4 && ((d[2] << 8) | d[3]) == 2)
            lg("step 1 done: the phone asked for the hotspot details. Step 2 (not in this build) answers it.");
        break;
    }
    case 6:
        lg("sent");
        tx_busy = 0;
        break;
    default:
        lg("event %d", ev);
    }
}

static void *setup_thread(void *arg)
{
    uint8_t *chan = (uint8_t *)chan_mem;
    uint32_t *rec = rec_mem;
    int i, rc = -1;
    (void)arg;
    lg("waiting 30 s for the Bluetooth stack");
    sleep(30);
    find_card();
    lg("aabt_probe step 1 (%s %s); card log %s", __DATE__, __TIME__, card_log[0] ? card_log : "none");
    read_hotspot_ip();

    *(void (**)(void *, uint8_t *))(chan + 8) = rf_callback;
    *(uint16_t *)(chan + 0xc) = 0x13ab;
    for (i = 0; i < 36; i++) {
        rc = RF_REGISTER(chan, svc_mem, 4);
        if (rc == 0) break;
        lg("RFCOMM server not registered yet: status %d", rc);
        sleep(5);
    }
    if (rc != 0) { lg("giving up: RFCOMM server not registered"); return NULL; }
    a_proto[sizeof a_proto - 1] = ((uint8_t *)svc_mem)[0];
    lg("RFCOMM server registered on channel %d", a_proto[sizeof a_proto - 1]);

    ((uint8_t *)rec)[8] = sizeof attrs / sizeof attrs[0];
    rec[3] = (uint32_t)(uintptr_t)attrs;
    for (i = 0; i < 36; i++) {
        rc = SDP_ADD(rec);
        if (rc == 0) break;
        lg("SDP record not added yet: status %d", rc);
        sleep(5);
    }
    if (rc != 0) { lg("giving up: SDP record not added"); return NULL; }
    if (!card_log[0]) find_card();
    lg("SDP record added: the phone can now find Android Auto Wireless on this car");
    {
        int fd = open("/tmp/aabt.status", O_WRONLY | O_CREAT | O_TRUNC, 0644);
        if (fd >= 0) {
            char s[80];
            int n = snprintf(s, sizeof s, "registered channel %d\n", a_proto[sizeof a_proto - 1]);
            if (write(fd, s, n) < 0) { /* nothing */ }
            close(fd);
        }
    }
    return NULL;
}

#ifndef AABT_HOST_TEST
__attribute__((constructor)) static void aabt_init(void)
{
    const char *on = getenv("AABT_ON");
    pthread_t t;
    pthread_attr_t a;
    size_t i;
    int k;
    if (!on || strcmp(on, "1") != 0) return;
    unsetenv("AABT_ON");      /* children of btstack: not us */
    /* The wrapper only preloads into a btstack of the right size; this is
     * the second check: the ELF header at 0x100000 and its entry point. */
    if (memcmp((const void *)0x100000, "\177ELF", 4) != 0 ||
        *(const uint32_t *)0x100018 != 0x117be8) {
        lg("not the P4521 btstack (ELF header or entry point differs): doing nothing");
        return;
    }
    for (i = 0; i < sizeof fns / sizeof fns[0]; i++)
        for (k = 0; k < 4; k++)
            if (((const uint32_t *)fns[i].addr)[k] != fns[i].w[k]) {
                lg("not the P4521 btstack (%s at %#lx differs): doing nothing",
                   fns[i].name, (unsigned long)fns[i].addr);
                return;
            }
    lg("P4521 btstack found, every address checked");
    pthread_attr_init(&a);
    pthread_attr_setdetachstate(&a, PTHREAD_CREATE_DETACHED);
    if (pthread_create(&t, &a, setup_thread, NULL) != 0) lg("thread not started");
    pthread_attr_destroy(&a);
}
#endif
