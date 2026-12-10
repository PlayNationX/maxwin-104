###### Class dev.apkbunker.guard.BunkerApp (dev.apkbunker.guard.BunkerApp)
.class public final Ldev/apkbunker/guard/BunkerApp;
.super Landroid/app/Application;
.source "SourceFile"


# static fields
.field public static final A:I = 0x7

.field public static final B:I = 0x8

.field public static final C:I = 0x9

.field public static final D:Ljava/lang/String; = "i.bin"

.field public static final t:Ljava/lang/String; = "acv"

.field public static final u:I = 0x1

.field public static final v:I = 0x2

.field public static final w:I = 0x3

.field public static final x:I = 0x4

.field public static final y:I = 0x5

.field public static final z:I = 0x6


# instance fields
.field public a:Landroid/app/Application;

.field public b:I

.field public c:Z

.field public d:Z

.field public e:Z

.field public f:Z

.field public g:Z

.field public h:Z

.field public i:Z

.field public j:Z

.field public k:Z

.field public l:Z

.field public m:Z

.field public n:Z

.field public o:Z

.field public p:Z

.field public q:Ljava/lang/String;

.field public r:Ljava/lang/String;

.field public s:Ljava/lang/String;


# direct methods
.method public constructor <init>()V
    .registers 1

    .line 29
    invoke-direct {p0}, Landroid/app/Application;-><init>()V

    return-void
.end method

.method public static bridge synthetic a(Ldev/apkbunker/guard/BunkerApp;)Z
    .registers 1

    iget-boolean p0, p0, Ldev/apkbunker/guard/BunkerApp;->d:Z

    return p0
.end method

.method public static bridge synthetic b(Ldev/apkbunker/guard/BunkerApp;)Z
    .registers 1

    iget-boolean p0, p0, Ldev/apkbunker/guard/BunkerApp;->h:Z

    return p0
.end method

.method public static bridge synthetic c(Ldev/apkbunker/guard/BunkerApp;)Z
    .registers 1

    invoke-virtual {p0}, Ldev/apkbunker/guard/BunkerApp;->f()Z

    move-result p0

    return p0
.end method

.method public static bridge synthetic d(Ldev/apkbunker/guard/BunkerApp;Landroid/content/Context;I)V
    .registers 3

    invoke-virtual {p0, p1, p2}, Ldev/apkbunker/guard/BunkerApp;->r(Landroid/content/Context;I)V

    return-void
.end method

.method public static h(Ljava/lang/Class;Ljava/lang/String;)Ljava/lang/reflect/Field;
    .registers 2
    .annotation system Ldalvik/annotation/Signature;
        value = {
            "(",
            "Ljava/lang/Class<",
            "*>;",
            "Ljava/lang/String;",
            ")",
            "Ljava/lang/reflect/Field;"
        }
    .end annotation

    .annotation system Ldalvik/annotation/Throws;
        value = {
            Ljava/lang/NoSuchFieldException;
        }
    .end annotation

    :goto_0
    if-eqz p0, :cond_c

    .line 292
    :try_start_2
    invoke-virtual {p0, p1}, Ljava/lang/Class;->getDeclaredField(Ljava/lang/String;)Ljava/lang/reflect/Field;

    move-result-object p0
    :try_end_6
    .catch Ljava/lang/NoSuchFieldException; {:try_start_2 .. :try_end_6} :catch_7

    return-object p0

    .line 293
    :catch_7
    invoke-virtual {p0}, Ljava/lang/Class;->getSuperclass()Ljava/lang/Class;

    move-result-object p0

    goto :goto_0

    .line 295
    :cond_c
    new-instance p0, Ljava/lang/NoSuchFieldException;

    invoke-direct {p0, p1}, Ljava/lang/NoSuchFieldException;-><init>(Ljava/lang/String;)V

    throw p0
.end method

.method public static i(Ljava/lang/Class;Ljava/lang/Object;Ljava/lang/String;)Ljava/lang/Object;
    .registers 3
    .annotation system Ldalvik/annotation/Signature;
        value = {
            "(",
            "Ljava/lang/Class<",
            "*>;",
            "Ljava/lang/Object;",
            "Ljava/lang/String;",
            ")",
            "Ljava/lang/Object;"
        }
    .end annotation

    .annotation system Ldalvik/annotation/Throws;
        value = {
            Ljava/lang/Exception;
        }
    .end annotation

    .line 278
    invoke-static {p0, p2}, Ldev/apkbunker/guard/BunkerApp;->h(Ljava/lang/Class;Ljava/lang/String;)Ljava/lang/reflect/Field;

    move-result-object p0

    const/4 p2, 0x1

    .line 279
    invoke-virtual {p0, p2}, Ljava/lang/reflect/AccessibleObject;->setAccessible(Z)V

    .line 280
    invoke-virtual {p0, p1}, Ljava/lang/reflect/Field;->get(Ljava/lang/Object;)Ljava/lang/Object;

    move-result-object p0

    return-object p0
.end method

.method public static o(Ljava/lang/Class;Ljava/lang/Object;Ljava/lang/String;Ljava/lang/Object;)V
    .registers 4
    .annotation system Ldalvik/annotation/Signature;
        value = {
            "(",
            "Ljava/lang/Class<",
            "*>;",
            "Ljava/lang/Object;",
            "Ljava/lang/String;",
            "Ljava/lang/Object;",
            ")V"
        }
    .end annotation

    .annotation system Ldalvik/annotation/Throws;
        value = {
            Ljava/lang/Exception;
        }
    .end annotation

    .line 284
    invoke-static {p0, p2}, Ldev/apkbunker/guard/BunkerApp;->h(Ljava/lang/Class;Ljava/lang/String;)Ljava/lang/reflect/Field;

    move-result-object p0

    const/4 p2, 0x1

    .line 285
    invoke-virtual {p0, p2}, Ljava/lang/reflect/AccessibleObject;->setAccessible(Z)V

    .line 286
    invoke-virtual {p0, p1, p3}, Ljava/lang/reflect/Field;->set(Ljava/lang/Object;Ljava/lang/Object;)V

    return-void
.end method


# virtual methods
.method public attachBaseContext(Landroid/content/Context;)V
    .registers 5

    .line 51
    invoke-super {p0, p1}, Landroid/app/Application;->attachBaseContext(Landroid/content/Context;)V

    .line 52
    invoke-static {}, Lp5ef3dd2981/g;->a()V

    .line 53
    invoke-virtual {p0, p1}, Ldev/apkbunker/guard/BunkerApp;->k(Landroid/content/Context;)V

    .line 56
    invoke-virtual {p0, p1}, Ldev/apkbunker/guard/BunkerApp;->n(Landroid/content/Context;)V

    .line 57
    invoke-virtual {p0, p1}, Ldev/apkbunker/guard/BunkerApp;->p(Landroid/content/Context;)V

    .line 61
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->f:Z

    if-eqz v0, :cond_1e

    invoke-virtual {p0}, Landroid/content/Context;->getClassLoader()Ljava/lang/ClassLoader;

    move-result-object v0

    iget-boolean v1, p0, Ldev/apkbunker/guard/BunkerApp;->g:Z

    iget-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->n:Z

    invoke-static {p1, v0, v1, v2}, Ldev/apkbunker/guard/c;->g(Landroid/content/Context;Ljava/lang/ClassLoader;ZZ)V

    .line 64
    :cond_1e
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->o:Z

    if-eqz v0, :cond_27

    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->g:Z

    invoke-static {p1, v0}, Ldev/apkbunker/guard/a;->a(Landroid/content/Context;Z)V

    .line 66
    :cond_27
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->p:Z

    if-eqz v0, :cond_55

    invoke-static {}, Ldev/apkbunker/guard/Native;->e()Z

    move-result v0

    if-eqz v0, :cond_55

    .line 68
    :try_start_31
    invoke-virtual {p1}, Landroid/content/Context;->getApplicationInfo()Landroid/content/pm/ApplicationInfo;

    move-result-object v0

    iget-object v0, v0, Landroid/content/pm/ApplicationInfo;->nativeLibraryDir:Ljava/lang/String;

    .line 69
    iget-boolean v1, p0, Ldev/apkbunker/guard/BunkerApp;->g:Z

    if-eqz v1, :cond_40

    invoke-static {p1}, Ldev/apkbunker/guard/c;->m(Landroid/content/Context;)[B

    move-result-object v1

    goto :goto_41

    :cond_40
    const/4 v1, 0x0

    .line 70
    :goto_41
    new-instance v2, Ljava/lang/StringBuilder;

    invoke-direct {v2}, Ljava/lang/StringBuilder;-><init>()V

    invoke-virtual {v2, v0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    const-string v0, "/libapp.so"

    invoke-virtual {v2, v0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {v2}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;

    move-result-object v0

    invoke-static {v0, v1}, Ldev/apkbunker/guard/Native;->g(Ljava/lang/String;[B)V
    :try_end_55
    .catchall {:try_start_31 .. :try_end_55} :catchall_55

    .line 75
    :catchall_55
    :cond_55
    invoke-virtual {p0, p1}, Ldev/apkbunker/guard/BunkerApp;->e(Landroid/content/Context;)V

    return-void
.end method

.method public final e(Landroid/content/Context;)V
    .registers 9

    .line 225
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->s:Ljava/lang/String;

    if-eqz v0, :cond_47

    .line 226
    const-class v1, Ldev/apkbunker/guard/BunkerApp;

    invoke-virtual {v1}, Ljava/lang/Class;->getName()Ljava/lang/String;

    move-result-object v1

    invoke-virtual {v0, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z

    move-result v0

    if-nez v0, :cond_47

    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->s:Ljava/lang/String;

    const-string v1, "android.app.Application"

    .line 227
    invoke-virtual {v0, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z

    move-result v0

    if-eqz v0, :cond_1b

    goto :goto_47

    .line 231
    :cond_1b
    :try_start_1b
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->s:Ljava/lang/String;

    invoke-virtual {p0}, Landroid/content/Context;->getClassLoader()Ljava/lang/ClassLoader;

    move-result-object v1

    const/4 v2, 0x0

    invoke-static {v0, v2, v1}, Ljava/lang/Class;->forName(Ljava/lang/String;ZLjava/lang/ClassLoader;)Ljava/lang/Class;

    move-result-object v0

    .line 232
    invoke-virtual {v0}, Ljava/lang/Class;->newInstance()Ljava/lang/Object;

    move-result-object v0

    check-cast v0, Landroid/app/Application;

    .line 234
    const-class v1, Landroid/content/ContextWrapper;

    const-string v3, "attachBaseContext"

    const/4 v4, 0x1

    new-array v5, v4, [Ljava/lang/Class;

    const-class v6, Landroid/content/Context;

    aput-object v6, v5, v2

    invoke-virtual {v1, v3, v5}, Ljava/lang/Class;->getDeclaredMethod(Ljava/lang/String;[Ljava/lang/Class;)Ljava/lang/reflect/Method;

    move-result-object v1

    .line 236
    invoke-virtual {v1, v4}, Ljava/lang/reflect/AccessibleObject;->setAccessible(Z)V

    .line 237
    new-array v3, v4, [Ljava/lang/Object;

    aput-object p1, v3, v2

    invoke-virtual {v1, v0, v3}, Ljava/lang/reflect/Method;->invoke(Ljava/lang/Object;[Ljava/lang/Object;)Ljava/lang/Object;

    .line 242
    iput-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;
    :try_end_47
    .catchall {:try_start_1b .. :try_end_47} :catchall_47

    :catchall_47
    :cond_47
    :goto_47
    return-void
.end method

.method public final f()Z
    .registers 2

    .line 149
    invoke-static {}, Ldev/apkbunker/guard/Native;->e()Z

    move-result v0

    if-eqz v0, :cond_b

    invoke-static {}, Ldev/apkbunker/guard/Native;->a()Z

    move-result v0

    return v0

    .line 151
    :cond_b
    :try_start_b
    invoke-static {}, Landroid/os/Debug;->isDebuggerConnected()Z

    move-result v0
    :try_end_f
    .catchall {:try_start_b .. :try_end_f} :catchall_10

    return v0

    :catchall_10
    const/4 v0, 0x0

    return v0
.end method

.method public final g()Z
    .registers 2

    .line 166
    invoke-static {}, Ldev/apkbunker/guard/Native;->e()Z

    move-result v0

    if-eqz v0, :cond_d

    invoke-static {}, Ldev/apkbunker/guard/Native;->b()Z

    move-result v0

    if-eqz v0, :cond_d

    goto :goto_13

    .line 167
    :cond_d
    invoke-static {}, Lp5ef3dd2981/f;->c()Z

    move-result v0

    if-eqz v0, :cond_15

    :goto_13
    const/4 v0, 0x1

    return v0

    :cond_15
    const/4 v0, 0x0

    return v0
.end method

.method public getApplicationContext()Landroid/content/Context;
    .registers 2

    .line 311
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_5

    return-object v0

    :cond_5
    invoke-super {p0}, Landroid/app/Application;->getApplicationContext()Landroid/content/Context;

    move-result-object v0

    return-object v0
.end method

.method public final j(Landroid/content/Context;)Z
    .registers 3

    .line 161
    invoke-static {}, Ldev/apkbunker/guard/Native;->e()Z

    move-result v0

    if-eqz v0, :cond_d

    invoke-static {}, Ldev/apkbunker/guard/Native;->c()Z

    move-result v0

    if-eqz v0, :cond_d

    goto :goto_13

    .line 162
    :cond_d
    invoke-static {p1}, Lp5ef3dd2981/f;->d(Landroid/content/Context;)Z

    move-result p1

    if-eqz p1, :cond_15

    :goto_13
    const/4 p1, 0x1

    return p1

    :cond_15
    const/4 p1, 0x0

    return p1
.end method

.method public final k(Landroid/content/Context;)V
    .registers 4

    .line 101
    :try_start_0
    invoke-virtual {p1}, Landroid/content/Context;->getPackageManager()Landroid/content/pm/PackageManager;

    move-result-object v0

    .line 102
    invoke-virtual {p1}, Landroid/content/Context;->getPackageName()Ljava/lang/String;

    move-result-object p1

    const/16 v1, 0x80

    .line 101
    invoke-virtual {v0, p1, v1}, Landroid/content/pm/PackageManager;->getApplicationInfo(Ljava/lang/String;I)Landroid/content/pm/ApplicationInfo;

    move-result-object p1

    .line 103
    iget-object p1, p1, Landroid/content/pm/ApplicationInfo;->metaData:Landroid/os/Bundle;

    if-nez p1, :cond_13

    goto :goto_1c

    .line 105
    :cond_13
    const-string v0, "acv"

    invoke-virtual {p1, v0}, Landroid/os/BaseBundle;->getString(Ljava/lang/String;)Ljava/lang/String;

    move-result-object p1

    invoke-virtual {p0, p1}, Ldev/apkbunker/guard/BunkerApp;->l(Ljava/lang/String;)V
    :try_end_1c
    .catchall {:try_start_0 .. :try_end_1c} :catchall_1c

    :catchall_1c
    :goto_1c
    return-void
.end method

.method public final l(Ljava/lang/String;)V
    .registers 6

    if-nez p1, :cond_4

    goto/16 :goto_c9

    .line 112
    :cond_4
    const-string v0, ";"

    const/4 v1, -0x1

    invoke-virtual {p1, v0, v1}, Ljava/lang/String;->split(Ljava/lang/String;I)[Ljava/lang/String;

    move-result-object p1

    const/4 v0, 0x0

    .line 113
    aget-object v1, p1, v0

    const/16 v2, 0x10

    invoke-static {v1, v2}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;I)I

    move-result v1

    and-int/lit8 v2, v1, 0x1

    const/4 v3, 0x1

    if-eqz v2, :cond_1b

    const/4 v2, 0x1

    goto :goto_1c

    :cond_1b
    const/4 v2, 0x0

    .line 114
    :goto_1c
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->c:Z

    and-int/lit8 v2, v1, 0x2

    if-eqz v2, :cond_24

    const/4 v2, 0x1

    goto :goto_25

    :cond_24
    const/4 v2, 0x0

    .line 115
    :goto_25
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->d:Z

    and-int/lit8 v2, v1, 0x4

    if-eqz v2, :cond_2d

    const/4 v2, 0x1

    goto :goto_2e

    :cond_2d
    const/4 v2, 0x0

    .line 116
    :goto_2e
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->e:Z

    and-int/lit8 v2, v1, 0x8

    if-eqz v2, :cond_36

    const/4 v2, 0x1

    goto :goto_37

    :cond_36
    const/4 v2, 0x0

    .line 117
    :goto_37
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->h:Z

    and-int/lit8 v2, v1, 0x10

    if-eqz v2, :cond_3f

    const/4 v2, 0x1

    goto :goto_40

    :cond_3f
    const/4 v2, 0x0

    .line 118
    :goto_40
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->i:Z

    and-int/lit8 v2, v1, 0x20

    if-eqz v2, :cond_48

    const/4 v2, 0x1

    goto :goto_49

    :cond_48
    const/4 v2, 0x0

    .line 119
    :goto_49
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->j:Z

    and-int/lit8 v2, v1, 0x40

    if-eqz v2, :cond_51

    const/4 v2, 0x1

    goto :goto_52

    :cond_51
    const/4 v2, 0x0

    .line 120
    :goto_52
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->k:Z

    and-int/lit16 v2, v1, 0x80

    if-eqz v2, :cond_5a

    const/4 v2, 0x1

    goto :goto_5b

    :cond_5a
    const/4 v2, 0x0

    .line 121
    :goto_5b
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->l:Z

    and-int/lit16 v2, v1, 0x100

    if-eqz v2, :cond_63

    const/4 v2, 0x1

    goto :goto_64

    :cond_63
    const/4 v2, 0x0

    .line 122
    :goto_64
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->m:Z

    and-int/lit16 v2, v1, 0x200

    if-eqz v2, :cond_6c

    const/4 v2, 0x1

    goto :goto_6d

    :cond_6c
    const/4 v2, 0x0

    .line 123
    :goto_6d
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->f:Z

    and-int/lit16 v2, v1, 0x400

    if-eqz v2, :cond_75

    const/4 v2, 0x1

    goto :goto_76

    :cond_75
    const/4 v2, 0x0

    .line 124
    :goto_76
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->g:Z

    and-int/lit16 v2, v1, 0x800

    if-eqz v2, :cond_7e

    const/4 v2, 0x1

    goto :goto_7f

    :cond_7e
    const/4 v2, 0x0

    .line 125
    :goto_7f
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->n:Z

    and-int/lit16 v2, v1, 0x1000

    if-eqz v2, :cond_87

    const/4 v2, 0x1

    goto :goto_88

    :cond_87
    const/4 v2, 0x0

    .line 126
    :goto_88
    iput-boolean v2, p0, Ldev/apkbunker/guard/BunkerApp;->o:Z

    and-int/lit16 v1, v1, 0x2000

    if-eqz v1, :cond_8f

    const/4 v0, 0x1

    .line 127
    :cond_8f
    iput-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->p:Z

    .line 128
    aget-object v0, p1, v3

    invoke-static {v0}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I

    move-result v0

    iput v0, p0, Ldev/apkbunker/guard/BunkerApp;->b:I

    .line 129
    array-length v0, p1

    const/4 v1, 0x2

    if-le v0, v1, :cond_a9

    aget-object v0, p1, v1

    invoke-virtual {v0}, Ljava/lang/String;->length()I

    move-result v0

    if-lez v0, :cond_a9

    aget-object v0, p1, v1

    iput-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->q:Ljava/lang/String;

    .line 130
    :cond_a9
    array-length v0, p1

    const/4 v1, 0x3

    if-le v0, v1, :cond_b9

    aget-object v0, p1, v1

    invoke-virtual {v0}, Ljava/lang/String;->length()I

    move-result v0

    if-lez v0, :cond_b9

    aget-object v0, p1, v1

    iput-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->r:Ljava/lang/String;

    .line 131
    :cond_b9
    array-length v0, p1

    const/4 v1, 0x4

    if-le v0, v1, :cond_c9

    aget-object v0, p1, v1

    invoke-virtual {v0}, Ljava/lang/String;->length()I

    move-result v0

    if-lez v0, :cond_c9

    aget-object p1, p1, v1

    iput-object p1, p0, Ldev/apkbunker/guard/BunkerApp;->s:Ljava/lang/String;

    :cond_c9
    :goto_c9
    return-void
.end method

.method public final m(Landroid/content/Context;)Z
    .registers 3

    .line 156
    invoke-static {}, Ldev/apkbunker/guard/Native;->e()Z

    move-result v0

    if-eqz v0, :cond_d

    invoke-static {}, Ldev/apkbunker/guard/Native;->d()Z

    move-result v0

    if-eqz v0, :cond_d

    goto :goto_13

    .line 157
    :cond_d
    invoke-static {p1}, Lp5ef3dd2981/f;->k(Landroid/content/Context;)Z

    move-result p1

    if-eqz p1, :cond_15

    :goto_13
    const/4 p1, 0x1

    return p1

    :cond_15
    const/4 p1, 0x0

    return p1
.end method

.method public final n(Landroid/content/Context;)V
    .registers 3

    .line 137
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->c:Z

    if-eqz v0, :cond_10

    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->q:Ljava/lang/String;

    invoke-static {p1, v0}, Lp5ef3dd2981/f;->m(Landroid/content/Context;Ljava/lang/String;)Z

    move-result v0

    if-eqz v0, :cond_10

    const/4 v0, 0x1

    invoke-virtual {p0, p1, v0}, Ldev/apkbunker/guard/BunkerApp;->r(Landroid/content/Context;I)V

    .line 138
    :cond_10
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->d:Z

    if-eqz v0, :cond_1e

    invoke-virtual {p0}, Ldev/apkbunker/guard/BunkerApp;->f()Z

    move-result v0

    if-eqz v0, :cond_1e

    const/4 v0, 0x2

    invoke-virtual {p0, p1, v0}, Ldev/apkbunker/guard/BunkerApp;->r(Landroid/content/Context;I)V

    .line 139
    :cond_1e
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->e:Z

    if-eqz v0, :cond_2c

    invoke-virtual {p0, p1}, Ldev/apkbunker/guard/BunkerApp;->m(Landroid/content/Context;)Z

    move-result v0

    if-eqz v0, :cond_2c

    const/4 v0, 0x3

    invoke-virtual {p0, p1, v0}, Ldev/apkbunker/guard/BunkerApp;->r(Landroid/content/Context;I)V

    .line 140
    :cond_2c
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->h:Z

    if-eqz v0, :cond_3a

    invoke-virtual {p0, p1}, Ldev/apkbunker/guard/BunkerApp;->j(Landroid/content/Context;)Z

    move-result v0

    if-eqz v0, :cond_3a

    const/4 v0, 0x4

    invoke-virtual {p0, p1, v0}, Ldev/apkbunker/guard/BunkerApp;->r(Landroid/content/Context;I)V

    .line 141
    :cond_3a
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->i:Z

    if-eqz v0, :cond_48

    invoke-virtual {p0}, Ldev/apkbunker/guard/BunkerApp;->g()Z

    move-result v0

    if-eqz v0, :cond_48

    const/4 v0, 0x5

    invoke-virtual {p0, p1, v0}, Ldev/apkbunker/guard/BunkerApp;->r(Landroid/content/Context;I)V

    .line 142
    :cond_48
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->j:Z

    if-eqz v0, :cond_56

    invoke-static {p1}, Lp5ef3dd2981/f;->a(Landroid/content/Context;)Z

    move-result v0

    if-eqz v0, :cond_56

    const/4 v0, 0x6

    invoke-virtual {p0, p1, v0}, Ldev/apkbunker/guard/BunkerApp;->r(Landroid/content/Context;I)V

    .line 143
    :cond_56
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->k:Z

    if-eqz v0, :cond_64

    invoke-static {}, Lp5ef3dd2981/f;->h()Z

    move-result v0

    if-eqz v0, :cond_64

    const/4 v0, 0x7

    invoke-virtual {p0, p1, v0}, Ldev/apkbunker/guard/BunkerApp;->r(Landroid/content/Context;I)V

    .line 144
    :cond_64
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->m:Z

    if-eqz v0, :cond_75

    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->r:Ljava/lang/String;

    invoke-static {p1, v0}, Lp5ef3dd2981/f;->f(Landroid/content/Context;Ljava/lang/String;)Z

    move-result v0

    if-eqz v0, :cond_75

    const/16 v0, 0x8

    invoke-virtual {p0, p1, v0}, Ldev/apkbunker/guard/BunkerApp;->r(Landroid/content/Context;I)V

    .line 145
    :cond_75
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->l:Z

    if-eqz v0, :cond_86

    const-string v0, "i.bin"

    invoke-static {p1, v0}, Lp5ef3dd2981/f;->g(Landroid/content/Context;Ljava/lang/String;)Z

    move-result v0

    if-eqz v0, :cond_86

    const/16 v0, 0x9

    invoke-virtual {p0, p1, v0}, Ldev/apkbunker/guard/BunkerApp;->r(Landroid/content/Context;I)V

    :cond_86
    return-void
.end method

.method public onConfigurationChanged(Landroid/content/res/Configuration;)V
    .registers 3

    .line 364
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_8

    invoke-virtual {v0, p1}, Landroid/app/Application;->onConfigurationChanged(Landroid/content/res/Configuration;)V

    return-void

    .line 365
    :cond_8
    invoke-super {p0, p1}, Landroid/app/Application;->onConfigurationChanged(Landroid/content/res/Configuration;)V

    return-void
.end method

.method public onCreate()V
    .registers 3

    .line 85
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_f

    .line 86
    :try_start_4
    invoke-virtual {p0}, Landroid/content/ContextWrapper;->getBaseContext()Landroid/content/Context;

    move-result-object v0

    iget-object v1, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    invoke-virtual {p0, v0, v1}, Ldev/apkbunker/guard/BunkerApp;->q(Landroid/content/Context;Landroid/app/Application;)V
    :try_end_d
    .catchall {:try_start_4 .. :try_end_d} :catchall_e

    goto :goto_f

    :catchall_e
    nop

    .line 89
    :cond_f
    :goto_f
    invoke-super {p0}, Landroid/app/Application;->onCreate()V

    .line 90
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_23

    .line 91
    :try_start_16
    invoke-virtual {v0}, Landroid/app/Application;->onCreate()V
    :try_end_19
    .catch Ljava/lang/RuntimeException; {:try_start_16 .. :try_end_19} :catch_21
    .catchall {:try_start_16 .. :try_end_19} :catchall_1a

    goto :goto_23

    :catchall_1a
    move-exception v0

    .line 93
    new-instance v1, Ljava/lang/RuntimeException;

    invoke-direct {v1, v0}, Ljava/lang/RuntimeException;-><init>(Ljava/lang/Throwable;)V

    throw v1

    :catch_21
    move-exception v0

    .line 92
    throw v0

    :cond_23
    :goto_23
    return-void
.end method

.method public onLowMemory()V
    .registers 2

    .line 354
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_8

    invoke-virtual {v0}, Landroid/app/Application;->onLowMemory()V

    return-void

    :cond_8
    invoke-super {p0}, Landroid/app/Application;->onLowMemory()V

    return-void
.end method

.method public onTerminate()V
    .registers 2

    .line 370
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_8

    invoke-virtual {v0}, Landroid/app/Application;->onTerminate()V

    return-void

    :cond_8
    invoke-super {p0}, Landroid/app/Application;->onTerminate()V

    return-void
.end method

.method public onTrimMemory(I)V
    .registers 3

    .line 359
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_8

    invoke-virtual {v0, p1}, Landroid/app/Application;->onTrimMemory(I)V

    return-void

    :cond_8
    invoke-super {p0, p1}, Landroid/app/Application;->onTrimMemory(I)V

    return-void
.end method

.method public final p(Landroid/content/Context;)V
    .registers 4

    .line 179
    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->d:Z

    if-nez v0, :cond_9

    iget-boolean v0, p0, Ldev/apkbunker/guard/BunkerApp;->h:Z

    if-nez v0, :cond_9

    return-void

    .line 180
    :cond_9
    new-instance v0, Ljava/lang/Thread;

    new-instance v1, Ldev/apkbunker/guard/b;

    invoke-direct {v1, p0, p1}, Ldev/apkbunker/guard/b;-><init>(Ldev/apkbunker/guard/BunkerApp;Landroid/content/Context;)V

    const-string p1, "bunker-watch"

    invoke-direct {v0, v1, p1}, Ljava/lang/Thread;-><init>(Ljava/lang/Runnable;Ljava/lang/String;)V

    const/4 p1, 0x1

    .line 194
    invoke-virtual {v0, p1}, Ljava/lang/Thread;->setDaemon(Z)V

    .line 195
    invoke-virtual {v0}, Ljava/lang/Thread;->start()V

    return-void
.end method

.method public final q(Landroid/content/Context;Landroid/app/Application;)V
    .registers 6
    .annotation system Ldalvik/annotation/Throws;
        value = {
            Ljava/lang/Exception;
        }
    .end annotation

    .line 256
    const-string v0, "android.app.ActivityThread"

    invoke-static {v0}, Ljava/lang/Class;->forName(Ljava/lang/String;)Ljava/lang/Class;

    move-result-object v0

    .line 257
    const-string v1, "currentActivityThread"

    const/4 v2, 0x0

    invoke-virtual {v0, v1, v2}, Ljava/lang/Class;->getMethod(Ljava/lang/String;[Ljava/lang/Class;)Ljava/lang/reflect/Method;

    move-result-object v1

    .line 258
    invoke-virtual {v1, v2, v2}, Ljava/lang/reflect/Method;->invoke(Ljava/lang/Object;[Ljava/lang/Object;)Ljava/lang/Object;

    move-result-object v1

    .line 260
    const-string v2, "mInitialApplication"

    invoke-static {v0, v1, v2, p2}, Ldev/apkbunker/guard/BunkerApp;->o(Ljava/lang/Class;Ljava/lang/Object;Ljava/lang/String;Ljava/lang/Object;)V

    .line 262
    const-string v2, "mAllApplications"

    invoke-static {v0, v1, v2}, Ldev/apkbunker/guard/BunkerApp;->i(Ljava/lang/Class;Ljava/lang/Object;Ljava/lang/String;)Ljava/lang/Object;

    move-result-object v0

    .line 263
    instance-of v1, v0, Ljava/util/ArrayList;

    if-eqz v1, :cond_2e

    .line 265
    check-cast v0, Ljava/util/ArrayList;

    .line 266
    invoke-virtual {v0, p0}, Ljava/util/ArrayList;->remove(Ljava/lang/Object;)Z

    .line 267
    invoke-virtual {v0, p2}, Ljava/util/ArrayList;->contains(Ljava/lang/Object;)Z

    move-result v1

    if-nez v1, :cond_2e

    invoke-virtual {v0, p2}, Ljava/util/ArrayList;->add(Ljava/lang/Object;)Z

    .line 271
    :cond_2e
    invoke-virtual {p1}, Ljava/lang/Object;->getClass()Ljava/lang/Class;

    move-result-object v0

    const-string v1, "mPackageInfo"

    invoke-static {v0, p1, v1}, Ldev/apkbunker/guard/BunkerApp;->i(Ljava/lang/Class;Ljava/lang/Object;Ljava/lang/String;)Ljava/lang/Object;

    move-result-object p1

    if-eqz p1, :cond_43

    .line 273
    invoke-virtual {p1}, Ljava/lang/Object;->getClass()Ljava/lang/Class;

    move-result-object v0

    const-string v1, "mApplication"

    invoke-static {v0, p1, v1, p2}, Ldev/apkbunker/guard/BunkerApp;->o(Ljava/lang/Class;Ljava/lang/Object;Ljava/lang/String;Ljava/lang/Object;)V

    :cond_43
    return-void
.end method

.method public final r(Landroid/content/Context;I)V
    .registers 3

    .line 215
    iget p1, p0, Ldev/apkbunker/guard/BunkerApp;->b:I

    const/4 p2, 0x2

    if-ne p1, p2, :cond_6

    return-void

    :cond_6
    const/4 p2, 0x1

    if-eq p1, p2, :cond_16

    .line 218
    invoke-static {}, Landroid/os/Process;->myPid()I

    move-result p1

    invoke-static {p1}, Landroid/os/Process;->killProcess(I)V

    const/16 p1, 0xa

    .line 219
    invoke-static {p1}, Ljava/lang/System;->exit(I)V

    return-void

    .line 216
    :cond_16
    new-instance p1, Ljava/lang/RuntimeException;

    invoke-direct {p1}, Ljava/lang/RuntimeException;-><init>()V

    throw p1
.end method

.method public registerActivityLifecycleCallbacks(Landroid/app/Application$ActivityLifecycleCallbacks;)V
    .registers 3

    .line 316
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_8

    invoke-virtual {v0, p1}, Landroid/app/Application;->registerActivityLifecycleCallbacks(Landroid/app/Application$ActivityLifecycleCallbacks;)V

    return-void

    .line 317
    :cond_8
    invoke-super {p0, p1}, Landroid/app/Application;->registerActivityLifecycleCallbacks(Landroid/app/Application$ActivityLifecycleCallbacks;)V

    return-void
.end method

.method public registerComponentCallbacks(Landroid/content/ComponentCallbacks;)V
    .registers 3

    .line 328
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_8

    invoke-virtual {v0, p1}, Landroid/app/Application;->registerComponentCallbacks(Landroid/content/ComponentCallbacks;)V

    return-void

    .line 329
    :cond_8
    invoke-super {p0, p1}, Landroid/app/Application;->registerComponentCallbacks(Landroid/content/ComponentCallbacks;)V

    return-void
.end method

.method public registerOnProvideAssistDataListener(Landroid/app/Application$OnProvideAssistDataListener;)V
    .registers 3

    .line 340
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_8

    invoke-virtual {v0, p1}, Landroid/app/Application;->registerOnProvideAssistDataListener(Landroid/app/Application$OnProvideAssistDataListener;)V

    return-void

    .line 341
    :cond_8
    invoke-super {p0, p1}, Landroid/app/Application;->registerOnProvideAssistDataListener(Landroid/app/Application$OnProvideAssistDataListener;)V

    return-void
.end method

.method public unregisterActivityLifecycleCallbacks(Landroid/app/Application$ActivityLifecycleCallbacks;)V
    .registers 3

    .line 322
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_8

    invoke-virtual {v0, p1}, Landroid/app/Application;->unregisterActivityLifecycleCallbacks(Landroid/app/Application$ActivityLifecycleCallbacks;)V

    return-void

    .line 323
    :cond_8
    invoke-super {p0, p1}, Landroid/app/Application;->unregisterActivityLifecycleCallbacks(Landroid/app/Application$ActivityLifecycleCallbacks;)V

    return-void
.end method

.method public unregisterComponentCallbacks(Landroid/content/ComponentCallbacks;)V
    .registers 3

    .line 334
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_8

    invoke-virtual {v0, p1}, Landroid/app/Application;->unregisterComponentCallbacks(Landroid/content/ComponentCallbacks;)V

    return-void

    .line 335
    :cond_8
    invoke-super {p0, p1}, Landroid/app/Application;->unregisterComponentCallbacks(Landroid/content/ComponentCallbacks;)V

    return-void
.end method

.method public unregisterOnProvideAssistDataListener(Landroid/app/Application$OnProvideAssistDataListener;)V
    .registers 3

    .line 346
    iget-object v0, p0, Ldev/apkbunker/guard/BunkerApp;->a:Landroid/app/Application;

    if-eqz v0, :cond_8

    invoke-virtual {v0, p1}, Landroid/app/Application;->unregisterOnProvideAssistDataListener(Landroid/app/Application$OnProvideAssistDataListener;)V

    return-void

    .line 347
    :cond_8
    invoke-super {p0, p1}, Landroid/app/Application;->unregisterOnProvideAssistDataListener(Landroid/app/Application$OnProvideAssistDataListener;)V

    return-void
.end method
