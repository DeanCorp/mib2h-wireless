/* SPDX-License-Identifier: GPL-3.0-or-later
 * Ours, not upstream's: the two log calls the copied files use, answered by wcp_bt.c. */
#ifndef WLCP_LOG_H
#define WLCP_LOG_H
enum { WL_ERROR = 0, WL_WARN = 1, WL_INFO = 2, WL_DEBUG = 3 };
void wlcp_log(int level, const char *fmt, ...) __attribute__((format(printf, 2, 3)));
#endif
