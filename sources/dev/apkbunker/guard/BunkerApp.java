package dev.apkbunker.guard;

import android.app.Application;
import android.content.ComponentCallbacks;
import android.content.Context;
import android.content.ContextWrapper;
import android.content.res.Configuration;
import android.os.Bundle;
import android.os.Debug;
import android.os.Process;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.ArrayList;
import p5ef3dd2981.f;
import p5ef3dd2981.g;

/* JADX INFO: loaded from: classes.dex */
public final class BunkerApp extends Application {
    public static final int A = 7;
    public static final int B = 8;
    public static final int C = 9;
    public static final String D = "i.bin";
    public static final String t = "acv";
    public static final int u = 1;
    public static final int v = 2;
    public static final int w = 3;
    public static final int x = 4;
    public static final int y = 5;
    public static final int z = 6;
    public Application a;
    public int b;
    public boolean c;
    public boolean d;
    public boolean e;
    public boolean f;
    public boolean g;
    public boolean h;
    public boolean i;
    public boolean j;
    public boolean k;
    public boolean l;
    public boolean m;
    public boolean n;
    public boolean o;
    public boolean p;
    public String q;
    public String r;
    public String s;

    @Override // android.content.ContextWrapper
    public void attachBaseContext(Context context) {
        super.attachBaseContext(context);
        g.a();
        k(context);
        n(context);
        p(context);
        if (this.f) {
            c.g(context, getClassLoader(), this.g, this.n);
        }
        if (this.o) {
            a.a(context, this.g);
        }
        if (this.p && Native.e()) {
            try {
                String str = context.getApplicationInfo().nativeLibraryDir;
                Native.g(str + "/libapp.so", this.g ? c.m(context) : null);
            } catch (Throwable unused) {
            }
        }
        e(context);
    }

    @Override // android.app.Application
    public void onCreate() {
        if (this.a != null) {
            try {
                q(getBaseContext(), this.a);
            } catch (Throwable unused) {
            }
        }
        super.onCreate();
        Application application = this.a;
        if (application != null) {
            try {
                application.onCreate();
            } catch (RuntimeException e) {
                throw e;
            } catch (Throwable th) {
                throw new RuntimeException(th);
            }
        }
    }

    public final void k(Context context) {
        try {
            Bundle bundle = context.getPackageManager().getApplicationInfo(context.getPackageName(), 128).metaData;
            if (bundle == null) {
                return;
            }
            l(bundle.getString(t));
        } catch (Throwable unused) {
        }
    }

    public final void l(String str) {
        if (str == null) {
            return;
        }
        String[] strArrSplit = str.split(";", -1);
        int i = Integer.parseInt(strArrSplit[0], 16);
        this.c = (i & 1) != 0;
        this.d = (i & 2) != 0;
        this.e = (i & 4) != 0;
        this.h = (i & 8) != 0;
        this.i = (i & 16) != 0;
        this.j = (i & 32) != 0;
        this.k = (i & 64) != 0;
        this.l = (i & 128) != 0;
        this.m = (i & 256) != 0;
        this.f = (i & 512) != 0;
        this.g = (i & 1024) != 0;
        this.n = (i & 2048) != 0;
        this.o = (i & 4096) != 0;
        this.p = (i & 8192) != 0;
        this.b = Integer.parseInt(strArrSplit[1]);
        if (strArrSplit.length > 2 && strArrSplit[2].length() > 0) {
            this.q = strArrSplit[2];
        }
        if (strArrSplit.length > 3 && strArrSplit[3].length() > 0) {
            this.r = strArrSplit[3];
        }
        if (strArrSplit.length <= 4 || strArrSplit[4].length() <= 0) {
            return;
        }
        this.s = strArrSplit[4];
    }

    public final void n(Context context) {
        if (this.c && f.m(context, this.q)) {
            r(context, 1);
        }
        if (this.d && f()) {
            r(context, 2);
        }
        if (this.e && m(context)) {
            r(context, 3);
        }
        if (this.h && j(context)) {
            r(context, 4);
        }
        if (this.i && g()) {
            r(context, 5);
        }
        if (this.j && f.a(context)) {
            r(context, 6);
        }
        if (this.k && f.h()) {
            r(context, 7);
        }
        if (this.m && f.f(context, this.r)) {
            r(context, 8);
        }
        if (this.l && f.g(context, D)) {
            r(context, 9);
        }
    }

    public final boolean f() {
        if (Native.e()) {
            return Native.a();
        }
        try {
            return Debug.isDebuggerConnected();
        } catch (Throwable unused) {
            return false;
        }
    }

    public final boolean m(Context context) {
        return (Native.e() && Native.d()) || f.k(context);
    }

    public final boolean j(Context context) {
        return (Native.e() && Native.c()) || f.d(context);
    }

    public final boolean g() {
        return (Native.e() && Native.b()) || f.c();
    }

    public final void p(Context context) {
        if (this.d || this.h) {
            Thread thread = new Thread(new b(this, context), "bunker-watch");
            thread.setDaemon(true);
            thread.start();
        }
    }

    public final void r(Context context, int i) {
        int i2 = this.b;
        if (i2 == 2) {
            return;
        }
        if (i2 == 1) {
            throw new RuntimeException();
        }
        Process.killProcess(Process.myPid());
        System.exit(10);
    }

    public final void e(Context context) {
        String str = this.s;
        if (str == null || str.equals(BunkerApp.class.getName()) || this.s.equals("android.app.Application")) {
            return;
        }
        try {
            Application application = (Application) Class.forName(this.s, false, getClassLoader()).newInstance();
            Method declaredMethod = ContextWrapper.class.getDeclaredMethod("attachBaseContext", Context.class);
            declaredMethod.setAccessible(true);
            declaredMethod.invoke(application, context);
            this.a = application;
        } catch (Throwable unused) {
        }
    }

    public final void q(Context context, Application application) throws Exception {
        Class<?> cls = Class.forName("android.app.ActivityThread");
        Object objInvoke = cls.getMethod("currentActivityThread", null).invoke(null, null);
        o(cls, objInvoke, "mInitialApplication", application);
        Object objI = i(cls, objInvoke, "mAllApplications");
        if (objI instanceof ArrayList) {
            ArrayList arrayList = (ArrayList) objI;
            arrayList.remove(this);
            if (!arrayList.contains(application)) {
                arrayList.add(application);
            }
        }
        Object objI2 = i(context.getClass(), context, "mPackageInfo");
        if (objI2 != null) {
            o(objI2.getClass(), objI2, "mApplication", application);
        }
    }

    public static Object i(Class<?> cls, Object obj, String str) throws Exception {
        Field fieldH = h(cls, str);
        fieldH.setAccessible(true);
        return fieldH.get(obj);
    }

    public static void o(Class<?> cls, Object obj, String str, Object obj2) throws Exception {
        Field fieldH = h(cls, str);
        fieldH.setAccessible(true);
        fieldH.set(obj, obj2);
    }

    public static Field h(Class<?> cls, String str) throws NoSuchFieldException {
        while (cls != null) {
            try {
                return cls.getDeclaredField(str);
            } catch (NoSuchFieldException unused) {
                cls = cls.getSuperclass();
            }
        }
        throw new NoSuchFieldException(str);
    }

    @Override // android.content.ContextWrapper, android.content.Context
    public Context getApplicationContext() {
        Application application = this.a;
        return application != null ? application : super.getApplicationContext();
    }

    @Override // android.app.Application
    public void registerActivityLifecycleCallbacks(Application.ActivityLifecycleCallbacks activityLifecycleCallbacks) {
        Application application = this.a;
        if (application != null) {
            application.registerActivityLifecycleCallbacks(activityLifecycleCallbacks);
        } else {
            super.registerActivityLifecycleCallbacks(activityLifecycleCallbacks);
        }
    }

    @Override // android.app.Application
    public void unregisterActivityLifecycleCallbacks(Application.ActivityLifecycleCallbacks activityLifecycleCallbacks) {
        Application application = this.a;
        if (application != null) {
            application.unregisterActivityLifecycleCallbacks(activityLifecycleCallbacks);
        } else {
            super.unregisterActivityLifecycleCallbacks(activityLifecycleCallbacks);
        }
    }

    @Override // android.app.Application, android.content.ContextWrapper, android.content.Context
    public void registerComponentCallbacks(ComponentCallbacks componentCallbacks) {
        Application application = this.a;
        if (application != null) {
            application.registerComponentCallbacks(componentCallbacks);
        } else {
            super.registerComponentCallbacks(componentCallbacks);
        }
    }

    @Override // android.app.Application, android.content.ContextWrapper, android.content.Context
    public void unregisterComponentCallbacks(ComponentCallbacks componentCallbacks) {
        Application application = this.a;
        if (application != null) {
            application.unregisterComponentCallbacks(componentCallbacks);
        } else {
            super.unregisterComponentCallbacks(componentCallbacks);
        }
    }

    @Override // android.app.Application
    public void registerOnProvideAssistDataListener(Application.OnProvideAssistDataListener onProvideAssistDataListener) {
        Application application = this.a;
        if (application != null) {
            application.registerOnProvideAssistDataListener(onProvideAssistDataListener);
        } else {
            super.registerOnProvideAssistDataListener(onProvideAssistDataListener);
        }
    }

    @Override // android.app.Application
    public void unregisterOnProvideAssistDataListener(Application.OnProvideAssistDataListener onProvideAssistDataListener) {
        Application application = this.a;
        if (application != null) {
            application.unregisterOnProvideAssistDataListener(onProvideAssistDataListener);
        } else {
            super.unregisterOnProvideAssistDataListener(onProvideAssistDataListener);
        }
    }

    @Override // android.app.Application, android.content.ComponentCallbacks
    public void onLowMemory() {
        Application application = this.a;
        if (application != null) {
            application.onLowMemory();
        } else {
            super.onLowMemory();
        }
    }

    @Override // android.app.Application, android.content.ComponentCallbacks2
    public void onTrimMemory(int i) {
        Application application = this.a;
        if (application != null) {
            application.onTrimMemory(i);
        } else {
            super.onTrimMemory(i);
        }
    }

    @Override // android.app.Application, android.content.ComponentCallbacks
    public void onConfigurationChanged(Configuration configuration) {
        Application application = this.a;
        if (application != null) {
            application.onConfigurationChanged(configuration);
        } else {
            super.onConfigurationChanged(configuration);
        }
    }

    @Override // android.app.Application
    public void onTerminate() {
        Application application = this.a;
        if (application != null) {
            application.onTerminate();
        } else {
            super.onTerminate();
        }
    }
}
