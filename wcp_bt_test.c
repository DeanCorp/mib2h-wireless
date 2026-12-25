/* Host test: wcp_bt.c against a made-up iPhone (the same link code, other end),
 * through the bridge of aabt_probe.c with fake Bluetooth functions in between.
 * Usage: see wcp_test.sh. */
#define WCP_HOST_TEST 1
#include "wcp_bt.c"
#undef lg
#undef STATUS
#undef PORT
#undef LOG_CAP
#define put_file aabt_put_file
#define AABT_HOST_TEST 1
static int fake_hotspot = 1;
static int bt_framesize(void *c) { (void)c; return 127; }
static int bt_accept(void *c, int a) { (void)c; return a ? 0 : 1; }
static int bt_credit(void *c, int n) { (void)c; (void)n; return 0; }
static int bt_send(void *c, void *pkt);
#define SDP_ADD(r) 0
#define RF_REGISTER(a, b, c) 0
#define RF_ACCEPT bt_accept
#define RF_SEND bt_send
#define RF_CREDIT bt_credit
#define RF_FRAMESIZE bt_framesize
#include "aabt_probe.c"
#include <assert.h>

/* the made-up iPhone */
static iap2_link ph;
static uint8_t air[1 << 20];                  /* car -> iPhone */
static volatile unsigned air_n; static unsigned air_done;
static int got_ident, got_cert, got_sig, got_wifi, reject_first;
static iap2_wifi_cfg wifi;
static iap2_ident ident;
static uint64_t T(void) { return wl_mono_ms(); }

static int bt_send(void *c, void *pkt)
{
    unsigned n = *(uint16_t *)((uint8_t *)pkt + 0xc);
    (void)c;
    assert(n && n <= 127);
    memcpy(air + air_n, cp_tx, n); air_n += n;
    return 2;                                  /* pending: event 6 comes later */
}
static void ph_tx(void *x, const uint8_t *d, size_t n)
{
    uint8_t ev[64] = { 5 };
    (void)x;
    while (n) {
        size_t k = n > 100 ? 100 : n;
        *(uint16_t *)(ev + 8) = (uint16_t)k; *(const uint8_t **)(ev + 0xc) = d;
        cp_callback(cp_chan_mem, ev); d += k; n -= k;
    }
}
static void ph_say(uint16_t id, const void *d, int n)
{
    uint8_t b[256]; iap2_wr w;
    iap2_wr_init(&w, b, sizeof b); iap2_wr_msg_begin(&w, id);
    if (n) iap2_wr_param(&w, 0, d, (size_t)n);
    assert(iap2_link_send_control(&ph, b, (size_t)iap2_wr_msg_end(&w), T()) == 0);
}
static void ph_data(void *x, uint8_t s, const uint8_t *d, size_t n)
{
    iap2_msg_view m; iap2_param q;
    static const uint8_t challenge[20] = "0123456789abcdefghi";
    (void)x; (void)s;
    assert(iap2_msg_parse(d, n, &m) == 0);
    switch (m.id) {
    case 0x1D01:
        assert(iap2_ident_parse(d, n, &ident) == 0); got_ident++;
        if (reject_first) { reject_first = 0; ph_say(0x1D03, NULL, 0); ph_say(0x1D00, NULL, 0); break; }
        ph_say(0x1D02, NULL, 0); ph_say(0xAA00, NULL, 0); break;
    case 0xAA01: assert(iap2_param_find(m.params, m.params_len, 0, &q) == 1 && q.len == 908); got_cert++; ph_say(0xAA02, challenge, 20); break;
    case 0xAA03: assert(iap2_param_find(m.params, m.params_len, 0, &q) == 1 && q.len == 128 && q.data[5] == (challenge[5] ^ 0x5a)); got_sig++;
        ph_say(0xAA05, NULL, 0); ph_say(0x5702, NULL, 0); break;
    case 0x5703: assert(iap2_wifi_parse_reply(d, n, &wifi) == 0); got_wifi++; break;
    default: assert(!"unexpected message");
    }
}
static void ph_state(void *x, iap2_link_state st, int why) { (void)x; (void)why; if (st == IAP2_LINK_UP) ph_say(0x1D00, NULL, 0); }

static int fake_cert(void *c, uint8_t *b, size_t cap, size_t *n) { (void)c; assert(cap >= 908); memset(b, 0xC5, 908); *n = 908; return 0; }
static int fail_sign;
static int fake_sign(void *c, const uint8_t *ch, size_t cl, uint8_t *s, size_t cap, size_t *n)
{ size_t i; (void)c; assert(cl == 20 && cap >= 128); if (fail_sign) return -1; for (i = 0; i < 128; i++) s[i] = (uint8_t)(ch[i % 20] ^ 0x5a); *n = 128; return 0; }

static int served;
static void *helper(void *x)
{
    iap2_signer s = { NULL, fake_cert, fake_sign };
    int l = *(int *)x;
    for (;;) { int c = accept(l, NULL, NULL); if (c < 0) return NULL; serve(c, &s); close(c); __sync_fetch_and_add(&served, 1); }
}
static volatile int bridge_stop;
static void *bridge(void *x) { int s = -1; unsigned g = 0; (void)x; while (!bridge_stop) cp_round(&s, &g); return NULL; }

/* one visit of the iPhone, until the hotspot's details came or the time is up */
static void visit(int ms, int phone_first)
{
    iap2_link_params p; iap2_link_cb cb = { NULL, ph_tx, ph_data, ph_state };
    uint8_t ev[64] = { 1 };
    uint64_t end = T() + (uint64_t)ms;
    int was = got_wifi;
    iap2_link_bt_params(&p); assert(iap2_link_init(&ph, &p, &cb, 7) == 0);
    air_done = air_n;
    cp_callback(cp_chan_mem, ev); ev[0] = 2; cp_callback(cp_chan_mem, ev);
    if (phone_first) iap2_link_start(&ph, T());
    while (T() < end && got_wifi == was && !(fail_sign && got_cert && T() + 500 > end)) {
        unsigned n = air_n;
        if (n > air_done) { iap2_link_input(&ph, air + air_done, n - air_done, T()); air_done = n; ev[0] = 6; cp_callback(cp_chan_mem, ev); }
        iap2_link_poll(&ph, T());
        usleep(2000);
    }
    ev[0] = 4; cp_callback(cp_chan_mem, ev);
    usleep(200000);
    iap2_link_free(&ph);
}

static int in_file(const char *path, const char *what)
{ static char b[200000]; FILE *f = fopen(path, "r"); size_t n; if (!f) return 0; n = fread(b, 1, sizeof b - 1, f); b[n] = 0; fclose(f); return strstr(b, what) != NULL; }

int main(void)
{
    struct sockaddr_in a; socklen_t al = sizeof a;
    pthread_t t1, t2; FILE *f; char num[16];
    static const uint8_t car[6] = { 0x06, 0x05, 0x04, 0x03, 0x02, 0x02 }, none[6];
    int l = socket(AF_INET, SOCK_STREAM, 0), i;
    size_t k;
    alarm(60);
    (void)setup_thread; (void)cp_thread;
    assert(system("rm -rf " WLAA_DIR " && mkdir -p " WLAA_DIR) == 0);
    /* the two records: rising numbers, first the class, lengths right */
    for (k = 1; k < 5; k++) assert(cp1_attrs[k].id > cp1_attrs[k - 1].id);
    for (k = 1; k < 4; k++) assert(cp2_attrs[k].id > cp2_attrs[k - 1].id);
    assert(cp1_attrs[0].id == 1 && cp2_attrs[0].id == 1 && cp1_class[1] + 2 == (int)sizeof cp1_class && cp2_class[1] + 2 == (int)sizeof cp2_class);
    assert(cp1_name[1] + 2 == (int)sizeof cp1_name && cp2_name[1] + 2 == (int)sizeof cp2_name && cp1_proto[1] + 2 == (int)sizeof cp1_proto);
    assert(cp_port() == 0 && !cp_store_address(none) && cp_store_address(car));
    assert(in_file(CP_BT, "02:02:03:04:05:06\n"));
    f = fopen(AP_CFG, "w"); fputs(" Channel=11,4\n SSID=\"Test Golf\"\n AP_MAC=02:00:00:00:00:01\n", f);
    fputs(" PSK=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\n", f); fclose(f);
    f = fopen(AP_KEY, "w"); fputs("s3cret pass", f); fclose(f);
    f = fopen(UAPUTL, "w"); fputs("#!/bin/sh\necho 'Mode    = ACS'; echo 'Channel = 6'; echo 'no secondary channel'\n", f); fclose(f);
    assert(chmod(UAPUTL, 0755) == 0);
    f = fopen(IAP2_CFG, "w"); fputs("# x\n[accessory]\nname=VOLKSWAGEN\nmodel=TESTMODEL\nserial=FACTORY1\n[transport]\nname=Lightning\n", f); fclose(f);
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    assert(bind(l, (struct sockaddr *)&a, sizeof a) == 0 && listen(l, 2) == 0 && getsockname(l, (struct sockaddr *)&a, &al) == 0);
    snprintf(num, sizeof num, "%d\n", ntohs(a.sin_port)); aabt_put_file(CP_READY, num);
    pthread_create(&t1, NULL, helper, &l); pthread_create(&t2, NULL, bridge, NULL);

    visit(8000, 1);
    assert(got_ident == 1 && got_cert == 1 && got_sig == 1 && got_wifi == 1);
    assert(!strcmp(wifi.ssid, "Test Golf") && !strcmp(wifi.passphrase, "s3cret pass") && wifi.channel == 6 /* the running one, not the file's */ && wifi.security == 2);
    assert(!strcmp(ident.name, "VOLKSWAGEN") && !strcmp(ident.model, "TESTMODEL") && !strcmp(ident.serial, "WL020203040506"));
    assert(ident.wifi.present && ident.wifi.carplay && ident.bt.has_mac && ident.bt.mac[0] == 2 && ident.bt.mac[5] == 6);
    assert(in_file(WLAA_DIR "/wcp.status", "STEP 1 WORKS"));
    /* again: we have to start the link, and the first identification is refused */
    reject_first = 1; visit(12000, 0);
    assert(got_ident == 3 && got_wifi == 2);
    /* the chip does not sign */
    fail_sign = 1; visit(4000, 1);
    assert(got_wifi == 2 && in_file(WLAA_DIR "/wcp.status", "DID NOT SIGN"));
    /* hotspot off */
    fail_sign = 0; unlink(AP_KEY); visit(3000, 1);
    assert(got_wifi == 2 && got_sig == 3 && in_file(WLAA_DIR "/wcp.status", "Is the hotspot on?"));
    for (i = 0; i < 50 && __sync_fetch_and_add(&served, 0) < 4; i++) usleep(100000);
    assert(__sync_fetch_and_add(&served, 0) == 4);
    bridge_stop = 1; pthread_join(t2, NULL);
    for (i = 0; i < 2; i++) {
        const char *p = i ? "/tmp/aabt.log" : WLAA_DIR "/wcp.log";
        assert(!in_file(p, "s3cret") && !in_file(p, "Test Golf") && !in_file(p, "02:02:03") && !in_file(p, "0202030405"));
    }
    puts("wireless CarPlay step 1 host test: ok");
    return 0;
}
