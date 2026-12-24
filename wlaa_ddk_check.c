/* Compiled, never shipped: our copy of the driver interface against QNX's. */
#include <pthread.h>
#include <stddef.h>
#include <sys/types.h>
#include <sys/iofunc.h>
#include <sys/dispatch.h>
#include <sys/io-usb.h>
#include "wlaa_ddk.h"
#define SAME(a, b) _Static_assert((a) == (b), #a)
SAME(sizeof(struct w_hc), sizeof(struct _st_USB_Hc));
SAME(sizeof(struct w_hc), 0x9c);
SAME(offsetof(struct w_hc, chid), offsetof(struct _st_USB_Hc, chid));
SAME(offsetof(struct w_hc, coid), offsetof(struct _st_USB_Hc, coid));
SAME(offsetof(struct w_hc, num_root_hubs), offsetof(struct _st_USB_Hc, num_root_hubs));
SAME(offsetof(struct w_hc, hc_methods), offsetof(struct _st_USB_Hc, hc_methods));
SAME(offsetof(struct w_hc, bulk), offsetof(struct _st_USB_Hc, bulk_pipe_methods));
SAME(sizeof(struct w_hc_methods), sizeof(hc_methods_t));
SAME(offsetof(struct w_hc_methods, check_device_connected), offsetof(hc_methods_t, hc_check_device_connected));
SAME(offsetof(struct w_hc_methods, set_port_feature), offsetof(hc_methods_t, hc_set_port_feature));
SAME(sizeof(struct w_pipe_methods), sizeof(hc_pipe_methods_t));
SAME(offsetof(struct w_pipe_methods, abort), offsetof(hc_pipe_methods_t, hc_transfer_abort));
SAME(sizeof(struct w_dll_entry), sizeof(io_usb_dll_entry_t));
SAME(offsetof(struct w_dll_entry, bulk), offsetof(io_usb_dll_entry_t, bulk_pipe_methods));
SAME(W_TOKEN_SETUP, PIPE_FLAGS_TOKEN_SETUP);
SAME(W_TOKEN_IN, PIPE_FLAGS_TOKEN_IN);
SAME(W_SG_LIST, PIPE_FLAGS_MULTI_XFER);
SAME(W_LAST, PIPE_FLAGS_LAST_PACKET);
SAME(W_PORT_RESET, USB_PORT_RESET);
