package dev.apkbunker.guard;

import android.content.Context;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.Signature;
import android.os.Build;
import dalvik.system.DexClassLoader;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.lang.reflect.Array;
import java.lang.reflect.Constructor;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.nio.ByteBuffer;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Iterator;
import java.util.List;
import p5ef3dd2981.h;
import p5ef3dd2981.i;

/* JADX INFO: loaded from: classes.dex */
public final class c {
    public static final String a = "d.bin";
    public static final byte[] b = {66, 78, 75, 80};

    public static void g(Context context, ClassLoader classLoader, boolean z, boolean z2) {
        byte[] bArrI;
        byte[] bArrK;
        byte[] bArrM;
        try {
            if (!Native.e()) {
                throw new IllegalStateException();
            }
            bArrK = k(context, a);
            if (z) {
                try {
                    bArrM = m(context);
                } catch (Throwable th) {
                    th = th;
                    bArrI = null;
                    try {
                        throw new RuntimeException(null, th);
                    } catch (Throwable th2) {
                        p(bArrI);
                        p(bArrK);
                        throw th2;
                    }
                }
            } else {
                bArrM = null;
            }
            bArrI = Native.i(bArrK, bArrM);
            try {
                if (bArrI == null) {
                    throw new IllegalStateException();
                }
                List<ByteBuffer> listJ = j(bArrI);
                try {
                    o(context, classLoader, listJ, z2);
                } catch (Throwable unused) {
                    Iterator<ByteBuffer> it = listJ.iterator();
                    while (it.hasNext()) {
                    }
                    n(context, classLoader, listJ, z2);
                }
                p(bArrI);
                p(bArrK);
            } catch (Throwable th3) {
                th = th3;
                throw new RuntimeException(null, th);
            }
        } catch (Throwable th4) {
            th = th4;
            bArrI = null;
            bArrK = null;
        }
    }

    public static byte[] m(Context context) throws Exception {
        Signature[] apkContentsSigners;
        PackageManager packageManager = context.getPackageManager();
        String packageName = context.getPackageName();
        if (Build.VERSION.SDK_INT >= 28) {
            PackageInfo packageInfo = packageManager.getPackageInfo(packageName, 134217728);
            apkContentsSigners = packageInfo.signingInfo == null ? null : packageInfo.signingInfo.getApkContentsSigners();
        } else {
            apkContentsSigners = packageManager.getPackageInfo(packageName, 64).signatures;
        }
        if (apkContentsSigners == null || apkContentsSigners.length == 0) {
            throw new IllegalStateException();
        }
        return MessageDigest.getInstance("SHA-256").digest(apkContentsSigners[0].toByteArray());
    }

    public static void p(byte[] bArr) {
        if (bArr != null) {
            Arrays.fill(bArr, (byte) 0);
        }
    }

    public static List<ByteBuffer> j(byte[] bArr) {
        ByteBuffer byteBufferWrap = ByteBuffer.wrap(bArr);
        for (int i = 0; i < 4; i++) {
            if (byteBufferWrap.get() != b[i]) {
                throw new IllegalStateException();
            }
        }
        int i2 = byteBufferWrap.getInt();
        ArrayList arrayList = new ArrayList(i2);
        for (int i3 = 0; i3 < i2; i3++) {
            byte[] bArr2 = new byte[byteBufferWrap.getInt()];
            byteBufferWrap.get(bArr2);
            arrayList.add(ByteBuffer.wrap(bArr2));
        }
        return arrayList;
    }

    public static void o(Context context, ClassLoader classLoader, List<ByteBuffer> list, boolean z) throws Exception {
        Object objInvoke;
        Object objE = e(classLoader, "pathList");
        Class<?> cls = Class.forName("dalvik.system.DexPathList");
        if (z && Build.VERSION.SDK_INT >= 26) {
            ByteBuffer[] byteBufferArr = (ByteBuffer[]) list.toArray(new ByteBuffer[0]);
            Method declaredMethod = cls.getDeclaredMethod("makeInMemoryDexElements", ByteBuffer[].class, List.class);
            declaredMethod.setAccessible(true);
            objInvoke = declaredMethod.invoke(null, byteBufferArr, new ArrayList());
        } else {
            List<File> listH = h(context, list);
            File file = new File(new File(context.getCodeCacheDir(), "bnk"), "oat");
            file.mkdirs();
            try {
                Method declaredMethod2 = cls.getDeclaredMethod("makeDexElements", List.class, File.class, List.class, ClassLoader.class, Boolean.TYPE);
                declaredMethod2.setAccessible(true);
                objInvoke = declaredMethod2.invoke(null, listH, file, new ArrayList(), classLoader, Boolean.TRUE);
            } catch (NoSuchMethodException unused) {
                Method declaredMethod3 = cls.getDeclaredMethod("makeDexElements", List.class, File.class, List.class, ClassLoader.class);
                declaredMethod3.setAccessible(true);
                objInvoke = declaredMethod3.invoke(null, listH, file, new ArrayList(), classLoader);
            }
        }
        Object objE2 = e(objE, "dexElements");
        int length = Array.getLength(objE2);
        int length2 = Array.getLength(objInvoke);
        Object objNewInstance = Array.newInstance(objE2.getClass().getComponentType(), length + length2);
        System.arraycopy(objE2, 0, objNewInstance, 0, length);
        System.arraycopy(objInvoke, 0, objNewInstance, length, length2);
        l(objE, "dexElements", objNewInstance);
    }

    public static List<File> h(Context context, List<ByteBuffer> list) throws Exception {
        File file = new File(context.getCodeCacheDir(), "bnk");
        file.mkdirs();
        ArrayList arrayList = new ArrayList();
        for (int i = 0; i < list.size(); i++) {
            File file2 = new File(file, i + ".dex");
            if (file2.exists()) {
                file2.delete();
            }
            ByteBuffer byteBuffer = list.get(i);
            byte[] bArr = new byte[byteBuffer.remaining()];
            byteBuffer.get(bArr);
            FileOutputStream fileOutputStream = new FileOutputStream(file2);
            fileOutputStream.write(bArr);
            fileOutputStream.close();
            file2.setWritable(false, false);
            file2.setReadOnly();
            arrayList.add(file2);
        }
        return arrayList;
    }

    public static void n(Context context, ClassLoader classLoader, List<ByteBuffer> list, boolean z) throws Exception {
        ClassLoader classLoaderD;
        ClassLoader parent = classLoader.getParent();
        if (z && Build.VERSION.SDK_INT >= 26) {
            i.a();
            classLoaderD = h.a((ByteBuffer[]) list.toArray(new ByteBuffer[0]), parent);
        } else {
            classLoaderD = d(context, parent, list);
        }
        try {
            a(classLoaderD, context.getApplicationInfo().sourceDir);
        } catch (Throwable unused) {
        }
        try {
            c(classLoader, classLoaderD);
        } catch (Throwable unused2) {
        }
        l(classLoader, "parent", classLoaderD);
    }

    public static void c(ClassLoader classLoader, ClassLoader classLoader2) throws Exception {
        Object objE = e(classLoader, "pathList");
        Object objE2 = e(classLoader2, "pathList");
        b(objE, objE2, "nativeLibraryDirectories");
        b(objE, objE2, "systemNativeLibraryDirectories");
        b(objE, objE2, "nativeLibraryPathElements");
    }

    public static void b(Object obj, Object obj2, String str) {
        try {
            l(obj2, str, e(obj, str));
        } catch (Throwable unused) {
        }
    }

    public static void a(ClassLoader classLoader, String str) throws Exception {
        Object objE = e(classLoader, "pathList");
        Object objE2 = e(objE, "dexElements");
        Class<?> componentType = objE2.getClass().getComponentType();
        Object objI = i(componentType, new File(str));
        int length = Array.getLength(objE2);
        Object objNewInstance = Array.newInstance(componentType, length + 1);
        System.arraycopy(objE2, 0, objNewInstance, 0, length);
        Array.set(objNewInstance, length, objI);
        l(objE, "dexElements", objNewInstance);
    }

    public static Object i(Class<?> cls, File file) throws Exception {
        Class<?> cls2 = Class.forName("dalvik.system.DexFile");
        try {
            Constructor<?> declaredConstructor = cls.getDeclaredConstructor(cls2, File.class);
            declaredConstructor.setAccessible(true);
            return declaredConstructor.newInstance(null, file);
        } catch (NoSuchMethodException unused) {
            Constructor<?> declaredConstructor2 = cls.getDeclaredConstructor(File.class, Boolean.TYPE, File.class, cls2);
            declaredConstructor2.setAccessible(true);
            return declaredConstructor2.newInstance(null, Boolean.FALSE, file, null);
        }
    }

    public static ClassLoader d(Context context, ClassLoader classLoader, List<ByteBuffer> list) throws Exception {
        File file = new File(context.getCodeCacheDir(), "bnk");
        file.mkdirs();
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < list.size(); i++) {
            File file2 = new File(file, i + ".dex");
            if (file2.exists()) {
                file2.delete();
            }
            ByteBuffer byteBuffer = list.get(i);
            byte[] bArr = new byte[byteBuffer.remaining()];
            byteBuffer.get(bArr);
            FileOutputStream fileOutputStream = new FileOutputStream(file2);
            fileOutputStream.write(bArr);
            fileOutputStream.close();
            file2.setWritable(false, false);
            file2.setReadOnly();
            if (sb.length() > 0) {
                sb.append(File.pathSeparator);
            }
            sb.append(file2.getAbsolutePath());
        }
        File file3 = new File(file, "oat");
        file3.mkdirs();
        return new DexClassLoader(sb.toString(), file3.getAbsolutePath(), null, classLoader);
    }

    public static Object e(Object obj, String str) throws Exception {
        Field fieldF = f(obj.getClass(), str);
        fieldF.setAccessible(true);
        return fieldF.get(obj);
    }

    public static void l(Object obj, String str, Object obj2) throws Exception {
        Field fieldF = f(obj.getClass(), str);
        fieldF.setAccessible(true);
        fieldF.set(obj, obj2);
    }

    public static Field f(Class<?> cls, String str) throws NoSuchFieldException {
        while (cls != null) {
            try {
                return cls.getDeclaredField(str);
            } catch (NoSuchFieldException unused) {
                cls = cls.getSuperclass();
            }
        }
        throw new NoSuchFieldException(str);
    }

    public static byte[] k(Context context, String str) throws Exception {
        InputStream inputStreamOpen = context.getAssets().open(str);
        ByteArrayOutputStream byteArrayOutputStream = new ByteArrayOutputStream();
        byte[] bArr = new byte[8192];
        while (true) {
            int i = inputStreamOpen.read(bArr);
            if (i <= 0) {
                inputStreamOpen.close();
                return byteArrayOutputStream.toByteArray();
            }
            byteArrayOutputStream.write(bArr, 0, i);
        }
    }
}
