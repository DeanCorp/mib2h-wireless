/*
 * wlaa_hotspot.c - the car's hotspot for the wireless test: switched on, and its
 * password found, so that nobody has to type it (TEST ONLY).
 *
 *   wlaa_hotspot on       if the unit says its hotspot is off, switch it on
 *   wlaa_hotspot off      switch it off
 *   wlaa_hotspot state    prints on, off or unknown
 *   wlaa_hotspot watch    keep the password up to date (runs until the restart)
 *   wlaa_hotspot new FILE a new made-up name and password, from the next restart;
 *                         the old ones are kept in FILE first (once)
 *   wlaa_hotspot old FILE the name and password in FILE back again
 *
 * Both go through the unit's own settings, with its own tool "pc", as its
 * engineering screen "WLAN Adaptation" does: entry 41 is the hotspot switch
 * (0 off, 1 on), entry 39 the current password. No Wi-Fi command is run.
 *
 * A password counts only when the key made from it (WPA2: PBKDF2-SHA1, 4096
 * rounds, the name as salt) is the key the Wi-Fi driver really uses. So a wrong
 * or old value is never handed to a phone. It is kept in memory only
 * (/tmp/wlaa.key, root only) and never logged.
 *
 * "new" changes two values, name and password, in the hotspot the unit has stored
 * (entry 2 of 1062713629, a JSON text): the same one its own menu changes. Only when
 * the stored name and password are those of the running hotspot, so we know that
 * we read it right; and it is read back afterwards. Neither is ever printed.
 */
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdarg.h>
#include <stdint.h>
#include <sys/select.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include "wlaa_ap.h"

#ifndef WLAA_DIR
#define WLAA_DIR "/tmp"
#endif
#ifndef PC
#define PC "/eso/bin/apps/pc"
#endif
#ifndef HAND_PASSWORD
#define HAND_PASSWORD "/mnt/app/eso/aabt/hotspot_password"   /* typed in for an older test card */
#endif
#ifndef PC_WAIT
#define PC_WAIT 8           /* seconds until a silent settings tool is stopped */
#endif
#ifndef PAGE
#define PAGE "/mnt/app/eso/aabt/page.sh"
#endif
#define LOGF WLAA_DIR "/wlaa_hotspot.log"

static void lg(const char *fmt, ...)
{
    char line[300];
    struct timespec t;
    struct stat st;
    va_list ap;
    int n, fd;
    clock_gettime(CLOCK_MONOTONIC, &t);
    n = snprintf(line, sizeof line, "[%5ld] ", (long)t.tv_sec);
    va_start(ap, fmt); n += vsnprintf(line + n, sizeof line - n - 1, fmt, ap); va_end(ap);
    if (n > (int)sizeof line - 2) n = sizeof line - 2;
    line[n++] = '\n';
    if (stat(LOGF, &st) == 0 && st.st_size > 64 * 1024) return;
    fd = open(LOGF, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0) return;
    if (write(fd, line, n) < 0) { /* nothing to do */ }
    close(fd);
}

/* ---- SHA-1, HMAC, PBKDF2 (FIPS 180-1, RFC 2104, RFC 2898) ---------------- */
struct sha { uint32_t h[5]; uint8_t b[64]; uint32_t n; };
static uint32_t rol(uint32_t x, int n) { return x << n | x >> (32 - n); }

static void sha_block(struct sha *s)
{
    uint32_t w[80], a = s->h[0], b = s->h[1], c = s->h[2], d = s->h[3], e = s->h[4], f, k, t;
    int i;
    for (i = 0; i < 16; i++)
        w[i] = (uint32_t)s->b[4 * i] << 24 | s->b[4 * i + 1] << 16 | s->b[4 * i + 2] << 8 | s->b[4 * i + 3];
    for (; i < 80; i++) w[i] = rol(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    for (i = 0; i < 80; i++) {
        if (i < 20) f = (b & c) | (~b & d), k = 0x5a827999;
        else if (i < 40) f = b ^ c ^ d, k = 0x6ed9eba1;
        else if (i < 60) f = (b & c) | (b & d) | (c & d), k = 0x8f1bbcdc;
        else f = b ^ c ^ d, k = 0xca62c1d6;
        t = rol(a, 5) + f + e + k + w[i]; e = d; d = c; c = rol(b, 30); b = a; a = t;
    }
    s->h[0] += a; s->h[1] += b; s->h[2] += c; s->h[3] += d; s->h[4] += e;
}
static void sha_init(struct sha *s)
{
    static const uint32_t h[5] = { 0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0 };
    memcpy(s->h, h, sizeof h); s->n = 0;
}
static void sha_add(struct sha *s, const void *p, size_t n)
{
    const uint8_t *q = p;
    while (n--) { s->b[s->n++ % 64] = *q++; if (s->n % 64 == 0) sha_block(s); }
}
static void sha_end(struct sha *s, uint8_t out[20])
{
    uint32_t bits = s->n * 8;
    uint8_t z = 0x80, l[8] = { 0, 0, 0, 0, bits >> 24, bits >> 16, bits >> 8, bits };
    int i;
    sha_add(s, &z, 1); z = 0;
    while (s->n % 64 != 56) sha_add(s, &z, 1);
    sha_add(s, l, 8);
    for (i = 0; i < 20; i++) out[i] = (uint8_t)(s->h[i / 4] >> (24 - 8 * (i % 4)));
}

/* The 32-byte WPA2 key of a password (8 to 63 characters) and a hotspot name. */
static void wpa_key(const char *pw, const char *ssid, uint8_t out[32])
{
    struct sha in, ou, s;
    uint8_t pad[64], u[20], t[20], n4[4] = { 0, 0, 0, 0 };
    size_t l = strlen(pw), i;
    int b, r;
    for (i = 0; i < 64; i++) pad[i] = (uint8_t)((i < l ? pw[i] : 0) ^ 0x36);
    sha_init(&in); sha_add(&in, pad, 64);
    for (i = 0; i < 64; i++) pad[i] ^= 0x36 ^ 0x5c;
    sha_init(&ou); sha_add(&ou, pad, 64);
    for (b = 0; b < 2; b++) {
        n4[3] = (uint8_t)(b + 1);
        s = in; sha_add(&s, ssid, strlen(ssid)); sha_add(&s, n4, 4); sha_end(&s, u);
        s = ou; sha_add(&s, u, 20); sha_end(&s, u);
        memcpy(t, u, 20);
        for (r = 1; r < 4096; r++) {
            s = in; sha_add(&s, u, 20); sha_end(&s, u);
            s = ou; sha_add(&s, u, 20); sha_end(&s, u);
            for (i = 0; i < 20; i++) t[i] ^= u[i];
        }
        memcpy(out + 20 * b, t, b ? 12 : 20);
    }
    memset(pad, 0, sizeof pad);
}

static int fits(const char *pw, const struct wlaa_ap *a)
{
    uint8_t k[32];
    char hex[65];
    size_t l = strlen(pw);
    int i;
    if (l < 8 || l > 63) return 0;
    wpa_key(pw, a->ssid, k);
    for (i = 0; i < 32; i++) sprintf(hex + 2 * i, "%02x", k[i]);
    for (i = 0; i < 64; i++) {
        char c = a->key[i];
        if (c >= 'A' && c <= 'F') c += 32;
        if (c != hex[i]) return 0;
    }
    return 1;
}

/* ---- the unit's settings tool -------------------------------------------- */
/* Its answer, or -1. It never keeps us longer than PC_WAIT seconds. */
static int pc(const char *entry, const char *value, char *out, size_t cap)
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
        execl(PC, "pc", entry, value, (char *)NULL);
        _exit(127);
    }
    close(p[1]);
    clock_gettime(CLOCK_MONOTONIC, &t);
    end = (long)t.tv_sec + PC_WAIT;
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

/* 1 on, 0 off, -1 the unit does not say */
static int switch_state(void)
{
    char b[64];
    if (pc("i:28836065:41", NULL, b, sizeof b) <= 0) return -1;
    b[strcspn(b, "\r\n")] = 0;
    return strcmp(b, "1") == 0 ? 1 : strcmp(b, "0") == 0 ? 0 : -1;
}

/* The settings page shows name and password: its values are renewed. */
static void run_page(void)
{
    int st;
    pid_t c = fork();
    if (c == 0) { execl("/bin/sh", "sh", PAGE, (char *)NULL); _exit(127); }
    if (c > 0) waitpid(c, &st, 0);
}

/* ---- the password --------------------------------------------------------- */
static int keep(const char *pw)
{
    int fd, ok;
    size_t l = strlen(pw);
    unlink(AP_KEY);
    fd = open(AP_KEY, O_WRONLY | O_CREAT | O_EXCL, 0600);
    if (fd < 0) return 0;
    ok = write(fd, pw, l) == (ssize_t)l;
    close(fd);
    if (!ok) unlink(AP_KEY);
    return ok;
}

#define BLOCK 8192              /* the largest stored block we handle */

/* The bytes of the tool's "00000000:  41 42 ..." lines; -1: too many. */
static int block_bytes(char *dump, uint8_t *b)
{
    size_t n = 0;
    char *line, *save = NULL;
    for (line = strtok_r(dump, "\r\n", &save); line; line = strtok_r(NULL, "\r\n", &save)) {
        char *q = strchr(line, ':'), *e;
        q = q ? q + 1 : line;
        for (;;) {
            char two[3];
            unsigned long v;
            while (*q == ' ') q++;
            if (!q[0] || !q[1] || (q[2] && q[2] != ' ')) break;
            two[0] = q[0]; two[1] = q[1]; two[2] = 0;
            v = strtoul(two, &e, 16);
            if (*e) break;
            if (n >= BLOCK) return -1;
            b[n++] = (uint8_t)v;
            q += 2;
        }
    }
    return (int)n;
}

/* Every readable run in a stored block, split at quotes. */
static int from_block(char *dump, const struct wlaa_ap *a, char *pw)
{
    static uint8_t b[BLOCK];
    int n = block_bytes(dump, b), i, tries = 0, hit = 0;
    size_t l = 0;
    char run[65];
    for (i = 0; i <= n && !hit && tries < 64; i++) {
        if (i < n && b[i] >= 32 && b[i] < 127 && b[i] != '"') { if (l < 64) run[l] = (char)b[i]; l++; continue; }
        if (l >= 8 && l <= 63) {
            run[l] = 0; tries++;
            if (fits(run, a)) { strcpy(pw, run); hit = 1; }
        }
        l = 0;
    }
    memset(b, 0, sizeof b); memset(run, 0, sizeof run);
    return hit;
}

static int find_password(void)
{
    static char b[BLOCK * 4];
    struct wlaa_ap a;
    char pw[65] = "", had[80] = "";
    const char *from = NULL;
    int n, ok = 0;
    FILE *f;
    if (!ap_read_cfg(AP_CFG, &a)) { lg("the unit has not set up its hotspot yet"); return 0; }
    if (strlen(a.key) < 64) { lg("the unit's file has the password itself"); memset(&a, 0, sizeof a); return 1; }
    f = fopen(AP_KEY, "r");
    if (f) { if (!fgets(had, sizeof had, f)) had[0] = 0; fclose(f); }
    if (fits(had, &a)) { memset(had, 0, sizeof had); memset(&a, 0, sizeof a); return 1; }
    n = pc("s:28836065:39", NULL, b, sizeof b);
    if (n > 0) {
        b[strcspn(b, "\r\n")] = 0;
        if (fits(b, &a)) { strcpy(pw, b); from = "the unit's current password"; }
        else lg("the unit's current password (%d characters) does not belong to the running hotspot", (int)strlen(b));
    } else lg("the unit did not answer for its current password");
    if (!from && (n = pc("b:1062713629:2", NULL, b, sizeof b)) > 0 && from_block(b, &a, pw)) from = "the unit's stored hotspot";
    if (!from && (f = fopen(HAND_PASSWORD, "r")) != NULL) {
        if (!fgets(b, sizeof b, f)) b[0] = 0;
        fclose(f);
        b[strcspn(b, "\r\n")] = 0;
        if (fits(b, &a)) { strcpy(pw, b); from = "the one typed in"; }
    }
    if (from) { ok = keep(pw); lg("password found (%s), checked against the running hotspot%s", from, ok ? "" : ", but not kept"); }
    else { unlink(AP_KEY); lg("no password found that belongs to the running hotspot"); }
    memset(b, 0, sizeof b); memset(pw, 0, sizeof pw); memset(had, 0, sizeof had); memset(&a, 0, sizeof a);
    return ok;
}

/* ---- the stored hotspot: a new name and password -------------------------- */
#define STORED "b:1062713629:2"
struct span { int a, b; };      /* text from a up to b */

static int blanks(const char *s, int n, int i) { while (i < n && strchr(" \t\r\n", s[i]) && s[i]) i++; return i; }
static int str_end(const char *s, int n, int i)     /* s[i] is the opening quote */
{
    for (i++; i < n; i++) { if (s[i] == '\\') i++; else if (s[i] == '"') return i + 1; else if ((uint8_t)s[i] < 32) return -1; }
    return -1;
}
static int value_end(const char *s, int n, int i)
{
    int deep = 0;
    if (i >= n) return -1;
    if (s[i] == '"') return str_end(s, n, i);
    if (s[i] != '{' && s[i] != '[') {
        int j = i;
        while (j < n && (isalnum((uint8_t)s[j]) || s[j] == '-' || s[j] == '+' || s[j] == '.')) j++;
        return j > i ? j : -1;
    }
    while (i < n) {
        if (s[i] == '"') { if ((i = str_end(s, n, i)) < 0) return -1; continue; }
        if (s[i] == '{' || s[i] == '[') deep++;
        else if (s[i] == '}' || s[i] == ']') { if (--deep == 0) return i + 1; }
        else if (!s[i]) return -1;
        i++;
    }
    return -1;
}
/* The value of a member of the object at i: 1 found once, 0 not there, -1 not readable. */
static int member(const char *s, int n, int i, const char *name, struct span *v)
{
    int found = 0, l = (int)strlen(name);
    if (i >= n || s[i] != '{') return -1;
    i = blanks(s, n, i + 1);
    if (i < n && s[i] == '}') return 0;
    for (;;) {
        int k = i, e, w;
        if (i >= n || s[i] != '"' || (e = str_end(s, n, i)) < 0) return -1;
        i = blanks(s, n, e);
        if (i >= n || s[i] != ':') return -1;
        w = blanks(s, n, i + 1);
        if ((i = value_end(s, n, w)) < 0) return -1;
        if (e - k - 2 == l && memcmp(s + k + 1, name, l) == 0) { if (found++) return -1; v->a = w; v->b = i; }
        i = blanks(s, n, i);
        if (i < n && s[i] == '}') return found;
        if (i >= n || s[i] != ',') return -1;
        i = blanks(s, n, i + 1);
    }
}
/* A JSON text value as plain text; 0: not one we can read. */
static int plain(const char *s, struct span v, char *out, int cap)
{
    int i, l = 0;
    if (s[v.a] != '"') return 0;
    for (i = v.a + 1; i < v.b - 1; i++) {
        char c = s[i];
        if (c == '\\' && strchr("\"\\/", c = s[++i]) == NULL) return 0;
        if (l >= cap - 1) return 0;
        out[l++] = c;
    }
    out[l] = 0;
    return 1;
}
static int quoted(const char *in, char *out)        /* out: 2 * strlen + 3 */
{
    int l = 0;
    out[l++] = '"';
    for (; *in; in++) { if (*in == '"' || *in == '\\') out[l++] = '\\'; out[l++] = *in; }
    out[l++] = '"';
    return l;
}

static int read_stored(char *b)                     /* BLOCK bytes; the length, or -1 */
{
    static char dump[BLOCK * 4];
    int n = pc(STORED, NULL, dump, sizeof dump);
    n = n > 0 ? block_bytes(dump, (uint8_t *)b) : -1;
    memset(dump, 0, sizeof dump);
    return n > 0 ? n : -1;
}
static int write_stored(const char *b, int n)
{
    static char hex[BLOCK * 2 + 1];
    char out[256];
    int i, r;
    for (i = 0; i < n; i++) sprintf(hex + 2 * i, "%02X", (uint8_t)b[i]);
    r = pc(STORED, hex, out, sizeof out);
    memset(hex, 0, sizeof hex);
    return r;
}

/* The name and password of the stored hotspot and where they are; they must be the running one's. */
static int stored_hotspot(const char *b, int n, char *name, char *pw, struct span *vn, struct span *vp)
{
    struct wlaa_ap a;
    struct span ap, kn;
    char key[8] = "Key0";
    int at = b[0] == '{' ? 0 : 3, ok;
    if (at && (n < 4 || b[0] != 0 || ((uint8_t)b[1] << 8 | (uint8_t)b[2]) != n - 3 || b[3] != '{')) { lg("stored hotspot: not a form we know (%d bytes)", n); return 0; }
    if (value_end(b, n, at) < 0 || member(b, n, at, "WLANAP", &ap) != 1) { lg("stored hotspot: none in the unit's settings"); return 0; }
    if (member(b, ap.b, ap.a, "KeyNumber", &kn) == 1) {
        if (kn.b - kn.a != 1 || b[kn.a] < '0' || b[kn.a] > '3') { lg("stored hotspot: odd key number"); return 0; }
        key[3] = b[kn.a];
    }
    if (member(b, ap.b, ap.a, "SSID", vn) != 1 || member(b, ap.b, ap.a, key, vp) != 1 ||
        !plain(b, *vn, name, 33) || !plain(b, *vp, pw, 64)) { lg("stored hotspot: name or password not readable"); return 0; }
    if (!ap_read_cfg(AP_CFG, &a)) { lg("no running hotspot to compare with"); return 0; }
    ok = strlen(a.key) == 64 && strcmp(a.ssid, name) == 0 && fits(pw, &a);
    memset(&a, 0, sizeof a);
    if (!ok) lg("stored hotspot: not the running one");
    return ok;
}

/* 1 done, 0 nothing changed, -1 the write went wrong */
static int store_hotspot(const char *name, const char *pw, const char *backup)
{
    static char b[BLOCK], w[BLOCK], chk[BLOCK];
    char hn[33] = "", hp[64] = "", qn[80], qp[140], line[120], back[120] = "";
    struct span vn, vp, s1, s2;
    const char *t1, *t2;
    int n = read_stored(b), m, l1, l2, rc = 0, fd;
    ssize_t k;
    if (n < 0) { lg("stored hotspot: no answer"); return 0; }
    if (!stored_hotspot(b, n, hn, hp, &vn, &vp)) goto out;
    if (backup) {                                   /* before anything is changed; the first one stays */
        l1 = snprintf(line, sizeof line, "%s\n%s\n", hn, hp);
        fd = open(backup, O_WRONLY | O_CREAT | O_EXCL, 0600);
        if (fd >= 0) {
            int bad = write(fd, line, l1) != l1;
            if (fsync(fd) != 0) bad = 1;
            if (close(fd) != 0) bad = 1;
            fd = open(backup, O_RDONLY);
            k = fd < 0 ? -1 : read(fd, back, sizeof back);
            if (fd >= 0) close(fd);
            if (bad || k != l1 || memcmp(line, back, l1) != 0) { unlink(backup); lg("the old name and password could not be kept: nothing changed"); goto out; }
        } else if (errno != EEXIST) { lg("the old name and password could not be kept: nothing changed"); goto out; }
    }
    l1 = quoted(name, qn); l2 = quoted(pw, qp); t1 = qn; t2 = qp; s1 = vn; s2 = vp;
    if (s2.a < s1.a) { struct span s = s1; const char *t = t1; int l = l1; s1 = s2; s2 = s; t1 = t2; t2 = t; l1 = l2; l2 = l; }
    m = n - (s1.b - s1.a) - (s2.b - s2.a) + l1 + l2;
    if (m > BLOCK) goto out;
    {
        char *q = w;
        memcpy(q, b, s1.a); q += s1.a; memcpy(q, t1, l1); q += l1;
        memcpy(q, b + s1.b, s2.a - s1.b); q += s2.a - s1.b; memcpy(q, t2, l2); q += l2;
        memcpy(q, b + s2.b, n - s2.b);
    }
    if (b[0] == 0) { w[1] = (char)((m - 3) >> 8); w[2] = (char)(m - 3); }
    write_stored(w, m);
    if (read_stored(chk) == m && memcmp(chk, w, m) == 0) { rc = 1; lg("stored hotspot: new name and password, read back; used from the next restart"); }
    else {
        rc = -1;
        write_stored(b, n);
        lg("stored hotspot: the unit did not take it; the old one is %s", read_stored(chk) == n && memcmp(chk, b, n) == 0 ? "in place" : "NOT CONFIRMED");
    }
out:
    memset(b, 0, sizeof b); memset(w, 0, sizeof w); memset(chk, 0, sizeof chk);
    memset(hp, 0, sizeof hp); memset(qp, 0, sizeof qp); memset(line, 0, sizeof line); memset(back, 0, sizeof back);
    return rc;
}

/* Letters and digits that can't be mixed up when read from a screen: 32, so 5 bits each. */
static int made_up(char *out, int n, const char *set)
{
    int fd = open("/dev/urandom", O_RDONLY), i;
    uint8_t r[16];
    if (fd < 0) return 0;
    i = n <= (int)sizeof r && read(fd, r, n) == n;
    close(fd);
    if (!i) return 0;
    for (i = 0; i < n; i++) out[i] = set[r[i] & 31];
    out[n] = 0;
    memset(r, 0, sizeof r);
    return 1;
}

static int told(int rc, const char *done)
{
    if (rc == 1) puts(done);
    else if (rc == 0) puts("Hotspot not changed: switch it on, restart the unit, then try again.");
    else puts("The unit did not take it. See the hotspot log.");
    return rc == 1 ? 0 : 1;
}

int main(int argc, char **argv)
{
    setenv("LD_LIBRARY_PATH", "/mnt/app/root/lib-target:/eso/lib:/mnt/app/usr/lib:/mnt/app/armle/lib:/mnt/app/armle/lib/dll:/mnt/app/armle/usr/lib", 1);
    setenv("IPL_CONFIG_DIR", "/etc/eso/production", 1);
    unsetenv("LD_PRELOAD");
    if (argc == 2 && strcmp(argv[1], "on") == 0) {
        char b[256];
        int i, s = switch_state();
        lg("hotspot switch: %s", s == 1 ? "on" : s == 0 ? "off" : "no answer");
        if (s == 1) { puts("Hotspot: on."); return 0; }
        if (s < 0) { puts("Hotspot: the unit does not say. Check it in the Wi-Fi menu."); return 1; }
        if (pc("i:28836065:41", "1", b, sizeof b) < 0) lg("the switch did not answer");
        for (i = 0; i < 12 && switch_state() != 1; i++) sleep(1);
        s = switch_state();
        lg("switched on: %s", s == 1 ? "yes" : "no");
        puts(s == 1 ? "Hotspot: was off, now on." : "Hotspot: OFF. Switch it on in the Wi-Fi menu.");
        return s == 1 ? 0 : 1;
    }
    if (argc == 2 && strcmp(argv[1], "state") == 0) {
        int s = switch_state();
        puts(s == 1 ? "on" : s == 0 ? "off" : "unknown");
        return 0;
    }
    if (argc == 2 && strcmp(argv[1], "off") == 0) {
        char b[256];
        int i;
        if (switch_state() == 1 && pc("i:28836065:41", "0", b, sizeof b) < 0) lg("the switch did not answer");
        for (i = 0; i < 12 && switch_state() == 1; i++) sleep(1);
        i = switch_state();
        lg("switched off: %s", i == 0 ? "yes" : "no");
        puts(i == 0 ? "Hotspot: off." : "Hotspot: could not switch it off. Use the Wi-Fi menu.");
        return i == 0 ? 0 : 1;
    }
    if (argc == 3 && strcmp(argv[1], "new") == 0) {
        char name[16] = "MIB-", pw[16];
        int rc = 0;
        if (made_up(name + 4, 4, "ABCDEFGHIJKMNPQRSTUVWXYZ23456789") && made_up(pw, 12, "abcdefghijkmnpqrstuvwxyz23456789"))
            rc = store_hotspot(name, pw, argv[2]);
        memset(pw, 0, sizeof pw);
        return told(rc, "New hotspot name and password: wait 10 seconds, then restart the unit.");
    }
    if (argc == 3 && strcmp(argv[1], "old") == 0) {
        char name[80] = "", pw[80] = "";
        int rc;
        FILE *f = fopen(argv[2], "r");
        if (!f) { puts("There is no older hotspot to put back."); return 1; }
        if (!fgets(name, sizeof name, f) || !fgets(pw, sizeof pw, f)) pw[0] = 0;
        fclose(f);
        name[strcspn(name, "\n")] = 0; pw[strcspn(pw, "\n")] = 0;
        rc = !name[0] || strlen(name) > 32 || strlen(pw) < 8 || strlen(pw) > 63 ? 0 : store_hotspot(name, pw, NULL);
        memset(pw, 0, sizeof pw);
        return told(rc, "The old hotspot is back: wait 10 seconds, then restart the unit.");
    }
    if (argc == 2 && strcmp(argv[1], "find") == 0) return find_password() ? 0 : 1;
    if (argc == 2 && strcmp(argv[1], "watch") == 0) {
        struct stat st, was;
        int i, ok = 0, wait = 3;
        time_t next = 0;
        struct timespec t;
        setsid();
        signal(SIGHUP, SIG_IGN); signal(SIGPIPE, SIG_IGN);
        for (i = 3; i < 64; i++) close(i);
        memset(&was, 0, sizeof was);
        for (;;) {
            clock_gettime(CLOCK_MONOTONIC, &t);
            if (stat(AP_CFG, &st) != 0) memset(&st, 0, sizeof st);
            if (st.st_mtime != was.st_mtime || st.st_size != was.st_size || st.st_ino != was.st_ino) { was = st; ok = 0; wait = 3; next = 0; }
            if (!ok && st.st_size && t.tv_sec >= next) {
                ok = find_password();
                if (ok && access(PAGE, R_OK) == 0) run_page();
                next = t.tv_sec + wait;                  /* a failure: again, less and less often */
                if (wait < 60) wait *= 2;
            }
            sleep(2);
        }
    }
    fputs("usage: wlaa_hotspot on|off|state|find|watch, new|old FILE\n", stderr);
    return 2;
}
