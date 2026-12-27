/* SPDX-License-Identifier: GPL-3.0-or-later. */
package org.mib2h.reconnect;

import de.vw.mib.asl.internal.smartphoneintegration.common.DeviceASLExtended;
import de.vw.mib.asl.internal.smartphoneintegration.common.SmartPhoneIntegrationGlobalProperyAccessor;
import de.vw.mib.asl.internal.smartphoneintegration.persistence.SmartPhoneIntegrationPersistence;
import de.vw.mib.genericevents.EventGeneric;
import java.io.File;
import java.io.FileOutputStream;
import java.util.Vector;
import org.dsi.ifc.smartphoneintegration.Device;

/**
 * Called from the factory menu's phone start code (tools/PatchReconnect.java names the places).
 * After ONE failed start ("no CarPlay / Android Auto device") or a fatal error the factory never starts that phone by
 * itself again. Here that mark is only set after LIMIT failures in a row, and it is dropped when the phone was away
 * for AWAY_MS and comes back. What the owner chose (no, disconnect) is always marked, as in the factory code.
 * No timers: everything happens in calls the factory code makes anyway. The log has no names or addresses.
 * With the file LOG_ONLY in the log folder nothing is changed, only logged.
 */
public final class Reconnect {
    static final int LIMIT = 3;
    static final long ROW_MS = 600000L;     // failures further apart than this are not "in a row"
    static final long AWAY_MS = 10000L;     // longer than a phone needs to change its USB mode
    static final long STUCK_MS = 60000L;    // "connecting" for longer than this without any news is stuck
    static final long LOG_MAX = 65536L;
    static String dir = "/mnt/ota/mib2h_reconnect";

    static final int NO_NEW = 1, NO_APPLE = 2, DISCONNECT = 3, FATAL = 4, NOT_SUPPORTED = 5;

    private static final String[] STATES = {"disconnected", "CONNECTED", "started", "stopped", "FAILED phone locked",
        "FAILED no MirrorLink device", "FAILED no CarPlay device", "FAILED no Android Auto device", "FAILED timeout",
        "FAILED other", "FAILED no CarLife device"};

    private static final Vector entries = new Vector();
    private static SmartPhoneIntegrationPersistence saved;
    private static String lastList = "";
    private static int menuState;
    private static long news;                // the last change of the menu's state, or report from the USB side
    private static final long begin = System.currentTimeMillis();
    private static final Vector queue = new Vector();
    private static Thread writer;

    private Reconnect() {
    }

    static final class Entry {
        String address;
        int fails;
        long lastFail;
        boolean marked;     // by us, after LIMIT failures; never one of the owner's own
        long goneSince;     // 0: it is there
    }

    /** Every place where the factory code marks a phone. */
    public static synchronized void mark(SmartPhoneIntegrationPersistence p, DeviceASLExtended d, int why) {
        saved = p;
        String reason = why == NO_NEW ? "owner said no to a new phone" : why == NO_APPLE ? "owner said no to a new Apple device"
            : why == DISCONNECT ? "owner disconnected it" : why == FATAL ? "fatal error" : "start failed, not a supported device";
        if (d == null) {
            // the factory code breaks off here (null) and leaves its own state on "connecting"
            if (logOnly()) {
                log("MARK phone already gone, FACTORY CODE BREAKS OFF HERE, ".concat(reason));
                p.addDeviceToBlackList(d);
            } else {
                log("MARK phone already gone, factory error avoided, ".concat(reason));
            }
            return;
        }
        String who = tag(d.getDeviceAddress());
        if ((why == FATAL || why == NOT_SUPPORTED) && !logOnly()) {
            Entry e = entry(d.getDeviceAddress(), true);
            long now = System.currentTimeMillis();
            long gap = now - e.lastFail;
            if (gap < 0L || gap > ROW_MS) e.fails = 0;
            e.fails++;
            e.lastFail = now;
            if (e.fails < LIMIT) {
                log(new StringBuffer("MARK NOT SET, the factory would blacklist it here, dev=").append(who).append(", ").append(reason)
                    .append(", failure ").append(e.fails).append(" of ").append(LIMIT).toString());
                return;
            }
            e.marked = true;
        } else {
            Entry e = entry(d.getDeviceAddress(), false);
            if (e != null) e.marked = false;
        }
        log(new StringBuffer("MARK BLACKLISTED, dev=").append(who).append(", ").append(reason).toString());
        p.addDeviceToBlackList(d);
    }

    /** A new list of phones, before the factory code looks at it. */
    public static synchronized void devices(SmartPhoneIntegrationGlobalProperyAccessor g, SmartPhoneIntegrationPersistence p, Device[] list) {
        if (p != null) saved = p;
        long now = System.currentTimeMillis();
        for (int i = 0; i < entries.size(); i++) {
            Entry e = (Entry) entries.elementAt(i);
            boolean here = false;
            for (int k = 0; list != null && k < list.length; k++) {
                if (list[k] != null && e.address.equals(list[k].getDeviceAddress())) here = true;
            }
            if (!here) {
                if (e.goneSince == 0L) e.goneSince = now;
            } else if (e.goneSince != 0L) {
                long away = now - e.goneSince;
                e.goneSince = 0L;
                if (away >= AWAY_MS || away < 0L) {
                    e.fails = 0;
                    if (e.marked && !logOnly()) unmark(e);
                    e.marked = false;
                }
            }
        }
        int menu = g.getCurrentConnectionState();
        // the factory code ignores every list while it is "connecting" (1 to 4), however long ago that began
        if (menu >= 1 && menu <= 4 && news != 0L && now - news >= STUCK_MS && !g.isCarPlayConnectionConfirmPopupActive()) {
            log(new StringBuffer("STUCK on connecting for ").append((now - news) / 1000L).append(logOnly() ? "s, left as it is" : "s, set back to idle").toString());
            if (!logOnly()) g.setCurrentConnectionState(0);
        }
        StringBuffer b = new StringBuffer("LIST menu=").append(g.getCurrentConnectionState()).append(" usb=").append(g.getDsiConnectionState())
            .append(" call=").append(g.isInternalHFPorOCUCallActive()).append(" waits-for-ignition=").append(g.getClampSOffDisconnectedDevice() != null);
        for (int i = 0; list != null && i < list.length; i++) {
            if (list[i] == null) continue;
            DeviceASLExtended k = known(list[i].getDeviceAddress());
            b.append(" [").append(tag(list[i].getDeviceAddress())).append(" id=").append(list[i].getDeviceID())
                .append(" method=").append(list[i].getConnectionMethod())
                .append(k == null ? " new" : k.isBlacklisted() ? " BLACKLISTED" : " known").append("]");
        }
        String s = b.toString();
        if (!s.equals(lastList)) log(s);
        lastList = s;
    }

    /** The menu changes its own state: 0 idle, 1 to 4 connecting, 5 connected. */
    public static synchronized void menu(int state) {
        news = System.currentTimeMillis();
        if (state != menuState) log(new StringBuffer("MENU ").append(menuState).append(" -> ").append(state).toString());
        menuState = state;
    }

    /** The USB side reports a connection state. */
    public static synchronized void state(SmartPhoneIntegrationGlobalProperyAccessor g, int id, int status, int method) {
        news = System.currentTimeMillis();
        log(new StringBuffer("STATE id=").append(id).append(" ").append(status).append(" ")
            .append(status >= 0 && status < STATES.length ? STATES[status] : "unknown").append(" method=").append(method)
            .append(" menu=").append(g.getCurrentConnectionState()).toString());
        if (status != 1) return;
        DeviceASLExtended[] all = g.getDsiDevicelistASLExtended();
        for (int i = 0; all != null && i < all.length; i++) {
            if (all[i] == null || all[i].getDeviceID() != id) continue;
            Entry e = entry(all[i].getDeviceAddress(), false);
            if (e != null) {
                e.fails = 0;
                e.marked = false;
            }
        }
    }

    public static synchronized void starts(DeviceASLExtended d) {
        log("START by itself, dev=".concat(d == null ? "none" : tag(d.getDeviceAddress())));
    }

    public static synchronized void skipped(DeviceASLExtended d) {
        log("SKIPPED because it is BLACKLISTED, dev=".concat(d == null ? "none" : tag(d.getDeviceAddress())));
    }

    /** Ignition signal S. Off: the factory code disconnects Android Auto and remembers the phone. */
    public static synchronized void ignition(EventGeneric e) throws Exception {
        log(e.getBoolean(0) ? "IGNITION S on" : "IGNITION S off");
    }

    private static void unmark(Entry e) {
        DeviceASLExtended d = known(e.address);
        if (d == null || !d.isBlacklisted()) return;
        d.setBlacklisted(false);
        saved.updateLastConnectedDevices(d);     // saves the list
        log("MARK REMOVED, it was away and is back, dev=".concat(tag(e.address)));
    }

    private static DeviceASLExtended known(String address) {
        DeviceASLExtended[] l = saved == null ? null : saved.getLastConnectedDevicesList();
        for (int i = 0; l != null && address != null && i < l.length; i++) {
            if (l[i] != null && address.equals(l[i].getDeviceAddress())) return l[i];
        }
        return null;
    }

    private static Entry entry(String address, boolean create) {
        String a = address == null ? "" : address;
        for (int i = 0; i < entries.size(); i++) {
            Entry e = (Entry) entries.elementAt(i);
            if (a.equals(e.address)) return e;
        }
        if (!create) return null;
        if (entries.size() >= 10) entries.removeElementAt(0);
        Entry e = new Entry();
        e.address = a;
        entries.addElement(e);
        return e;
    }

    private static boolean logOnly() {
        return new File(dir, "LOG_ONLY").exists();
    }

    /** Four digits that stay the same for one phone and say nothing else about it. */
    static String tag(String address) {
        return address == null ? "none" : Integer.toHexString(0x10000 | (address.hashCode() & 0xffff)).substring(1);
    }

    static void log(String s) {
        long now = System.currentTimeMillis();
        String line = new StringBuffer().append(now).append(" +").append((now - begin) / 1000L).append("s ").append(s).append("\n").toString();
        synchronized (queue) {
            if (writer == null) {
                writer = new Writer();
                writer.setDaemon(true);
                writer.start();
                queue.addElement(new StringBuffer().append(now).append(" +0s MENU STARTED, ").append(logOnly() ? "log only" : "patch on").append("\n").toString());
            }
            if (queue.size() < 200) queue.addElement(line);
            queue.notifyAll();
        }
    }

    static final class Writer extends Thread {
        public void run() {
            while (true) {
                try {
                    StringBuffer b = new StringBuffer();
                    synchronized (queue) {
                        while (queue.size() == 0) queue.wait();
                        for (int i = 0; i < queue.size(); i++) b.append((String) queue.elementAt(i));
                        queue.removeAllElements();
                    }
                    File f = new File(dir, "log.txt");
                    if (!f.getParentFile().isDirectory()) continue;
                    if (f.length() > LOG_MAX) {
                        File old = new File(dir, "log_old.txt");
                        old.delete();
                        if (!f.renameTo(old)) f.delete();
                    }
                    FileOutputStream o = new FileOutputStream(f.getPath(), true);
                    try {
                        o.write(b.toString().getBytes("ISO-8859-1"));
                    } finally {
                        o.close();
                    }
                } catch (Throwable t) {
                    // the log must never disturb the menu
                }
            }
        }
    }
}
