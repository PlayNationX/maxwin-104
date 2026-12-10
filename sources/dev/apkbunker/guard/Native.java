package dev.apkbunker.guard;

/* JADX INFO: loaded from: classes.dex */
final class Native {
    public static final boolean a;

    private static native boolean n0();

    private static native boolean n1();

    private static native boolean n2();

    private static native boolean n3();

    private static native void n4();

    private static native byte[] n6(byte[] bArr, byte[] bArr2);

    private static native void n7(String str, byte[] bArr);

    private static native int n9(byte[] bArr, byte[] bArr2);

    static {
        boolean z;
        try {
            System.loadLibrary("bunker");
            z = true;
        } catch (Throwable unused) {
            z = false;
        }
        a = z;
    }

    public static boolean e() {
        return a;
    }

    public static boolean a() {
        return n0();
    }

    public static boolean d() {
        return n1();
    }

    public static boolean c() {
        return n2();
    }

    public static boolean b() {
        return n3();
    }

    public static void h() {
        n4();
    }

    public static byte[] i(byte[] bArr, byte[] bArr2) {
        return n6(bArr, bArr2);
    }

    public static void g(String str, byte[] bArr) {
        n7(str, bArr);
    }

    public static int f(byte[] bArr, byte[] bArr2) {
        return n9(bArr, bArr2);
    }
}
