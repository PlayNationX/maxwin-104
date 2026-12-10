package dev.apkbunker.guard;

import android.content.Context;
import java.io.File;
import java.io.FileOutputStream;
import java.util.Arrays;

/* JADX INFO: loaded from: classes.dex */
public final class a {
    public static final String a = "b.bin";
    public static final String b = "acvb";

    public static void a(Context context, boolean z) {
        byte[] bArrK;
        byte[] bArrM;
        try {
            if (!Native.e()) {
                throw new IllegalStateException();
            }
            bArrK = c.k(context, a);
            if (z) {
                try {
                    bArrM = c.m(context);
                } catch (Throwable unused) {
                    if (0 != 0) {
                        Arrays.fill((byte[]) null, (byte) 0);
                    }
                    if (bArrK != null) {
                        Arrays.fill(bArrK, (byte) 0);
                        return;
                    }
                    return;
                }
            } else {
                bArrM = null;
            }
            int iF = Native.f(bArrK, bArrM);
            if (iF >= 0) {
                System.setProperty(b, "/proc/self/fd/" + iF);
                if (bArrK != null) {
                    Arrays.fill(bArrK, (byte) 0);
                    return;
                }
                return;
            }
            byte[] bArrI = Native.i(bArrK, bArrM);
            if (bArrI == null) {
                throw new IllegalStateException();
            }
            File file = new File(context.getCodeCacheDir(), "b.jsb");
            if (file.exists()) {
                file.delete();
            }
            FileOutputStream fileOutputStream = new FileOutputStream(file);
            fileOutputStream.write(bArrI);
            fileOutputStream.close();
            file.setWritable(false, false);
            System.setProperty(b, file.getAbsolutePath());
            Arrays.fill(bArrI, (byte) 0);
            if (bArrK != null) {
                Arrays.fill(bArrK, (byte) 0);
            }
        } catch (Throwable unused2) {
            bArrK = null;
        }
    }
}
