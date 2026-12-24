/* The io-usb driver interface wlaa_usb.c needs. The structures repeat QNX's
 * public <sys/io-usb.h> (wlaa_ddk_check.c compares them at build time). The
 * offsets inside io-usb's private transfer and endpoint records come from
 * korhojoa/qnx650-rpi-drivers rust/qnx-iousb (Apache-2.0) and were checked
 * against the P4521 unit's own devu-tegra3-ehci-arc.so and io-usb. */
#ifndef WLAA_DDK_H
#define WLAA_DDK_H
#include <stdint.h>
#include <stddef.h>

struct w_hc;
struct w_hc_methods {
    uint32_t nentries;
    uint32_t (*init)(struct w_hc *, uint32_t, char *);
    uint32_t (*shutdown)(struct w_hc *);
    uint32_t (*set_bus_state)(struct w_hc *, uint32_t);
    void *(*dma_malloc)(struct w_hc *, size_t);
    uint32_t (*dma_free)(struct w_hc *, uint32_t *, size_t);
    uint32_t (*interrupt)(struct w_hc *);
    uint32_t (*set_port_feature)(struct w_hc *, uint32_t, uint32_t);
    uint32_t (*clear_port_feature)(struct w_hc *, uint32_t, uint32_t);
    uint32_t (*check_port_status)(struct w_hc *, uint32_t *);
    uint32_t (*check_device_connected)(struct w_hc *, uint32_t);
    uint32_t (*get_root_device_speed)(struct w_hc *, uint32_t);
    uint32_t (*get_current_frame)(struct w_hc *);
};
struct w_pipe_methods {
    uint32_t (*enable)(struct w_hc *, void *, void *ed);
    uint32_t (*disable)(struct w_hc *, void *ed);
    uint32_t (*transfer)(struct w_hc *, void *urb, void *ed, uint8_t *buf, uint32_t len, uint32_t flags);
    uint32_t (*abort)(struct w_hc *, void *urb, void *ed);
    void (*reserved)(struct w_hc *, void *);
};
struct w_dll_entry {
    const char *name;
    uint32_t device_interest;
    int (*init)(void *, void *, void *, char *);
    int (*shutdown)(void *);
    const struct w_hc_methods *hc_methods;
    const struct w_pipe_methods *ctrl, *intr, *bulk, *isoch;
};
#ifdef WLAA_HOST_TEST
#define W_RWLOCK 0x30
#else
#include <pthread.h>
#define W_RWLOCK sizeof(pthread_rwlock_t)
#endif
struct w_hc {
    char *cname;
    void *pci;
    uint32_t cindex;
    int chid, coid, tid;
    void *pdev;
    uint32_t irq, usb_iid;
    uint8_t rwlock[W_RWLOCK];
    uint32_t num_root_hubs, root_hub_status, bandwidth, max_transfer, max_unaligned,
             align_mask, capabilities, ctrl_retry, hframe;
    void *array_devices, *devices, *dll_hdl, *hc_data;
    const struct w_hc_methods *hc_methods;
    const struct w_pipe_methods *ctrl, *intr, *bulk, *isoch;
};

#define W_TOKEN_SETUP 0x01u
#define W_TOKEN_IN    0x04u
#define W_SG_LIST     0x20u
#define W_LAST        0x80000000u
#define W_PORT_RESET  2u
#define W_SPEED_HIGH  2u
#define W_HC_FAIL     0xffffffffu
#define W_ST_OK       0u
#define W_ST_ERROR    0x0fu
#define W_ST_NOMEM    0x10u

/* transfer record (URB): +4 done, +8 status, +0x34 bytes moved, +0x58 callback */
#define W_URB_DONE 0x04
#define W_URB_STATUS 0x08
#define W_URB_ALEN 0x34
#define W_URB_CALLBACK 0x58
/* endpoint record: +2 address, +12 ours */
#define W_ED_ADDR 2
#define W_ED_PRIV 12
#endif
