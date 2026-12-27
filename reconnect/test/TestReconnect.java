/* SPDX-License-Identifier: GPL-3.0-or-later. Runs the factory's own DSIHandler (stock or patched) on the computer. */
import de.vw.mib.asl.internal.smartphoneintegration.common.*;
import de.vw.mib.asl.internal.smartphoneintegration.persistence.SmartPhoneIntegrationPersistence;
import de.vw.mib.asl.internal.smartphoneintegration.target.*;
import java.lang.reflect.*;
import java.nio.file.*;
import java.util.*;
import org.dsi.ifc.smartphoneintegration.Device;

public class TestReconnect {
    static sun.misc.Unsafe U;
    static int fails, passes, starts;

    static class Saved extends SmartPhoneIntegrationPersistence {
        List<DeviceASLExtended> l;
        int adds;
        boolean broken;
        Saved() { super(null); }
        public void updateLastConnectedDevices(DeviceASLExtended d) { l.remove(d); l.add(0, d); }
        public DeviceASLExtended[] getLastConnectedDevicesList() { return l.toArray(new DeviceASLExtended[0]); }
        public void addDeviceToBlackList(DeviceASLExtended d) { adds++; if (broken) throw new IllegalStateException("disk"); d.setBlacklisted(true); updateLastConnectedDevices(d); }
    }
    static class Target extends HsmTarget {
        Saved p; List<String> dsi;
        Target() throws Exception { super(null, 0); }
        public SmartPhoneIntegrationPersistence getPersistence() { return p; }
        public ASLHandler getASLHandler() { return asl; }
        public org.dsi.ifc.smartphoneintegration.DSISmartphoneIntegration getDSISmartphoneIntegration() {
            return (org.dsi.ifc.smartphoneintegration.DSISmartphoneIntegration) proxy(org.dsi.ifc.smartphoneintegration.DSISmartphoneIntegration.class, dsi);
        }
        ASLHandler asl;
    }

    static class Asl extends ASLHandler {
        Asl() { super(null); }
        public void updateExlapServerData(boolean b) { }     // other parts of the menu, not there on a computer
        public void connectDevice(Device d, int method, int state) { starts++; }
        public void updateConnectionFailedPopupPropertiesToModel(int m) { }
    }

    static Object proxy(Class<?> c, List<String> calls) {
        return Proxy.newProxyInstance(TestReconnect.class.getClassLoader(), new Class<?>[] {c}, (o, m, a) -> {
            if (calls != null) calls.add(m.getName());
            Class<?> r = m.getReturnType();
            return r == boolean.class ? (Object) false : r == int.class ? (Object) 0 : r.isInterface() ? proxy(r, null) : null;
        });
    }

    static void ok(boolean b, String s) {
        if (b) passes++; else { fails++; System.out.println("FAIL " + s); }
    }

    static Object call(Object o, String n, Object... a) throws Throwable {
        for (Method m : DSIHandler.class.getDeclaredMethods()) {
            if (!m.getName().equals(n)) continue;
            m.setAccessible(true);
            try { return m.invoke(o, a); } catch (InvocationTargetException e) { throw e.getCause(); }
        }
        throw new Exception(n);
    }

    static long clock(Class<?> rc) throws Exception {
        Method m = rc.getDeclaredMethod("now"); m.setAccessible(true);
        return (Long) m.invoke(null);
    }

    /** As the patched places do it: ours is asked, the factory marks. */
    static void doMark(Method mark, Saved p, DeviceASLExtended e, int why) throws Exception {
        if ((Boolean) mark.invoke(null, p, e, why)) p.addDeviceToBlackList(e);
    }

    static Device dev(int id, String a) { return new Device(id, "phone", 1, a, 4); }

    public static void main(String[] a) throws Throwable {
        boolean patched = a[0].equals("patched"), logOnly = a[0].equals("logonly");
        Path dir = Paths.get(a[1]);
        Files.createDirectories(dir);
        if (patched) Files.write(dir.resolve("PATCH_ON"), new byte[0]);
        Class<?> rc = null;
        if (patched || logOnly) {
            rc = Class.forName("org.mib2h.reconnect.Reconnect");
            Field f = rc.getDeclaredField("dir"); f.setAccessible(true); f.set(null, dir.toString());
        }
        Field uf = sun.misc.Unsafe.class.getDeclaredField("theUnsafe"); uf.setAccessible(true); U = (sun.misc.Unsafe) uf.get(null);
        Class<?> sm = Class.forName("de.vw.mib.asl.framework.internal.framework.ServiceManager", true, TestReconnect.class.getClassLoader());
        for (Field f : sm.getDeclaredFields()) {
            if (!Modifier.isStatic(f.getModifiers()) || !f.getType().isInterface()) continue;
            U.putObject(U.staticFieldBase(f), U.staticFieldOffset(f), proxy(f.getType(), null));
        }
        Saved p = (Saved) U.allocateInstance(Saved.class); p.l = new ArrayList<>();
        Target t = (Target) U.allocateInstance(Target.class); t.p = p; t.dsi = new ArrayList<>();
        t.asl = (ASLHandler) U.allocateInstance(Asl.class);
        for (Class<?> k = ASLHandler.class; k != null; k = k.getSuperclass()) for (Field f : k.getDeclaredFields())
            if (!Modifier.isStatic(f.getModifiers()) && f.getType().isAssignableFrom(HsmTarget.class) && f.getType() != Object.class) U.putObject(t.asl, U.objectFieldOffset(f), t);
        for (Class<?> k = HsmTarget.class; k != null; k = k.getSuperclass()) for (Field f : k.getDeclaredFields())
            if (!Modifier.isStatic(f.getModifiers()) && f.getType().isInterface()) U.putObject(t, U.objectFieldOffset(f), proxy(f.getType(), null));
        DSIHandler h = new DSIHandler(t);
        for (Field f : SmartPhoneIntegrationHelper.class.getDeclaredFields()) if (f.getType() == HsmTarget.class) U.putObject(U.staticFieldBase(f), U.staticFieldOffset(f), t);
        SmartPhoneIntegrationGlobalProperyAccessor g = SmartPhoneIntegrationGlobalProperyAccessor.getInstance();
        for (Field f : g.getClass().getDeclaredFields()) if (!Modifier.isStatic(f.getModifiers()) && f.getType() == HsmTarget.class) U.putObject(g, U.objectFieldOffset(f), t);
        Device d = dev(7, "usb:secret-serial-123");
        g.setDsiDevicelist(new Device[] {d});

        // one failed start
        DeviceASLExtended e = g.getDsiDevicelistASLExtended()[0];
        p.updateLastConnectedDevices(e);
        g.setCurrentConnectionState(1);
        call(h, "handleConnectionNotSupported", 7, 4);
        ok(g.getCurrentConnectionState() == 0, "state is idle after a failure");
        ok(e.isBlacklisted() == !patched, "one failure: blacklisted=" + e.isBlacklisted());
        if (patched) {
            call(h, "handleConnectionNotSupported", 7, 4);
            ok(!e.isBlacklisted(), "two failures: not marked");
            call(h, "handleConnectionNotSupported", 7, 4);
            ok(e.isBlacklisted(), "three in a row: marked");
        }
        // the phone is gone when the failure arrives
        g.setDsiDevicelist(new Device[0]);
        g.setCurrentConnectionState(1);
        boolean broke = false;
        try { call(h, "handleConnectionNotSupported", 7, 4); } catch (NullPointerException x) { broke = true; }
        ok(broke == !patched, "phone gone: the factory code breaks off=" + broke);
        ok((g.getCurrentConnectionState() == 0) == patched, "phone gone: state " + g.getCurrentConnectionState());
        System.out.println(a[0] + ": phone gone at the failure -> " + (broke ? "breaks off, state stays " : "handled, state ") + g.getCurrentConnectionState());

        // the same phone comes back, with no mark on it: does the menu start it?
        e.setBlacklisted(false);
        e.setLastConnectionMethod(8);
        g.getFeatureSupport().setCoding(true, true, true, true, true);
        g.getFeatureSupport().setSWAPState(15);
        starts = 0;
        call(h, "handleDsiApiUpdateDiscoveredDevices", (Object) new Device[0]);
        call(h, "handleDsiApiUpdateDiscoveredDevices", (Object) new Device[] {d});
        System.out.println(a[0] + ": the phone comes back -> " + (starts > 0 ? "started" : "ignored"));
        ok((starts > 0) == patched, "phone comes back: starts=" + starts);
        // control: the same list with the menu idle, first unmarked, then marked
        for (int mark = 0; mark < 2; mark++) {
            g.setCurrentConnectionState(0);
            p.l.get(0).setBlacklisted(mark == 1);
            starts = 0;
            call(h, "handleDsiApiUpdateDiscoveredDevices", (Object) new Device[0]);
            call(h, "handleDsiApiUpdateDiscoveredDevices", (Object) new Device[] {d});
            ok(starts == 1 - mark, "idle, marked=" + mark + ": starts=" + starts);
        }
        e = p.l.get(0);

        if (rc != null) {
            Method m = rc.getMethod("devices", SmartPhoneIntegrationGlobalProperyAccessor.class, SmartPhoneIntegrationPersistence.class, Device[].class);
            Method mark = rc.getMethod("mark", SmartPhoneIntegrationPersistence.class, DeviceASLExtended.class, int.class);
            Method state = rc.getMethod("state", SmartPhoneIntegrationGlobalProperyAccessor.class, int.class, int.class, int.class);
            Field ef = rc.getDeclaredField("entries"); ef.setAccessible(true);
            Vector<?> es = (Vector<?>) ef.get(null);
            m.invoke(null, g, p, new Device[] {d});
            if (patched) {
                Object en = es.elementAt(0);
                Field gone = en.getClass().getDeclaredField("goneSince"); gone.setAccessible(true);
                m.invoke(null, g, p, new Device[0]);
                ok(gone.getLong(en) != 0L, "away is noticed");
                m.invoke(null, g, p, new Device[] {d});
                ok(e.isBlacklisted(), "a short USB change keeps the mark");
                m.invoke(null, g, p, new Device[0]);
                gone.setLong(en, clock(rc) - 11000L);
                m.invoke(null, g, p, new Device[] {d});
                ok(!e.isBlacklisted(), "unplugged and back: mark dropped");
                // the owner's own choice stays, also after a replug and after our own marks
                for (int i = 0; i < 3; i++) doMark(mark, p, e, 5);
                doMark(mark, p, e, 3);
                m.invoke(null, g, p, new Device[0]);
                gone.setLong(en, clock(rc) - 11000L);
                m.invoke(null, g, p, new Device[] {d});
                ok(e.isBlacklisted(), "the owner's disconnect survives a replug");
                // a good connection starts the count again
                e.setBlacklisted(false);
                g.setDsiDevicelist(new Device[] {d});
                doMark(mark, p, e, 5); doMark(mark, p, e, 4);
                state.invoke(null, g, 7, 1, 4);
                doMark(mark, p, e, 5); doMark(mark, p, e, 5);
                ok(!e.isBlacklisted(), "a good connection starts the count again");
            } else {
                ok(e.isBlacklisted(), "log only keeps the factory mark");
            }
            // connecting, the phone vanishes, the USB side never says anything, the phone comes back
            Field nf = rc.getDeclaredField("news"); nf.setAccessible(true);
            for (int s = 1; s <= 4; s++) for (long age : new long[] {14000L, 16000L}) {
                g.setCurrentConnectionState(s);
                p.l.get(0).setBlacklisted(false);
                nf.setLong(null, clock(rc) - age);
                starts = 0;
                call(h, "handleDsiApiUpdateDiscoveredDevices", (Object) new Device[0]);
                call(h, "handleDsiApiUpdateDiscoveredDevices", (Object) new Device[] {d});
                ok(starts == (patched && age > 15000L ? 1 : 0), "stuck in " + s + " for " + age + ": starts=" + starts);
            }
            g.setCurrentConnectionState(5);
            nf.setLong(null, clock(rc) - 3600000L);
            m.invoke(null, g, p, new Device[] {d});
            ok(g.getCurrentConnectionState() == 5, "a long good connection is left alone");
            if (patched) TestFindings.run(rc, h, p, g);
            // through the whole patched entry points, with no phone in reach
            call(h, "handleDsiApiUpdateDeviceConnectionState", 7, 8, 4);
            g.setCurrentConnectionState(1);
            call(h, "handleDsiApiUpdateDiscoveredDevices", (Object) new Device[] {d});
            Thread.sleep(400);
            String log = new String(Files.readAllBytes(dir.resolve("log.txt")), "ISO-8859-1");
            ok(!log.contains("secret") && !log.contains("usb:") && !log.contains("[phone"), "no address or name in the log");
            ok(log.contains(patched ? "patch on" : "log only"), "the log says which mode");
            ok(log.contains("STATE id=7 8 FAILED timeout"), "state line");
            ok(log.contains("LIST menu=1"), "list line shows the menu's state");
            System.out.print(log.replaceAll("(?m)^\\d+ ", "  "));
        }
        System.out.println(a[0] + ": " + passes + " passed, " + fails + " failed");
        System.exit(fails == 0 ? 0 : 1);
    }
}
