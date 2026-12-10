package dev.apkbunker.guard;

import android.content.Context;

/* JADX INFO: loaded from: classes.dex */
public class b implements Runnable {
    public final /* synthetic */ Context a;
    public final /* synthetic */ BunkerApp b;

    public b(BunkerApp bunkerApp, Context context) {
        this.a = context;
        this.b = bunkerApp;
    }

    @Override // java.lang.Runnable
    public void run() {
        int i = 0;
        while (true) {
            try {
                Thread.sleep(3000L);
                if (this.b.d && this.b.f()) {
                    this.b.r(this.a, 2);
                }
                if (this.b.h && i % 4 == 0 && Native.e() && Native.c()) {
                    this.b.r(this.a, 4);
                }
                i++;
            } catch (InterruptedException unused) {
                return;
            }
        }
    }
}
