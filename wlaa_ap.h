/* The hotspot's details, as the unit gave them to its Wi-Fi driver
 * (/tmp/uaputl.cfg), and the password that wlaa_hotspot.c found and checked.
 * Shared by the Bluetooth library, the CarPlay helper and wlaa_hotspot.c.
 * Nothing here is ever logged. */
#ifndef WLAA_AP_H
#define WLAA_AP_H
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifndef AP_CFG
#define AP_CFG "/tmp/uaputl.cfg"
#endif
#ifndef AP_KEY
#define AP_KEY "/tmp/wlaa.key"      /* in memory, readable by root only, gone after a restart */
#endif
struct wlaa_ap { char ssid[33], key[65], mac[18]; int channel; };

static void ap_value(const char *line, const char *name, char *out, size_t cap)
{
    size_t n = strlen(name), len;
    const char *v;
    while (*line == ' ' || *line == '\t') line++;
    if (strncmp(line, name, n) != 0 || line[n] != '=') return;
    v = line + n + 1;
    len = strcspn(v, "\r\n");
    if (len >= 2 && v[0] == '"' && v[len - 1] == '"') { v++; len -= 2; }
    if (len == 0 || len >= cap) return;
    memcpy(out, v, len);
    out[len] = 0;
}

/* What the unit's file says; key is the password, or the 64-digit key made from it. */
static int ap_read_cfg(const char *path, struct wlaa_ap *a)
{
    char line[256], ch[16] = "";
    FILE *f = fopen(path, "r");
    memset(a, 0, sizeof *a);
    if (!f) return 0;
    while (fgets(line, sizeof line, f)) {
        ap_value(line, "SSID", a->ssid, sizeof a->ssid);
        ap_value(line, "PSK", a->key, sizeof a->key);
        ap_value(line, "AP_MAC", a->mac, sizeof a->mac);
        ap_value(line, "Channel", ch, sizeof ch);
    }
    fclose(f);
    memset(line, 0, sizeof line);
    a->channel = atoi(ch);          /* "11,4": the number before the comma */
    return a->ssid[0] && strlen(a->key) >= 8 && strlen(a->mac) == 17;
}

/* The same with the password itself, which is what phones want. */
__attribute__((unused)) static int ap_read(const char *path, struct wlaa_ap *a)
{
    char line[80];
    FILE *f;
    if (!ap_read_cfg(path, a)) { a->key[0] = 0; return 0; }
    if (strlen(a->key) < 64) return 1;
    memset(a->key, 0, sizeof a->key);
    f = fopen(AP_KEY, "r");
    if (f) {
        if (fgets(line, sizeof line, f)) {
            line[strcspn(line, "\r\n")] = 0;
            if (strlen(line) <= 63) strcpy(a->key, line);
        }
        fclose(f);
        memset(line, 0, sizeof line);
    }
    return strlen(a->key) >= 8;
}
#endif
