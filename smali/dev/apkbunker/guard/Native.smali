###### Class dev.apkbunker.guard.Native (dev.apkbunker.guard.Native)
.class final Ldev/apkbunker/guard/Native;
.super Ljava/lang/Object;
.source "SourceFile"


# static fields
.field public static final a:Z


# direct methods
.method static constructor <clinit>()V
    .registers 1

    .line 19
    :try_start_0
    const-string v0, "bunker"

    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)V
    :try_end_5
    .catchall {:try_start_0 .. :try_end_5} :catchall_7

    const/4 v0, 0x1

    goto :goto_8

    :catchall_7
    const/4 v0, 0x0

    .line 24
    :goto_8
    sput-boolean v0, Ldev/apkbunker/guard/Native;->a:Z

    return-void
.end method

.method public constructor <init>()V
    .registers 1

    .line 27
    invoke-direct {p0}, Ljava/lang/Object;-><init>()V

    return-void
.end method

.method public static a()Z
    .registers 1

    .line 41
    invoke-static {}, Ldev/apkbunker/guard/Native;->n0()Z

    move-result v0

    return v0
.end method

.method public static b()Z
    .registers 1

    .line 44
    invoke-static {}, Ldev/apkbunker/guard/Native;->n3()Z

    move-result v0

    return v0
.end method

.method public static c()Z
    .registers 1

    .line 43
    invoke-static {}, Ldev/apkbunker/guard/Native;->n2()Z

    move-result v0

    return v0
.end method

.method public static d()Z
    .registers 1

    .line 42
    invoke-static {}, Ldev/apkbunker/guard/Native;->n1()Z

    move-result v0

    return v0
.end method

.method public static e()Z
    .registers 1

    .line 29
    sget-boolean v0, Ldev/apkbunker/guard/Native;->a:Z

    return v0
.end method

.method public static f([B[B)I
    .registers 2

    .line 60
    invoke-static {p0, p1}, Ldev/apkbunker/guard/Native;->n9([B[B)I

    move-result p0

    return p0
.end method

.method public static g(Ljava/lang/String;[B)V
    .registers 2

    .line 54
    invoke-static {p0, p1}, Ldev/apkbunker/guard/Native;->n7(Ljava/lang/String;[B)V

    return-void
.end method

.method public static h()V
    .registers 0

    .line 45
    invoke-static {}, Ldev/apkbunker/guard/Native;->n4()V

    return-void
.end method

.method public static i([B[B)[B
    .registers 2

    .line 48
    invoke-static {p0, p1}, Ldev/apkbunker/guard/Native;->n6([B[B)[B

    move-result-object p0

    return-object p0
.end method

.method private static native n0()Z
.end method

.method private static native n1()Z
.end method

.method private static native n2()Z
.end method

.method private static native n3()Z
.end method

.method private static native n4()V
.end method

.method private static native n6([B[B)[B
.end method

.method private static native n7(Ljava/lang/String;[B)V
.end method

.method private static native n9([B[B)I
.end method
