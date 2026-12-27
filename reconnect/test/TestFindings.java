/* SPDX-License-Identifier: GPL-3.0-or-later. The event orders from the review of 27 December 2026, on the factory's own DSIHandler. */
import de.vw.mib.asl.internal.smartphoneintegration.common.*;
import java.lang.reflect.*;
import java.util.*;
import org.dsi.ifc.smartphoneintegration.Device;

/** Called by TestReconnect at its end, patch mode only. */
final class TestFindings {
    static Class<?> rc;
    static Method list, mark, state, menu;
    static Object h;
    static TestReconnect.Saved p;
    static SmartPhoneIntegrationGlobalProperyAccessor g;
    static int n = 100;

    static long clock() throws Exception {
        try { Method m = rc.getDeclaredMethod("now"); m.setAccessible(true); return (Long) m.invoke(null); }
        catch (NoSuchMethodException e) { return System.currentTimeMillis(); }
    }
    static Object entry(String a) throws Exception {
        Field f = rc.getDeclaredField("entries"); f.setAccessible(true);
        for (Object e : (Vector<?>) f.get(null)) { Field k = e.getClass().getDeclaredField("address"); k.setAccessible(true); if (a.equals(k.get(e))) return e; }
        return null;
    }
    static void set(Object o, String f, long v) throws Exception { Field x = o.getClass().getDeclaredField(f); x.setAccessible(true); x.setLong(o, v); }
    static void news(long age) throws Exception { Field f = rc.getDeclaredField("news"); f.setAccessible(true); f.setLong(null, clock() - age); }
    static void lists(Device... d) throws Throwable { TestReconnect.call(h, "handleDsiApiUpdateDiscoveredDevices", (Object) d); }
    static void status(int id, int s) throws Throwable { TestReconnect.call(h, "handleDsiApiUpdateDeviceConnectionState", id, s, 4); }
    static void fail(int id) throws Throwable { g.setCurrentConnectionState(3); g.resetDsiConnectionState(); status(id, 6); }
    static boolean marked(Device d) { for (DeviceASLExtended e : p.l) if (d.getDeviceAddress().equals(e.getDeviceAddress())) return e.isBlacklisted(); return false; }
    static DeviceASLExtended now(int id) { return SmartPhoneIntegrationHelper.getDeviceFromId(id); }
    static Device phone() throws Throwable {
        Device d = TestReconnect.dev(++n, "usb:phone-" + n);
        p.l.clear();
        g.setCurrentConnectionState(0);
        lists();
        DeviceASLExtended e = new DeviceASLExtended(d); e.setLastConnectionMethod(4); p.l.add(e);
        lists(d);
        return d;
    }
    static void replug(Device d) throws Throwable {
        g.setCurrentConnectionState(0);
        lists();
        Object e = entry(d.getDeviceAddress());
        if (e != null) set(e, "goneSince", clock() - 11000L);
        TestReconnect.starts = 0;
        lists(d);
    }
    static void ok(boolean b, String s) { TestReconnect.ok(b, s); }

    static void run(Class<?> c, Object handler, TestReconnect.Saved saved, SmartPhoneIntegrationGlobalProperyAccessor acc) throws Throwable {
        rc = c; h = handler; p = saved; g = acc;
        for (Method m : c.getMethods()) if (m.getName().equals("mark")) mark = m;
        // R1: the owner's no, then a late failure the firmware does not filter out
        for (int why = 1; why <= 3; why++) {
            Device d = phone();
            fail(d.getDeviceID()); fail(d.getDeviceID());
            Object r = mark.invoke(null, p, now(d.getDeviceID()), why);
            if (r != null && (Boolean) r) p.addDeviceToBlackList(now(d.getDeviceID()));
            fail(d.getDeviceID());
            replug(d);
            ok(marked(d) && TestReconnect.starts == 0, "R1 owner's no (" + why + ") then a late failure: marked=" + marked(d) + " starts=" + TestReconnect.starts);
        }
        // R1 control: without the owner's no, the same phone does start again
        Device d = phone();
        for (int i = 0; i < 3; i++) fail(d.getDeviceID());
        ok(marked(d), "three failures: marked");
        replug(d);
        ok(!marked(d) && TestReconnect.starts == 1, "three failures, replug: starts=" + TestReconnect.starts);
        // R7: a report "connected" after our mark, then a replug
        d = phone();
        for (int i = 0; i < 3; i++) fail(d.getDeviceID());
        status(d.getDeviceID(), 1);
        replug(d);
        ok(!marked(d), "R7 late connected: our mark is still lifted");
        // R7: the saved list is not there yet when the phone is back
        d = phone();
        for (int i = 0; i < 3; i++) fail(d.getDeviceID());
        List<DeviceASLExtended> keep = new ArrayList<>(p.l);
        p.l.clear(); replug(d); p.l.clear(); p.l.addAll(keep);
        g.setCurrentConnectionState(0); lists(d);
        ok(!marked(d), "R7 saved list late: our mark is still lifted");
        // R7: ten other phones that failed
        d = phone();
        for (int i = 0; i < 3; i++) fail(d.getDeviceID());
        keep = new ArrayList<>(p.l);
        for (int i = 0; i < 11; i++) { Device o = phone(); fail(o.getDeviceID()); }
        p.l.clear(); p.l.addAll(keep);
        replug(d);
        ok(!marked(d), "R7 after eleven other phones: our mark is still lifted");
        // R6: another phone's report is no news about this one
        d = phone();
        Device o = TestReconnect.dev(++n, "usb:other-" + n);
        lists(d, o);
        g.setPreConnectedDevice(d); g.setCurrentConnectionState(3); news(16000L);
        status(o.getDeviceID(), 0 + 3);
        lists(o);
        ok(g.getCurrentConnectionState() != 3, "R6 another phone's report: menu=" + g.getCurrentConnectionState());
        d = phone();
        g.setPreConnectedDevice(d); g.setCurrentConnectionState(3); news(16000L);
        status(d.getDeviceID(), 1);
        lists();
        ok(g.getCurrentConnectionState() == 3, "R6 control, this phone's own report counts: menu=" + g.getCurrentConnectionState());
        d = phone();
        g.setPreConnectedDevice(d); g.setCurrentConnectionState(3); news(16000L);
        g.setCurrentConnectionState(3);
        lists();
        ok(g.getCurrentConnectionState() == 3, "R6 a new start request (same state again) gets its own 15 seconds: menu=" + g.getCurrentConnectionState());
        // the clock is set back while the phone is away: that is no long absence
        d = phone();
        for (int i = 0; i < 3; i++) fail(d.getDeviceID());
        g.setCurrentConnectionState(0); lists();
        set(entry(d.getDeviceAddress()), "goneSince", clock() + 5000L);
        lists(d);
        ok(marked(d), "clock set back: the mark stays");
        g.setPreConnectedDevice(d); g.setCurrentConnectionState(3); news(-3600000L);
        lists(); news(16000L); lists();
        ok(g.getCurrentConnectionState() == 0, "clock set back: still not stuck for ever");
        // R8: one factory call per mark, and its error stays the factory's
        d = phone();
        fail(d.getDeviceID()); fail(d.getDeviceID());
        p.adds = 0; p.broken = true;
        try { fail(d.getDeviceID()); } catch (IllegalStateException e) { }
        p.broken = false;
        ok(p.adds == 1, "R8 factory call that breaks off is made " + p.adds + " times");
    }
}
