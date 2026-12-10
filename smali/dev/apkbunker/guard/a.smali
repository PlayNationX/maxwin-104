###### Class dev.apkbunker.guard.a (dev.apkbunker.guard.a)
.class public final Ldev/apkbunker/guard/a;
.super Ljava/lang/Object;
.source "SourceFile"


# static fields
.field public static final a:Ljava/lang/String; = "b.bin"

.field public static final b:Ljava/lang/String; = "acvb"


# direct methods
.method public constructor <init>()V
    .registers 1

    .line 35
    invoke-direct {p0}, Ljava/lang/Object;-><init>()V

    return-void
.end method

.method public static a(Landroid/content/Context;Z)V
    .registers 7

    const/4 v0, 0x0

    const/4 v1, 0x0

    .line 40
    :try_start_2
    invoke-static {}, Ldev/apkbunker/guard/Native;->e()Z

    move-result v2

    if-eqz v2, :cond_7b

    .line 41
    const-string v2, "b.bin"

    invoke-static {p0, v2}, Ldev/apkbunker/guard/c;->k(Landroid/content/Context;Ljava/lang/String;)[B

    move-result-object v2
    :try_end_e
    .catchall {:try_start_2 .. :try_end_e} :catchall_78

    if-eqz p1, :cond_17

    .line 42
    :try_start_10
    invoke-static {p0}, Ldev/apkbunker/guard/c;->m(Landroid/content/Context;)[B

    move-result-object p1

    goto :goto_18

    :catchall_15
    nop

    goto :goto_81

    :cond_17
    move-object p1, v1

    .line 45
    :goto_18
    invoke-static {v2, p1}, Ldev/apkbunker/guard/Native;->f([B[B)I

    move-result v3
    :try_end_1c
    .catchall {:try_start_10 .. :try_end_1c} :catchall_15

    .line 46
    const-string v4, "acvb"

    if-ltz v3, :cond_3a

    .line 47
    :try_start_20
    new-instance p0, Ljava/lang/StringBuilder;

    invoke-direct {p0}, Ljava/lang/StringBuilder;-><init>()V

    const-string p1, "/proc/self/fd/"

    invoke-virtual {p0, p1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {p0, v3}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;

    invoke-virtual {p0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;

    move-result-object p0

    invoke-static {v4, p0}, Ljava/lang/System;->setProperty(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;
    :try_end_34
    .catchall {:try_start_20 .. :try_end_34} :catchall_15

    if-eqz v2, :cond_8b

    .line 69
    invoke-static {v2, v0}, Ljava/util/Arrays;->fill([BB)V

    return-void

    .line 53
    :cond_3a
    :try_start_3a
    invoke-static {v2, p1}, Ldev/apkbunker/guard/Native;->i([B[B)[B

    move-result-object v1

    if-eqz v1, :cond_72

    .line 55
    new-instance p1, Ljava/io/File;

    invoke-virtual {p0}, Landroid/content/Context;->getCodeCacheDir()Ljava/io/File;

    move-result-object p0

    const-string v3, "b.jsb"

    invoke-direct {p1, p0, v3}, Ljava/io/File;-><init>(Ljava/io/File;Ljava/lang/String;)V

    .line 56
    invoke-virtual {p1}, Ljava/io/File;->exists()Z

    move-result p0

    if-eqz p0, :cond_54

    invoke-virtual {p1}, Ljava/io/File;->delete()Z

    .line 57
    :cond_54
    new-instance p0, Ljava/io/FileOutputStream;

    invoke-direct {p0, p1}, Ljava/io/FileOutputStream;-><init>(Ljava/io/File;)V

    .line 58
    invoke-virtual {p0, v1}, Ljava/io/FileOutputStream;->write([B)V

    .line 59
    invoke-virtual {p0}, Ljava/io/FileOutputStream;->close()V

    .line 60
    invoke-virtual {p1, v0, v0}, Ljava/io/File;->setWritable(ZZ)Z

    .line 61
    invoke-virtual {p1}, Ljava/io/File;->getAbsolutePath()Ljava/lang/String;

    move-result-object p0

    invoke-static {v4, p0}, Ljava/lang/System;->setProperty(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;
    :try_end_69
    .catchall {:try_start_3a .. :try_end_69} :catchall_15

    .line 68
    invoke-static {v1, v0}, Ljava/util/Arrays;->fill([BB)V

    if-eqz v2, :cond_8b

    .line 69
    invoke-static {v2, v0}, Ljava/util/Arrays;->fill([BB)V

    return-void

    .line 54
    :cond_72
    :try_start_72
    new-instance p0, Ljava/lang/IllegalStateException;

    invoke-direct {p0}, Ljava/lang/IllegalStateException;-><init>()V

    throw p0
    :try_end_78
    .catchall {:try_start_72 .. :try_end_78} :catchall_15

    :catchall_78
    nop

    move-object v2, v1

    goto :goto_81

    .line 40
    :cond_7b
    :try_start_7b
    new-instance p0, Ljava/lang/IllegalStateException;

    invoke-direct {p0}, Ljava/lang/IllegalStateException;-><init>()V

    throw p0
    :try_end_81
    .catchall {:try_start_7b .. :try_end_81} :catchall_78

    :goto_81
    if-eqz v1, :cond_86

    .line 68
    invoke-static {v1, v0}, Ljava/util/Arrays;->fill([BB)V

    :cond_86
    if-eqz v2, :cond_8b

    .line 69
    invoke-static {v2, v0}, Ljava/util/Arrays;->fill([BB)V

    :cond_8b
    return-void
.end method
