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
 * Something is only changed while the file PATCH_ON is in the log folder. Without it (log only, a cut-off install, after
 * an uninstall) everything goes as in the factory code and is only logged.
 * The factory has its own reset after 45 s, but only for a phone picked by hand (state 1); a start by itself is state 3.
 */
public final class Reconnect {
    static final int LIMIT = 3;
    static final long ROW_MS = 600000L;     // failures further apart than this are not "in a row"
    static final long AWAY_MS = 10000L;     // longer than a phone needs to change its USB mode
    static final long STUCK_MS = 15000L;    // "connecting" for longer than this without any news is stuck
    static final long LOG_MAX = 65536L;
    static final String BUILD = "2";        // in the log's first line: which build runs. Count it up with every card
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
    private static final long begin = now();
    private static final Vector queue = new Vector();
    private static Thread writer;

    private Reconnect() {
    }

    static final class Entry {
        String address;
        int fails;
        long lastFail;
        boolean marked;     // by us, after LIMIT failures; never one of the owner's own, never one that was there before
        boolean lift;       // it was away and is back: take our mark off as soon as the saved list has the phone
        int method;         // how it was last connected; the factory's mark saves the phone without it
        long goneSince;     // 0: it is there
    }

    /** Every place where the factory code marks a phone. True: the factory marks it, as always (its own call, after ours). */
    public static synchronized boolean mark(SmartPhoneIntegrationPersistence p, DeviceASLExtended d, int why) {
        saved = p;
        String reason = why == NO_NEW ? "owner said no to a new phone" : why == NO_APPLE ? "owner said no to a new Apple device"
            : why == DISCONNECT ? "owner disconnected it" : why == FATAL ? "fatal error" : "start failed, not a supported device";
        if (d == null) {
            // the factory code breaks off here (null) and leaves its own state on "connecting"
            if (logOnly()) {
                log("MARK phone already gone, FACTORY CODE BREAKS OFF HERE, ".concat(reason));
                return true;
            }
            log("MARK phone already gone, factory error avoided, ".concat(reason));
            return false;
        }
        String who = tag(d.getDeviceAddress());
        if ((why == FATAL || why == NOT_SUPPORTED) && !logOnly()) {
            Entry e = entry(d.getDeviceAddress(), true);
            DeviceASLExtended k = known(d.getDeviceAddress());
            if (!e.marked && (d.isBlacklisted() || k != null && k.isBlacklisted())) {
                // a late failure after the owner's no: the mark is the owner's and stays
                log(new StringBuffer("MARK was there already and stays, dev=").append(who).append(", ").append(reason).toString());
                return true;
            }
            if (k != null && k.getLastConnectionMethod() != 0) e.method = k.getLastConnectionMethod();
            long now = now();
            long gap = now - e.lastFail;
            if (gap < 0L || gap > ROW_MS) e.fails = 0;
            e.fails++;
            e.lastFail = now;
            if (e.fails < LIMIT) {
                log(new StringBuffer("MARK NOT SET, the factory would blacklist it here, dev=").append(who).append(", ").append(reason)
                    .append(", failure ").append(e.fails).append(" of ").append(LIMIT).toString());
                return false;
            }
            e.marked = true;
        } else {
            Entry e = entry(d.getDeviceAddress(), false);
            if (e != null) {
                e.marked = false;
                e.lift = false;
                e.fails = 0;
            }
        }
        log(new StringBuffer("MARK BLACKLISTED, dev=").append(who).append(", ").append(reason).toString());
        return true;
    }

    /** A new list of phones, before the factory code looks at it. */
    public static synchronized void devices(SmartPhoneIntegrationGlobalProperyAccessor g, SmartPhoneIntegrationPersistence p, Device[] list) {
        if (p != null) saved = p;
        long now = now();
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
                if (away >= AWAY_MS) {     // a clock set back counts as "not long enough"
                    e.fails = 0;
                    e.lift = e.marked;
                }
            }
            if (here && e.lift && !logOnly() && unmark(e)) {
                e.lift = false;
                e.marked = false;
            }
        }
        int menu = g.getCurrentConnectionState();
        if (news > now) news = now;     // the clock was set back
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

    /** The menu changes its own state: 0 idle, 1 to 4 connecting, 5 connected. The same state again is a new start request. */
    public static synchronized void menu(int state) {
        news = now();
        if (state != menuState) log(new StringBuffer("MENU ").append(menuState).append(" -> ").append(state).toString());
        menuState = state;
    }

    /** The USB side reports a connection state. */
    public static synchronized void state(SmartPhoneIntegrationGlobalProperyAccessor g, int id, int status, int method) {
        if (!another(g, id)) news = now();
        log(new StringBuffer("STATE id=").append(id).append(" ").append(status).append(" ")
            .append(status >= 0 && status < STATES.length ? STATES[status] : "unknown").append(" method=").append(method)
            .append(" menu=").append(g.getCurrentConnectionState()).toString());
        if (status != 1) return;
        DeviceASLExtended[] all = g.getDsiDevicelistASLExtended();
        for (int i = 0; all != null && i < all.length; i++) {
            if (all[i] == null || all[i].getDeviceID() != id) continue;
            Entry e = entry(all[i].getDeviceAddress(), false);
            if (e != null) e.fails = 0;     // our mark, if any, stays ours: the factory doesn't take it off here
        }
    }

    /** Is this surely another phone than the one the menu is starting? Not when in doubt: a phone changes its id with its USB mode. */
    private static boolean another(SmartPhoneIntegrationGlobalProperyAccessor g, int id) {
        Device w = g.getPreConnectedDevice();
        DeviceASLExtended[] all = g.getDsiDevicelistASLExtended();
        if (w == null || w.getDeviceAddress() == null || w.getDeviceID() == id) return false;
        for (int i = 0; all != null && i < all.length; i++) {
            if (all[i] != null && all[i].getDeviceID() == id) return !w.getDeviceAddress().equals(all[i].getDeviceAddress());
        }
        return false;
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

    /** False: the saved list doesn't have the phone (yet). */
    private static boolean unmark(Entry e) {
        DeviceASLExtended d = known(e.address);
        if (d == null) return false;
        if (!d.isBlacklisted()) return true;
        d.setBlacklisted(false);
        if (d.getLastConnectionMethod() == 0) d.setLastConnectionMethod(e.method);     // without it the factory doesn't start it
        saved.updateLastConnectedDevices(d);     // saves the list
        log("MARK REMOVED, it was away and is back, dev=".concat(tag(e.address)));
        return true;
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
        if (entries.size() >= 10) {
            int out = 0;     // the oldest one without a mark of ours
            for (int i = entries.size() - 1; i >= 0; i--) if (!((Entry) entries.elementAt(i)).marked) out = i;
            entries.removeElementAt(out);
        }
        Entry e = new Entry();
        e.address = a;
        entries.addElement(e);
        return e;
    }

    private static boolean logOnly() {
        return !new File(dir, "PATCH_ON").exists();
    }

    /** The unit's Java has no other clock (no nanoTime). In the Golf's logs it runs on from 1 January 1970, also on a drive. */
    static long now() {
        return System.currentTimeMillis();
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
                queue.addElement(new StringBuffer().append(now).append(" +0s MENU STARTED, build ").append(BUILD).append(logOnly() ? ", log only" : ", patch on").append("\n").toString());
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
