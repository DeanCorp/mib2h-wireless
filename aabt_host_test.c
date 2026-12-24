/* Host test for aabt_probe.c: the frame bytes, the SDP attributes and the
 * RFCOMM callback sequence, with fake stack functions.
 *   cc -DAABT_HOST_TEST -o /tmp/t experiments/wireless_direct/aabt_host_test.c -lpthread && /tmp/t
 * On a 64-bit host the packet's data pointer (+8) and length (+0xc) overlap,
 * so the fake send reads the bytes from tx; on the unit's 32-bit ARM they do not. */
#define AABT_HOST_TEST 1
#define AP_CFG "/tmp/aabt_test_uaputl.cfg"
#define AP_PASSWORD "/tmp/aabt_test_password"
#include <stdint.h>
static int fake_send_calls, fake_credit_calls, fake_accept_calls;
static uint8_t last_sent[256];
static int last_sent_len;
static int fake_framesize(void *c) { (void)c; return 127; }
static int fake_accept(void *c, int a) { (void)c; fake_accept_calls += a; return 0; }
static int fake_send(void *c, void *pkt);
static int fake_credit(void *c, int n) { (void)c; fake_credit_calls += n; return 0; }
#define SDP_ADD(r) 0
#define RF_REGISTER(a, b, c) 0
#define RF_ACCEPT fake_accept
#define RF_SEND fake_send
#define RF_CREDIT fake_credit
#define RF_FRAMESIZE fake_framesize
#include "aabt_probe.c"
#include <assert.h>
static int fake_send(void *c, void *pkt)
{
    (void)c;
    last_sent_len = *(uint16_t *)((uint8_t *)pkt + 0xc);
    memcpy(last_sent, tx, last_sent_len);
    fake_send_calls++;
    return 2;                                   /* pending, as the stack answers */
}
int main(void)
{
    static const uint8_t want[] = { 0x00, 0x11, 0x00, 0x01, 0x0a, 0x0c, '1','0','.','1','7','3','.','1','8','9','.','1',
                                    0x10, 0xcd, 0x3a };
    uint8_t f[64], ev[32] = {0}, data[] = { 0x00, 0x00, 0x00, 0x02 };
    size_t i;
    int n, sv[2];
    char log[8192];
    FILE *c;
    tcp_port = 7501;
    n = build_start_request(f);
    (void)setup_thread;
    remove("/tmp/aabt.log");
    assert(n == (int)sizeof want && memcmp(f, want, n) == 0);
    assert(attrs[0].id == 1);                   /* the stack's record check wants 0x0001 first */
    for (i = 1; i < sizeof attrs / sizeof attrs[0]; i++) assert(attrs[i].id > attrs[i - 1].id);
    assert(a_class[1] + 2 == (int)sizeof a_class && a_proto[1] + 2 == (int)sizeof a_proto);
    assert(a_name[1] + 2 == (int)sizeof a_name);
    ev[0] = 1; rf_callback(chan_mem, ev); assert(fake_accept_calls == 1);
    ev[0] = 2; rf_callback(chan_mem, ev);
    assert(fake_send_calls == 1 && last_sent_len == n && memcmp(last_sent, want, n) == 0 && tx_busy);
    ev[0] = 6; rf_callback(chan_mem, ev); assert(!tx_busy);
    ev[0] = 5; *(uint16_t *)(ev + 8) = 4; *(uint8_t **)(ev + 0xc) = data;
    rf_callback(chan_mem, ev); assert(fake_credit_calls == 1);
    assert(fake_send_calls == 1);               /* no hotspot file: nothing sent */
    c = fopen(AP_CFG, "w");
    fputs("ap_config={\n SSID=\"Te=st AP\"\n BroadcastSSID=1\n AP_MAC=02:00:00:00:00:01\n PSK=s3cret pass\n}\n", c);
    fclose(c);
    rf_callback(chan_mem, ev);
    {
        static const uint8_t info[] = "\0\x30\0\3\x0a\x08Te=st AP\x12\x0bs3cret pass\x1a\x11" "02:00:00:00:00:01\x20\x08\x28\x01";
        assert(fake_send_calls == 2 && last_sent_len == (int)sizeof info - 1 && last_sent[1] == last_sent_len - 4);
        assert(memcmp(last_sent + 4, info + 4, last_sent_len - 4) == 0 && last_sent[3] == 3);
    }
    /* the unit has only the 64-digit key: nothing goes out until the password is there */
    c = fopen(AP_CFG, "w");
    fputs(" SSID=\"Te=st AP\"\n AP_MAC=02:00:00:00:00:01\n PSK=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\n", c);
    fclose(c);
    remove(AP_PASSWORD);
    tx_busy = 0;
    rf_callback(chan_mem, ev); assert(fake_send_calls == 2 && !ap.key[0]);
    c = fopen(AP_PASSWORD, "w"); fputs("s3cret pass\n", c); fclose(c);
    rf_callback(chan_mem, ev); assert(fake_send_calls == 3 && strcmp(ap.key, "s3cret pass") == 0);
    remove(AP_PASSWORD);
    /* the phone's side of the Wi-Fi connection */
    assert(socketpair(AF_UNIX, SOCK_STREAM, 0, sv) == 0);
    {
        static const uint8_t ans[] = { 0, 3, 0, 8, 0, 2, 0, 1, 0, 7, 0, 0 };
        uint8_t q[10];
        assert(write(sv[1], ans, sizeof ans) == (int)sizeof ans);
        talk(sv[0]);
        assert(read(sv[1], q, sizeof q) == 10 && q[5] == 1);
    }
    /* the name and the key never reach the log */
    c = fopen("/tmp/aabt.log", "r"); log[fread(log, 1, sizeof log - 1, c)] = 0; fclose(c);
    assert(strstr(log, "STEP 2a PASSED") && strstr(log, "version 1.7"));
    assert(!strstr(log, "s3cret") && !strstr(log, "Te=st") && !strstr(log, "73 33 63"));
    remove(AP_CFG);
    ev[0] = 4; rf_callback(chan_mem, ev); assert(!tx_busy);
    puts("aabt host test: ok");
    return 0;
}
