/* SPDX-License-Identifier: GPL-3.0-or-later. Host build tool, never installed on the unit. */
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.security.MessageDigest;
import java.util.stream.Stream;
import org.objectweb.asm.ClassReader;
import org.objectweb.asm.ClassWriter;
import org.objectweb.asm.Opcodes;
import org.objectweb.asm.Type;
import org.objectweb.asm.tree.*;

/**
 * Puts guarded calls to org.mib2h.reconnect.Reconnect into the P4521 menu classes DSIHandler, ASLEventHandler, ASLHandler.
 *   PatchReconnect <stock classes> <helper classes> <out>
 */
public final class PatchReconnect {
    static final String P = "de/vw/mib/asl/internal/smartphoneintegration/", H = "org/mib2h/reconnect/Reconnect";
    static final String GPA = "L" + P + "common/SmartPhoneIntegrationGlobalProperyAccessor;", DEV = "L" + P + "common/DeviceASLExtended;";
    static final String PER = P + "persistence/SmartPhoneIntegrationPersistence", TGT = P + "target/HsmTarget", DSI = P + "target/DSIHandler";
    // MHI2_ER_VWG13_P4521 MU1367, converted with luka-dev/jxe2jar @9eeb45bb
    static final String[][] PINS = {
        {"common/SmartPhoneIntegrationGlobalProperyAccessor", "a3bceef13feb8bfb4285b54551d62dcf755895cf547119ac29f0bc782a5c0625"},
        {"target/DSIHandler", "038271d4af5de743fb1119afe59977a33ac49ae6aa24fa9e1d0106e744370bd7"},
        {"target/ASLEventHandler", "3f1ab776b898593f1efe93ccc6c84ec85cb03e8e0b94afe393176b5af77de1c4"},
        {"target/ASLHandler", "6b0f6ca11cebf52f0117006d938bacc4f0e4b4d26c0dbf867e82bd3a78055be3"}};

    static void need(boolean ok, String s) {
        if (!ok) throw new IllegalStateException(s);
    }

    static MethodNode method(ClassNode c, String name) {
        MethodNode r = null;
        for (MethodNode m : c.methods) {
            if (!m.name.equals(name)) continue;
            need(r == null, "two " + name);
            r = m;
        }
        need(r != null, "no " + name);
        return r;
    }

    /** A call at the start of a method. If it fails, the method goes on as if it weren't there. */
    static void first(ClassNode c, String name, AbstractInsnNode[] args, String call, String desc) throws Exception {
        MethodNode m = method(c, name);
        InsnList l = new InsnList();
        for (AbstractInsnNode a : args) l.add(a);
        MethodInsnNode h = new MethodInsnNode(Opcodes.INVOKESTATIC, H, call, desc, false);
        l.add(h);
        m.instructions.insert(l);
        Guard.wrapCall(c.name, m, h, Guard.popArgsReturnZero(desc));
    }

    /** Ours is asked before every addDeviceToBlackList call. The factory's own call stays, outside the guard; if ours fails, it is made. */
    static int marks(ClassNode c, int[] why) throws Exception {
        int n = 0;
        for (MethodNode m : c.methods) {
            for (AbstractInsnNode i : m.instructions.toArray()) {
                if (!(i instanceof MethodInsnNode) || !((MethodInsnNode) i).name.equals("addDeviceToBlackList")) continue;
                need(n < why.length && ((MethodInsnNode) i).owner.equals(PER), "unexpected mark in " + m.name);
                MethodInsnNode h = new MethodInsnNode(Opcodes.INVOKESTATIC, H, "mark", "(L" + PER + ";" + DEV + "I)Z", false);
                LabelNode no = new LabelNode(), end = new LabelNode();
                InsnList ask = new InsnList(), skip = new InsnList(), back = new InsnList();
                ask.add(new InsnNode(Opcodes.DUP2));
                ask.add(new InsnNode(Opcodes.ICONST_0 + why[n++]));
                ask.add(h);
                ask.add(new JumpInsnNode(Opcodes.IFEQ, no));
                m.instructions.insertBefore(i, ask);
                skip.add(new JumpInsnNode(Opcodes.GOTO, end));
                skip.add(no);
                skip.add(new InsnNode(Opcodes.POP2));
                skip.add(end);
                m.instructions.insert(i, skip);
                for (int k = 0; k < 3; k++) back.add(new InsnNode(Opcodes.POP));
                back.add(new InsnNode(Opcodes.ICONST_1));
                Guard.wrapCall(c.name, m, h, back);
            }
        }
        return n;
    }

    static AbstractInsnNode v(int op, int n) {
        return new VarInsnNode(op, n);
    }

    static AbstractInsnNode props() {
        return new MethodInsnNode(Opcodes.INVOKESPECIAL, DSI, "getGlobalProperties", "()" + GPA, false);
    }

    public static void main(String[] a) throws Exception {
        Path stock = Paths.get(a[0]), helper = Paths.get(a[1]), out = Paths.get(a[2]);
        for (String[] pin : PINS) {
            byte[] b = Files.readAllBytes(stock.resolve(P + pin[0] + ".class"));
            StringBuilder s = new StringBuilder();
            for (byte x : MessageDigest.getInstance("SHA-256").digest(b)) s.append(String.format("%02x", x));
            need(s.toString().equals(pin[1]), pin[0] + " is not the P4521 class: " + s);
            ClassNode c = new ClassNode();
            new ClassReader(b).accept(c, 0);
            need(c.version == 46 || c.version == 49, "class version " + c.version);
            if (c.version == 49) {      // the converter's label; nothing in it needs more than 46, which every jar on this unit has
                for (MethodNode m : c.methods) {
                    need((m.access & (Opcodes.ACC_BRIDGE | Opcodes.ACC_VARARGS)) == 0 && m.signature == null, "Java 5 method " + m.name);
                    for (AbstractInsnNode i : m.instructions.toArray()) need(!(i instanceof LdcInsnNode && ((LdcInsnNode) i).cst instanceof Type), "class constant");
                }
                c.version = 46;
            }
            if (pin[0].endsWith("DSIHandler")) {
                first(c, "handleDsiApiUpdateDeviceConnectionState", new AbstractInsnNode[] {v(Opcodes.ALOAD, 0), props(),
                    v(Opcodes.ILOAD, 1), v(Opcodes.ILOAD, 2), v(Opcodes.ILOAD, 3)}, "state", "(" + GPA + "III)V");
                first(c, "handleDsiApiUpdateDiscoveredDevices", new AbstractInsnNode[] {v(Opcodes.ALOAD, 0), props(),
                    v(Opcodes.ALOAD, 0), new FieldInsnNode(Opcodes.GETFIELD, DSI, "target", "L" + TGT + ";"),
                    new MethodInsnNode(Opcodes.INVOKEVIRTUAL, TGT, "getPersistence", "()L" + PER + ";", false), v(Opcodes.ALOAD, 1)},
                    "devices", "(" + GPA + "L" + PER + ";[Lorg/dsi/ifc/smartphoneintegration/Device;)V");
                first(c, "handleUpdateDiscoveredDevicesLastConnectedDeviceIsNotBlackListed", new AbstractInsnNode[] {v(Opcodes.ALOAD, 1)}, "starts", "(" + DEV + ")V");
                first(c, "handleUpdateDiscoveredDevicesLastConnectedDeviceIsBlackListed", new AbstractInsnNode[] {v(Opcodes.ALOAD, 1)}, "skipped", "(" + DEV + ")V");
                need(marks(c, new int[] {5}) == 1, "marks in DSIHandler");
            } else if (pin[0].endsWith("ASLEventHandler")) {
                need(marks(c, new int[] {1, 2, 3, 4}) == 4, "marks in ASLEventHandler");
            } else if (pin[0].startsWith("common/")) {
                first(c, "setCurrentConnectionState", new AbstractInsnNode[] {v(Opcodes.ILOAD, 1)}, "menu", "(I)V");
            } else {
                first(c, "handleClampSSwitch", new AbstractInsnNode[] {v(Opcodes.ALOAD, 1)}, "ignition", "(Lde/vw/mib/genericevents/EventGeneric;)V");
            }
            Guard.checkAllGuarded(c, "org/mib2h/");
            write(out, c, ClassWriter.COMPUTE_MAXS);
        }
        try (Stream<Path> w = Files.walk(helper)) {
            for (Path f : (Iterable<Path>) w.filter(x -> x.toString().endsWith(".class")).sorted()::iterator) {
                ClassNode c = new ClassNode();
                new ClassReader(Files.readAllBytes(f)).accept(c, ClassReader.SKIP_FRAMES);
                for (MethodNode m : c.methods) {
                    for (AbstractInsnNode i : m.instructions.toArray()) {
                        need(!(i instanceof InvokeDynamicInsnNode), "invokedynamic in " + c.name);
                        need(!(i instanceof LdcInsnNode && ((LdcInsnNode) i).cst instanceof Type), "class literal in " + c.name);
                        need(!(i instanceof MethodInsnNode && ((MethodInsnNode) i).owner.equals("java/lang/StringBuilder")), "StringBuilder in " + c.name);
                    }
                }
                c.version = 46;
                write(out, c, 0);
            }
        }
    }

    static void write(Path out, ClassNode c, int flags) throws Exception {
        ClassWriter w = new ClassWriter(flags);
        c.accept(w);
        Path f = out.resolve(c.name + ".class");
        Files.createDirectories(f.getParent());
        Files.write(f, w.toByteArray());
    }
}
