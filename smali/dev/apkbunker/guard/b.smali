###### Class dev.apkbunker.guard.b (dev.apkbunker.guard.b)
.class public Ldev/apkbunker/guard/b;
.super Ljava/lang/Object;
.source "SourceFile"

# interfaces
.implements Ljava/lang/Runnable;


# annotations
.annotation system Ldalvik/annotation/EnclosingMethod;
    value = Ldev/apkbunker/guard/BunkerApp;->p(Landroid/content/Context;)V
.end annotation

.annotation system Ldalvik/annotation/InnerClass;
    accessFlags = 0x1
    name = null
.end annotation


# instance fields
.field public final synthetic a:Landroid/content/Context;

.field public final synthetic b:Ldev/apkbunker/guard/BunkerApp;


# direct methods
.method public constructor <init>(Ldev/apkbunker/guard/BunkerApp;Landroid/content/Context;)V
    .registers 3
    .annotation system Ldalvik/annotation/MethodParameters;
        accessFlags = {
            0x8010,
            0x1010
        }
        names = {
            null,
            null
        }
    .end annotation

    .annotation system Ldalvik/annotation/Signature;
        value = {
            "()V"
        }
    .end annotation

    .line 180
    iput-object p2, p0, Ldev/apkbunker/guard/b;->a:Landroid/content/Context;

    iput-object p1, p0, Ldev/apkbunker/guard/b;->b:Ldev/apkbunker/guard/BunkerApp;

    invoke-direct {p0}, Ljava/lang/Object;-><init>()V

    return-void
.end method


# virtual methods
.method public run()V
    .registers 5

    const/4 v0, 0x0

    :goto_1
    const-wide/16 v1, 0xbb8

    .line 184
    :try_start_3
    invoke-static {v1, v2}, Ljava/lang/Thread;->sleep(J)V
    :try_end_6
    .catch Ljava/lang/InterruptedException; {:try_start_3 .. :try_end_6} :catch_41

    .line 185
    iget-object v1, p0, Ldev/apkbunker/guard/b;->b:Ldev/apkbunker/guard/BunkerApp;

    invoke-static {v1}, Ldev/apkbunker/guard/BunkerApp;->a(Ldev/apkbunker/guard/BunkerApp;)Z

    move-result v1

    if-eqz v1, :cond_1e

    iget-object v1, p0, Ldev/apkbunker/guard/b;->b:Ldev/apkbunker/guard/BunkerApp;

    invoke-static {v1}, Ldev/apkbunker/guard/BunkerApp;->c(Ldev/apkbunker/guard/BunkerApp;)Z

    move-result v1

    if-eqz v1, :cond_1e

    iget-object v1, p0, Ldev/apkbunker/guard/b;->b:Ldev/apkbunker/guard/BunkerApp;

    iget-object v2, p0, Ldev/apkbunker/guard/b;->a:Landroid/content/Context;

    const/4 v3, 0x2

    invoke-static {v1, v2, v3}, Ldev/apkbunker/guard/BunkerApp;->d(Ldev/apkbunker/guard/BunkerApp;Landroid/content/Context;I)V

    .line 187
    :cond_1e
    iget-object v1, p0, Ldev/apkbunker/guard/b;->b:Ldev/apkbunker/guard/BunkerApp;

    invoke-static {v1}, Ldev/apkbunker/guard/BunkerApp;->b(Ldev/apkbunker/guard/BunkerApp;)Z

    move-result v1

    if-eqz v1, :cond_3e

    rem-int/lit8 v1, v0, 0x4

    if-nez v1, :cond_3e

    invoke-static {}, Ldev/apkbunker/guard/Native;->e()Z

    move-result v1

    if-eqz v1, :cond_3e

    invoke-static {}, Ldev/apkbunker/guard/Native;->c()Z

    move-result v1

    if-eqz v1, :cond_3e

    .line 188
    iget-object v1, p0, Ldev/apkbunker/guard/b;->b:Ldev/apkbunker/guard/BunkerApp;

    iget-object v2, p0, Ldev/apkbunker/guard/b;->a:Landroid/content/Context;

    const/4 v3, 0x4

    invoke-static {v1, v2, v3}, Ldev/apkbunker/guard/BunkerApp;->d(Ldev/apkbunker/guard/BunkerApp;Landroid/content/Context;I)V

    :cond_3e
    add-int/lit8 v0, v0, 0x1

    goto :goto_1

    :catch_41
    return-void
.end method
