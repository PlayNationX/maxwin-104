package p5ef3dd2981;

import android.content.Context;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.Signature;
import android.os.Build;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.InputStream;
import java.net.NetworkInterface;
import java.security.MessageDigest;
import java.util.Enumeration;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;

/* JADX INFO: loaded from: classes.dex */
public final class f {
    public static final char[] a = "0123456789abcdef".toCharArray();

    public static boolean m(Context context, String str) {
        if (str != null && str.length() != 0) {
            try {
                Signature[] signatureArrB = b(context);
                if (signatureArrB != null && signatureArrB.length != 0) {
                    MessageDigest messageDigest = MessageDigest.getInstance("SHA-256");
                    for (Signature signature : signatureArrB) {
                        messageDigest.reset();
                        if (n(messageDigest.digest(signature.toByteArray())).equalsIgnoreCase(str)) {
                            return false;
                        }
                    }
                    return true;
                }
            } catch (Throwable unused) {
            }
        }
        return false;
    }

    public static Signature[] b(Context context) throws Exception {
        PackageManager packageManager = context.getPackageManager();
        String packageName = context.getPackageName();
        if (Build.VERSION.SDK_INT >= 28) {
            PackageInfo packageInfo = packageManager.getPackageInfo(packageName, 134217728);
            if (packageInfo.signingInfo == null) {
                return null;
            }
            return packageInfo.signingInfo.getApkContentsSigners();
        }
        return packageManager.getPackageInfo(packageName, 64).signatures;
    }

    public static boolean k(Context context) {
        try {
            String str = Build.TAGS;
            if (str != null && str.contains("test-keys")) {
                return true;
            }
            String[] strArr = {"/system/bin/", "/system/xbin/", "/sbin/", "/su/bin/", "/vendor/bin/", "/product/bin/", "/system_ext/bin/", "/data/local/xbin/", "/data/local/bin/"};
            for (int i = 0; i < 9; i++) {
                if (new File(strArr[i] + "su").exists()) {
                    return true;
                }
            }
            String[] strArr2 = {"com.topjohnwu.magisk", "io.github.huskydg.magisk", "eu.chainfire.supersu", "com.koushikdutta.superuser", "me.weishu.kernelsu", "com.kingroot.kinguser"};
            PackageManager packageManager = context.getPackageManager();
            for (int i2 = 0; i2 < 6; i2++) {
                try {
                    packageManager.getPackageInfo(strArr2[i2], 0);
                    return true;
                } catch (PackageManager.NameNotFoundException unused) {
                }
            }
        } catch (Throwable unused2) {
        }
        return false;
    }

    public static boolean d(Context context) {
        int i;
        try {
            try {
                Class.forName("de.robv.android.xposed.XposedBridge");
                return true;
            } catch (ClassNotFoundException unused) {
                StackTraceElement[] stackTrace = new Throwable().getStackTrace();
                int length = stackTrace.length;
                while (i < length) {
                    String className = stackTrace[i].getClassName();
                    i = (className.startsWith("de.robv.android.xposed") || className.startsWith("org.lsposed")) ? 0 : i + 1;
                    return true;
                }
                String[] strArr = {"de.robv.android.xposed.installer", "org.lsposed.manager", "io.github.lsposed.manager", "org.meowcat.edxposed.manager", "com.saurik.substrate"};
                PackageManager packageManager = context.getPackageManager();
                for (int i2 = 0; i2 < 5; i2++) {
                    try {
                        packageManager.getPackageInfo(strArr[i2], 0);
                        return true;
                    } catch (PackageManager.NameNotFoundException unused2) {
                    }
                }
                return false;
            }
        } catch (Throwable unused3) {
            return false;
        }
    }

    public static boolean c() {
        try {
            String strL = l(Build.FINGERPRINT);
            String strL2 = l(Build.MODEL);
            String strL3 = l(Build.PRODUCT);
            String strL4 = l(Build.DEVICE);
            String strL5 = l(Build.BRAND);
            String strL6 = l(Build.HARDWARE);
            String strL7 = l(Build.MANUFACTURER);
            if (!strL.startsWith("generic") && !strL.startsWith("unknown") && !strL.contains("vbox") && !strL.contains("emulator") && !strL.contains("sdk_gphone") && !strL2.contains("google_sdk") && !strL2.contains("Emulator") && !strL2.contains("Android SDK built for") && !strL6.contains("goldfish") && !strL6.contains("ranchu") && !strL6.contains("vbox86") && !strL3.contains("sdk") && !strL3.contains("vbox") && !strL3.contains("emulator") && !strL3.contains("gphone")) {
                return (strL5.startsWith("generic") && strL4.startsWith("generic")) || strL7.contains("Genymotion");
            }
            return true;
        } catch (Throwable unused) {
            return false;
        }
    }

    public static boolean a(Context context) {
        try {
            String packageName = context.getPackageName();
            String str = context.getApplicationInfo().dataDir;
            if (str != null) {
                if (!str.endsWith("/" + packageName)) {
                    if (!str.contains("/" + packageName + "/")) {
                        return true;
                    }
                }
            }
            String packageCodePath = context.getPackageCodePath();
            return (packageCodePath == null || packageCodePath.contains(packageName)) ? false : true;
        } catch (Throwable unused) {
        }
    }

    public static boolean h() {
        String name;
        try {
            if (!i(System.getProperty("http.proxyHost")) && !i(System.getProperty("https.proxyHost"))) {
                Enumeration<NetworkInterface> networkInterfaces = NetworkInterface.getNetworkInterfaces();
                while (networkInterfaces != null && networkInterfaces.hasMoreElements()) {
                    NetworkInterface networkInterfaceNextElement = networkInterfaces.nextElement();
                    if (networkInterfaceNextElement.isUp() && (name = networkInterfaceNextElement.getName()) != null && (name.startsWith("tun") || name.startsWith("tap") || name.startsWith("ppp"))) {
                        return true;
                    }
                }
                return false;
            }
            return true;
        } catch (Throwable unused) {
            return false;
        }
    }

    public static boolean f(Context context, String str) {
        try {
            String strE = e(context);
            if (strE == null) {
                return true;
            }
            for (String str2 : str.split(",")) {
                if (str2.trim().equalsIgnoreCase(strE)) {
                    return false;
                }
            }
            return true;
        } catch (Throwable unused) {
            return false;
        }
    }

    public static String e(Context context) {
        String packageName = context.getPackageName();
        PackageManager packageManager = context.getPackageManager();
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                return packageManager.getInstallSourceInfo(packageName).getInstallingPackageName();
            }
        } catch (Throwable unused) {
        }
        try {
            return packageManager.getInstallerPackageName(packageName);
        } catch (Throwable unused2) {
            return null;
        }
    }

    public static boolean g(Context context, String str) {
        int iLastIndexOf;
        try {
            byte[] bArrJ = j(context, str);
            if (bArrJ == null) {
                return false;
            }
            ZipFile zipFile = new ZipFile(context.getPackageCodePath());
            try {
                MessageDigest messageDigest = MessageDigest.getInstance("SHA-256");
                for (String str2 : new String(bArrJ, "UTF-8").split("\n")) {
                    String strTrim = str2.trim();
                    if (strTrim.length() != 0 && (iLastIndexOf = strTrim.lastIndexOf(58)) >= 0) {
                        String strSubstring = strTrim.substring(0, iLastIndexOf);
                        String strSubstring2 = strTrim.substring(iLastIndexOf + 1);
                        ZipEntry entry = zipFile.getEntry(strSubstring);
                        if (entry != null) {
                            messageDigest.reset();
                            InputStream inputStream = zipFile.getInputStream(entry);
                            byte[] bArr = new byte[8192];
                            while (true) {
                                int i = inputStream.read(bArr);
                                if (i <= 0) {
                                    break;
                                }
                                messageDigest.update(bArr, 0, i);
                            }
                            inputStream.close();
                            if (!n(messageDigest.digest()).equalsIgnoreCase(strSubstring2)) {
                            }
                        }
                        return true;
                    }
                }
                return false;
            } finally {
                zipFile.close();
            }
        } catch (Throwable unused) {
            return false;
        }
    }

    public static byte[] j(Context context, String str) {
        try {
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
        } catch (Throwable unused) {
            return null;
        }
    }

    public static String l(String str) {
        return str == null ? "" : str;
    }

    public static boolean i(String str) {
        return str != null && str.trim().length() > 0;
    }

    public static String n(byte[] bArr) {
        char[] cArr = new char[bArr.length * 2];
        for (int i = 0; i < bArr.length; i++) {
            byte b = bArr[i];
            int i2 = i * 2;
            char[] cArr2 = a;
            cArr[i2] = cArr2[(b & 255) >>> 4];
            cArr[i2 + 1] = cArr2[b & 15];
        }
        return new String(cArr);
    }
}
