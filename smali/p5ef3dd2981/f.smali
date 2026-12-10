###### Class p5ef3dd2981.f (p5ef3dd2981.f)
.class public final Lp5ef3dd2981/f;
.super Ljava/lang/Object;
.source "SourceFile"


# static fields
.field public static final a:[C


# direct methods
.method static constructor <clinit>()V
    .registers 1

    .line 247
    const-string v0, "0123456789abcdef"

    invoke-virtual {v0}, Ljava/lang/String;->toCharArray()[C

    move-result-object v0

    sput-object v0, Lp5ef3dd2981/f;->a:[C

    return-void
.end method

.method public constructor <init>()V
    .registers 1

    .line 28
    invoke-direct {p0}, Ljava/lang/Object;-><init>()V

    return-void
.end method

.method public static a(Landroid/content/Context;)Z
    .registers 7

    .line 142
    const-string v0, "/"

    const/4 v1, 0x0

    :try_start_3
    invoke-virtual {p0}, Landroid/content/Context;->getPackageName()Ljava/lang/String;

    move-result-object v2

    .line 143
    invoke-virtual {p0}, Landroid/content/Context;->getApplicationInfo()Landroid/content/pm/ApplicationInfo;

    move-result-object v3

    .line 144
    iget-object v3, v3, Landroid/content/pm/ApplicationInfo;->dataDir:Ljava/lang/String;

    const/4 v4, 0x1

    if-eqz v3, :cond_3e

    .line 145
    new-instance v5, Ljava/lang/StringBuilder;

    invoke-direct {v5}, Ljava/lang/StringBuilder;-><init>()V

    invoke-virtual {v5, v0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {v5, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {v5}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;

    move-result-object v5

    invoke-virtual {v3, v5}, Ljava/lang/String;->endsWith(Ljava/lang/String;)Z

    move-result v5

    if-nez v5, :cond_3e

    new-instance v5, Ljava/lang/StringBuilder;

    invoke-direct {v5}, Ljava/lang/StringBuilder;-><init>()V

    invoke-virtual {v5, v0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {v5, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {v5, v0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {v5}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;

    move-result-object v0

    invoke-virtual {v3, v0}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v0

    if-nez v0, :cond_3e

    return v4

    .line 148
    :cond_3e
    invoke-virtual {p0}, Landroid/content/Context;->getPackageCodePath()Ljava/lang/String;

    move-result-object p0

    if-eqz p0, :cond_4b

    .line 149
    invoke-virtual {p0, v2}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result p0
    :try_end_48
    .catchall {:try_start_3 .. :try_end_48} :catchall_4b

    if-nez p0, :cond_4b

    return v4

    :catchall_4b
    :cond_4b
    return v1
.end method

.method public static b(Landroid/content/Context;)[Landroid/content/pm/Signature;
    .registers 4
    .annotation system Ldalvik/annotation/Throws;
        value = {
            Ljava/lang/Exception;
        }
    .end annotation

    .line 49
    invoke-virtual {p0}, Landroid/content/Context;->getPackageManager()Landroid/content/pm/PackageManager;

    move-result-object v0

    .line 50
    invoke-virtual {p0}, Landroid/content/Context;->getPackageName()Ljava/lang/String;

    move-result-object p0

    .line 51
    sget v1, Landroid/os/Build$VERSION;->SDK_INT:I

    const/16 v2, 0x1c

    if-lt v1, v2, :cond_25

    const/high16 v1, 0x8000000

    .line 52
    invoke-virtual {v0, p0, v1}, Landroid/content/pm/PackageManager;->getPackageInfo(Ljava/lang/String;I)Landroid/content/pm/PackageInfo;

    move-result-object p0

    .line 53
    invoke-static {p0}, Lp5ef3dd2981/d;->a(Landroid/content/pm/PackageInfo;)Landroid/content/pm/SigningInfo;

    move-result-object v0

    if-nez v0, :cond_1c

    const/4 p0, 0x0

    return-object p0

    .line 54
    :cond_1c
    invoke-static {p0}, Lp5ef3dd2981/d;->a(Landroid/content/pm/PackageInfo;)Landroid/content/pm/SigningInfo;

    move-result-object p0

    invoke-static {p0}, Lp5ef3dd2981/e;->a(Landroid/content/pm/SigningInfo;)[Landroid/content/pm/Signature;

    move-result-object p0

    return-object p0

    :cond_25
    const/16 v1, 0x40

    .line 57
    invoke-virtual {v0, p0, v1}, Landroid/content/pm/PackageManager;->getPackageInfo(Ljava/lang/String;I)Landroid/content/pm/PackageInfo;

    move-result-object p0

    .line 58
    iget-object p0, p0, Landroid/content/pm/PackageInfo;->signatures:[Landroid/content/pm/Signature;

    return-object p0
.end method

.method public static c()Z
    .registers 13

    .line 123
    const-string v0, "emulator"

    const-string v1, "vbox"

    const-string v2, "generic"

    const/4 v3, 0x0

    :try_start_7
    sget-object v4, Landroid/os/Build;->FINGERPRINT:Ljava/lang/String;

    invoke-static {v4}, Lp5ef3dd2981/f;->l(Ljava/lang/String;)Ljava/lang/String;

    move-result-object v4

    sget-object v5, Landroid/os/Build;->MODEL:Ljava/lang/String;

    invoke-static {v5}, Lp5ef3dd2981/f;->l(Ljava/lang/String;)Ljava/lang/String;

    move-result-object v5

    sget-object v6, Landroid/os/Build;->PRODUCT:Ljava/lang/String;

    invoke-static {v6}, Lp5ef3dd2981/f;->l(Ljava/lang/String;)Ljava/lang/String;

    move-result-object v6

    .line 124
    sget-object v7, Landroid/os/Build;->DEVICE:Ljava/lang/String;

    invoke-static {v7}, Lp5ef3dd2981/f;->l(Ljava/lang/String;)Ljava/lang/String;

    move-result-object v7

    sget-object v8, Landroid/os/Build;->BRAND:Ljava/lang/String;

    invoke-static {v8}, Lp5ef3dd2981/f;->l(Ljava/lang/String;)Ljava/lang/String;

    move-result-object v8

    sget-object v9, Landroid/os/Build;->HARDWARE:Ljava/lang/String;

    invoke-static {v9}, Lp5ef3dd2981/f;->l(Ljava/lang/String;)Ljava/lang/String;

    move-result-object v9

    .line 125
    sget-object v10, Landroid/os/Build;->MANUFACTURER:Ljava/lang/String;

    invoke-static {v10}, Lp5ef3dd2981/f;->l(Ljava/lang/String;)Ljava/lang/String;

    move-result-object v10

    .line 126
    invoke-virtual {v4, v2}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z

    move-result v11

    const/4 v12, 0x1

    if-nez v11, :cond_bb

    const-string v11, "unknown"

    invoke-virtual {v4, v11}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z

    move-result v11

    if-nez v11, :cond_bb

    invoke-virtual {v4, v1}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v11

    if-nez v11, :cond_bb

    .line 127
    invoke-virtual {v4, v0}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v11

    if-nez v11, :cond_bb

    const-string v11, "sdk_gphone"

    invoke-virtual {v4, v11}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v4

    if-eqz v4, :cond_55

    goto :goto_bb

    .line 128
    :cond_55
    const-string v4, "google_sdk"

    invoke-virtual {v5, v4}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v4

    if-nez v4, :cond_bb

    const-string v4, "Emulator"

    invoke-virtual {v5, v4}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v4

    if-nez v4, :cond_bb

    const-string v4, "Android SDK built for"

    .line 129
    invoke-virtual {v5, v4}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v4

    if-eqz v4, :cond_6e

    goto :goto_bb

    .line 130
    :cond_6e
    const-string v4, "goldfish"

    invoke-virtual {v9, v4}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v4

    if-nez v4, :cond_bb

    const-string v4, "ranchu"

    invoke-virtual {v9, v4}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v4

    if-nez v4, :cond_bb

    const-string v4, "vbox86"

    invoke-virtual {v9, v4}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v4

    if-eqz v4, :cond_87

    goto :goto_bb

    .line 131
    :cond_87
    const-string v4, "sdk"

    invoke-virtual {v6, v4}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v4

    if-nez v4, :cond_bb

    invoke-virtual {v6, v1}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v1

    if-nez v1, :cond_bb

    invoke-virtual {v6, v0}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v0

    if-nez v0, :cond_bb

    const-string v0, "gphone"

    .line 132
    invoke-virtual {v6, v0}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v0

    if-eqz v0, :cond_a4

    goto :goto_bb

    .line 133
    :cond_a4
    invoke-virtual {v8, v2}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z

    move-result v0

    if-eqz v0, :cond_b1

    invoke-virtual {v7, v2}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z

    move-result v0

    if-eqz v0, :cond_b1

    return v12

    .line 134
    :cond_b1
    const-string v0, "Genymotion"

    invoke-virtual {v10, v0}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v0
    :try_end_b7
    .catchall {:try_start_7 .. :try_end_b7} :catchall_bc

    if-eqz v0, :cond_ba

    return v12

    :cond_ba
    return v3

    :cond_bb
    :goto_bb
    return v12

    :catchall_bc
    return v3
.end method

.method public static d(Landroid/content/Context;)Z
    .registers 8

    const/4 v0, 0x0

    const/4 v1, 0x1

    .line 98
    :try_start_2
    const-string v2, "de.robv.android.xposed.XposedBridge"

    invoke-static {v2}, Ljava/lang/Class;->forName(Ljava/lang/String;)Ljava/lang/Class;
    :try_end_7
    .catch Ljava/lang/ClassNotFoundException; {:try_start_2 .. :try_end_7} :catch_8
    .catchall {:try_start_2 .. :try_end_7} :catchall_4f

    return v1

    .line 101
    :catch_8
    :try_start_8
    new-instance v2, Ljava/lang/Throwable;

    invoke-direct {v2}, Ljava/lang/Throwable;-><init>()V

    invoke-virtual {v2}, Ljava/lang/Throwable;->getStackTrace()[Ljava/lang/StackTraceElement;

    move-result-object v2

    array-length v3, v2

    const/4 v4, 0x0

    :goto_13
    if-ge v4, v3, :cond_30

    aget-object v5, v2, v4

    .line 102
    invoke-virtual {v5}, Ljava/lang/StackTraceElement;->getClassName()Ljava/lang/String;

    move-result-object v5

    .line 103
    const-string v6, "de.robv.android.xposed"

    invoke-virtual {v5, v6}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z

    move-result v6

    if-nez v6, :cond_2f

    const-string v6, "org.lsposed"

    invoke-virtual {v5, v6}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z

    move-result v5

    if-eqz v5, :cond_2c

    goto :goto_2f

    :cond_2c
    add-int/lit8 v4, v4, 0x1

    goto :goto_13

    :cond_2f
    :goto_2f
    return v1

    .line 106
    :cond_30
    const-string v2, "de.robv.android.xposed.installer"

    const-string v3, "org.lsposed.manager"

    const-string v4, "io.github.lsposed.manager"

    const-string v5, "org.meowcat.edxposed.manager"

    const-string v6, "com.saurik.substrate"

    filled-new-array {v2, v3, v4, v5, v6}, [Ljava/lang/String;

    move-result-object v2

    .line 111
    invoke-virtual {p0}, Landroid/content/Context;->getPackageManager()Landroid/content/pm/PackageManager;

    move-result-object p0
    :try_end_42
    .catchall {:try_start_8 .. :try_end_42} :catchall_4f

    const/4 v3, 0x0

    :goto_43
    const/4 v4, 0x5

    if-ge v3, v4, :cond_4f

    .line 113
    :try_start_46
    aget-object v4, v2, v3

    invoke-virtual {p0, v4, v0}, Landroid/content/pm/PackageManager;->getPackageInfo(Ljava/lang/String;I)Landroid/content/pm/PackageInfo;
    :try_end_4b
    .catch Landroid/content/pm/PackageManager$NameNotFoundException; {:try_start_46 .. :try_end_4b} :catch_4c
    .catchall {:try_start_46 .. :try_end_4b} :catchall_4f

    return v1

    :catch_4c
    add-int/lit8 v3, v3, 0x1

    goto :goto_43

    :catchall_4f
    :cond_4f
    return v0
.end method

.method public static e(Landroid/content/Context;)Ljava/lang/String;
    .registers 4

    .line 184
    invoke-virtual {p0}, Landroid/content/Context;->getPackageName()Ljava/lang/String;

    move-result-object v0

    .line 185
    invoke-virtual {p0}, Landroid/content/Context;->getPackageManager()Landroid/content/pm/PackageManager;

    move-result-object p0

    .line 187
    :try_start_8
    sget v1, Landroid/os/Build$VERSION;->SDK_INT:I

    const/16 v2, 0x1e

    if-lt v1, v2, :cond_17

    .line 188
    invoke-static {p0, v0}, Lp5ef3dd2981/b;->a(Landroid/content/pm/PackageManager;Ljava/lang/String;)Landroid/content/pm/InstallSourceInfo;

    move-result-object v1

    invoke-static {v1}, Lp5ef3dd2981/c;->a(Landroid/content/pm/InstallSourceInfo;)Ljava/lang/String;

    move-result-object p0
    :try_end_16
    .catchall {:try_start_8 .. :try_end_16} :catchall_17

    return-object p0

    .line 193
    :catchall_17
    :cond_17
    :try_start_17
    invoke-virtual {p0, v0}, Landroid/content/pm/PackageManager;->getInstallerPackageName(Ljava/lang/String;)Ljava/lang/String;

    move-result-object p0
    :try_end_1b
    .catchall {:try_start_17 .. :try_end_1b} :catchall_1c

    return-object p0

    :catchall_1c
    const/4 p0, 0x0

    return-object p0
.end method

.method public static f(Landroid/content/Context;Ljava/lang/String;)Z
    .registers 7

    const/4 v0, 0x0

    .line 174
    :try_start_1
    invoke-static {p0}, Lp5ef3dd2981/f;->e(Landroid/content/Context;)Ljava/lang/String;

    move-result-object p0

    const/4 v1, 0x1

    if-nez p0, :cond_9

    return v1

    .line 176
    :cond_9
    const-string v2, ","

    invoke-virtual {p1, v2}, Ljava/lang/String;->split(Ljava/lang/String;)[Ljava/lang/String;

    move-result-object p1

    array-length v2, p1

    const/4 v3, 0x0

    :goto_11
    if-ge v3, v2, :cond_23

    aget-object v4, p1, v3

    .line 177
    invoke-virtual {v4}, Ljava/lang/String;->trim()Ljava/lang/String;

    move-result-object v4

    invoke-virtual {v4, p0}, Ljava/lang/String;->equalsIgnoreCase(Ljava/lang/String;)Z

    move-result v4
    :try_end_1d
    .catchall {:try_start_1 .. :try_end_1d} :catchall_24

    if-eqz v4, :cond_20

    return v0

    :cond_20
    add-int/lit8 v3, v3, 0x1

    goto :goto_11

    :cond_23
    return v1

    :catchall_24
    return v0
.end method

.method public static g(Landroid/content/Context;Ljava/lang/String;)Z
    .registers 11

    const/4 v0, 0x0

    .line 204
    :try_start_1
    invoke-static {p0, p1}, Lp5ef3dd2981/f;->j(Landroid/content/Context;Ljava/lang/String;)[B

    move-result-object p1

    if-nez p1, :cond_8

    return v0

    .line 206
    :cond_8
    invoke-virtual {p0}, Landroid/content/Context;->getPackageCodePath()Ljava/lang/String;

    move-result-object p0

    .line 207
    new-instance v1, Ljava/util/zip/ZipFile;

    invoke-direct {v1, p0}, Ljava/util/zip/ZipFile;-><init>(Ljava/lang/String;)V
    :try_end_11
    .catchall {:try_start_1 .. :try_end_11} :catchall_87

    .line 209
    :try_start_11
    const-string p0, "SHA-256"

    invoke-static {p0}, Ljava/security/MessageDigest;->getInstance(Ljava/lang/String;)Ljava/security/MessageDigest;

    move-result-object p0

    .line 210
    new-instance v2, Ljava/lang/String;

    const-string v3, "UTF-8"

    invoke-direct {v2, p1, v3}, Ljava/lang/String;-><init>([BLjava/lang/String;)V

    const-string p1, "\n"

    invoke-virtual {v2, p1}, Ljava/lang/String;->split(Ljava/lang/String;)[Ljava/lang/String;

    move-result-object p1

    array-length v2, p1

    const/4 v3, 0x0

    :goto_26
    if-ge v3, v2, :cond_7f

    aget-object v4, p1, v3

    .line 211
    invoke-virtual {v4}, Ljava/lang/String;->trim()Ljava/lang/String;

    move-result-object v4

    .line 212
    invoke-virtual {v4}, Ljava/lang/String;->length()I

    move-result v5

    if-nez v5, :cond_35

    goto :goto_7c

    :cond_35
    const/16 v5, 0x3a

    .line 213
    invoke-virtual {v4, v5}, Ljava/lang/String;->lastIndexOf(I)I

    move-result v5

    if-gez v5, :cond_3e

    goto :goto_7c

    .line 215
    :cond_3e
    invoke-virtual {v4, v0, v5}, Ljava/lang/String;->substring(II)Ljava/lang/String;

    move-result-object v6

    add-int/lit8 v5, v5, 0x1

    .line 216
    invoke-virtual {v4, v5}, Ljava/lang/String;->substring(I)Ljava/lang/String;

    move-result-object v4

    .line 217
    invoke-virtual {v1, v6}, Ljava/util/zip/ZipFile;->getEntry(Ljava/lang/String;)Ljava/util/zip/ZipEntry;

    move-result-object v5
    :try_end_4c
    .catchall {:try_start_11 .. :try_end_4c} :catchall_68

    const/4 v6, 0x1

    if-nez v5, :cond_53

    .line 228
    :goto_4f
    :try_start_4f
    invoke-virtual {v1}, Ljava/util/zip/ZipFile;->close()V
    :try_end_52
    .catchall {:try_start_4f .. :try_end_52} :catchall_87

    return v6

    .line 219
    :cond_53
    :try_start_53
    invoke-virtual {p0}, Ljava/security/MessageDigest;->reset()V

    .line 220
    invoke-virtual {v1, v5}, Ljava/util/zip/ZipFile;->getInputStream(Ljava/util/zip/ZipEntry;)Ljava/io/InputStream;

    move-result-object v5

    const/16 v7, 0x2000

    .line 221
    new-array v7, v7, [B

    .line 223
    :goto_5e
    invoke-virtual {v5, v7}, Ljava/io/InputStream;->read([B)I

    move-result v8

    if-lez v8, :cond_6a

    invoke-virtual {p0, v7, v0, v8}, Ljava/security/MessageDigest;->update([BII)V

    goto :goto_5e

    :catchall_68
    move-exception p0

    goto :goto_83

    .line 224
    :cond_6a
    invoke-virtual {v5}, Ljava/io/InputStream;->close()V

    .line 225
    invoke-virtual {p0}, Ljava/security/MessageDigest;->digest()[B

    move-result-object v5

    invoke-static {v5}, Lp5ef3dd2981/f;->n([B)Ljava/lang/String;

    move-result-object v5

    invoke-virtual {v5, v4}, Ljava/lang/String;->equalsIgnoreCase(Ljava/lang/String;)Z

    move-result v4
    :try_end_79
    .catchall {:try_start_53 .. :try_end_79} :catchall_68

    if-nez v4, :cond_7c

    goto :goto_4f

    :cond_7c
    :goto_7c
    add-int/lit8 v3, v3, 0x1

    goto :goto_26

    .line 228
    :cond_7f
    :try_start_7f
    invoke-virtual {v1}, Ljava/util/zip/ZipFile;->close()V

    return v0

    :goto_83
    invoke-virtual {v1}, Ljava/util/zip/ZipFile;->close()V

    throw p0
    :try_end_87
    .catchall {:try_start_7f .. :try_end_87} :catchall_87

    :catchall_87
    return v0
.end method

.method public static h()Z
    .registers 5

    const/4 v0, 0x0

    .line 157
    :try_start_1
    const-string v1, "http.proxyHost"

    invoke-static {v1}, Ljava/lang/System;->getProperty(Ljava/lang/String;)Ljava/lang/String;

    move-result-object v1

    invoke-static {v1}, Lp5ef3dd2981/f;->i(Ljava/lang/String;)Z

    move-result v1

    const/4 v2, 0x1

    if-nez v1, :cond_55

    const-string v1, "https.proxyHost"

    .line 158
    invoke-static {v1}, Ljava/lang/System;->getProperty(Ljava/lang/String;)Ljava/lang/String;

    move-result-object v1

    invoke-static {v1}, Lp5ef3dd2981/f;->i(Ljava/lang/String;)Z

    move-result v1

    if-eqz v1, :cond_1b

    goto :goto_55

    .line 159
    :cond_1b
    invoke-static {}, Ljava/net/NetworkInterface;->getNetworkInterfaces()Ljava/util/Enumeration;

    move-result-object v1

    :cond_1f
    :goto_1f
    if-eqz v1, :cond_54

    .line 160
    invoke-interface {v1}, Ljava/util/Enumeration;->hasMoreElements()Z

    move-result v3

    if-eqz v3, :cond_54

    .line 161
    invoke-interface {v1}, Ljava/util/Enumeration;->nextElement()Ljava/lang/Object;

    move-result-object v3

    check-cast v3, Ljava/net/NetworkInterface;

    .line 162
    invoke-virtual {v3}, Ljava/net/NetworkInterface;->isUp()Z

    move-result v4

    if-nez v4, :cond_34

    goto :goto_1f

    .line 163
    :cond_34
    invoke-virtual {v3}, Ljava/net/NetworkInterface;->getName()Ljava/lang/String;

    move-result-object v3

    if-nez v3, :cond_3b

    goto :goto_1f

    .line 165
    :cond_3b
    const-string v4, "tun"

    invoke-virtual {v3, v4}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z

    move-result v4

    if-nez v4, :cond_53

    const-string v4, "tap"

    invoke-virtual {v3, v4}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z

    move-result v4

    if-nez v4, :cond_53

    const-string v4, "ppp"

    invoke-virtual {v3, v4}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z

    move-result v3
    :try_end_51
    .catchall {:try_start_1 .. :try_end_51} :catchall_56

    if-eqz v3, :cond_1f

    :cond_53
    return v2

    :cond_54
    return v0

    :cond_55
    :goto_55
    return v2

    :catchall_56
    return v0
.end method

.method public static i(Ljava/lang/String;)Z
    .registers 1

    if-eqz p0, :cond_e

    .line 245
    invoke-virtual {p0}, Ljava/lang/String;->trim()Ljava/lang/String;

    move-result-object p0

    invoke-virtual {p0}, Ljava/lang/String;->length()I

    move-result p0

    if-lez p0, :cond_e

    const/4 p0, 0x1

    return p0

    :cond_e
    const/4 p0, 0x0

    return p0
.end method

.method public static j(Landroid/content/Context;Ljava/lang/String;)[B
    .registers 5

    .line 234
    :try_start_0
    invoke-virtual {p0}, Landroid/content/Context;->getAssets()Landroid/content/res/AssetManager;

    move-result-object p0

    invoke-virtual {p0, p1}, Landroid/content/res/AssetManager;->open(Ljava/lang/String;)Ljava/io/InputStream;

    move-result-object p0

    .line 235
    new-instance p1, Ljava/io/ByteArrayOutputStream;

    invoke-direct {p1}, Ljava/io/ByteArrayOutputStream;-><init>()V

    const/16 v0, 0x2000

    .line 236
    new-array v0, v0, [B

    .line 238
    :goto_11
    invoke-virtual {p0, v0}, Ljava/io/InputStream;->read([B)I

    move-result v1

    if-lez v1, :cond_1c

    const/4 v2, 0x0

    invoke-virtual {p1, v0, v2, v1}, Ljava/io/ByteArrayOutputStream;->write([BII)V

    goto :goto_11

    .line 239
    :cond_1c
    invoke-virtual {p0}, Ljava/io/InputStream;->close()V

    .line 240
    invoke-virtual {p1}, Ljava/io/ByteArrayOutputStream;->toByteArray()[B

    move-result-object p0
    :try_end_23
    .catchall {:try_start_0 .. :try_end_23} :catchall_24

    return-object p0

    :catchall_24
    const/4 p0, 0x0

    return-object p0
.end method

.method public static k(Landroid/content/Context;)Z
    .registers 13

    const/4 v0, 0x0

    .line 66
    :try_start_1
    sget-object v1, Landroid/os/Build;->TAGS:Ljava/lang/String;

    const/4 v2, 0x1

    if-eqz v1, :cond_f

    .line 67
    const-string v3, "test-keys"

    invoke-virtual {v1, v3}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z

    move-result v1

    if-eqz v1, :cond_f

    return v2

    .line 69
    :cond_f
    const-string v3, "/system/bin/"

    const-string v4, "/system/xbin/"

    const-string v5, "/sbin/"

    const-string v6, "/su/bin/"

    const-string v7, "/vendor/bin/"

    const-string v8, "/product/bin/"

    const-string v9, "/system_ext/bin/"

    const-string v10, "/data/local/xbin/"

    const-string v11, "/data/local/bin/"

    filled-new-array/range {v3 .. v11}, [Ljava/lang/String;

    move-result-object v1

    const/4 v3, 0x0

    :goto_26
    const/16 v4, 0x9

    if-ge v3, v4, :cond_4c

    .line 75
    new-instance v4, Ljava/io/File;

    aget-object v5, v1, v3

    new-instance v6, Ljava/lang/StringBuilder;

    invoke-direct {v6}, Ljava/lang/StringBuilder;-><init>()V

    invoke-virtual {v6, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    const-string v5, "su"

    invoke-virtual {v6, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

    invoke-virtual {v6}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;

    move-result-object v5

    invoke-direct {v4, v5}, Ljava/io/File;-><init>(Ljava/lang/String;)V

    invoke-virtual {v4}, Ljava/io/File;->exists()Z

    move-result v4

    if-eqz v4, :cond_49

    return v2

    :cond_49
    add-int/lit8 v3, v3, 0x1

    goto :goto_26

    .line 78
    :cond_4c
    const-string v4, "com.topjohnwu.magisk"

    const-string v5, "io.github.huskydg.magisk"

    const-string v6, "eu.chainfire.supersu"

    const-string v7, "com.koushikdutta.superuser"

    const-string v8, "me.weishu.kernelsu"

    const-string v9, "com.kingroot.kinguser"

    filled-new-array/range {v4 .. v9}, [Ljava/lang/String;

    move-result-object v1

    .line 83
    invoke-virtual {p0}, Landroid/content/Context;->getPackageManager()Landroid/content/pm/PackageManager;

    move-result-object p0
    :try_end_60
    .catchall {:try_start_1 .. :try_end_60} :catchall_6d

    const/4 v3, 0x0

    :goto_61
    const/4 v4, 0x6

    if-ge v3, v4, :cond_6d

    .line 85
    :try_start_64
    aget-object v4, v1, v3

    invoke-virtual {p0, v4, v0}, Landroid/content/pm/PackageManager;->getPackageInfo(Ljava/lang/String;I)Landroid/content/pm/PackageInfo;
    :try_end_69
    .catch Landroid/content/pm/PackageManager$NameNotFoundException; {:try_start_64 .. :try_end_69} :catch_6a
    .catchall {:try_start_64 .. :try_end_69} :catchall_6d

    return v2

    :catch_6a
    add-int/lit8 v3, v3, 0x1

    goto :goto_61

    :catchall_6d
    :cond_6d
    return v0
.end method

.method public static l(Ljava/lang/String;)Ljava/lang/String;
    .registers 1

    if-nez p0, :cond_4

    .line 244
    const-string p0, ""

    :cond_4
    return-object p0
.end method

.method public static m(Landroid/content/Context;Ljava/lang/String;)Z
    .registers 6

    const/4 v0, 0x0

    if-eqz p1, :cond_3b

    .line 32
    invoke-virtual {p1}, Ljava/lang/String;->length()I

    move-result v1

    if-nez v1, :cond_a

    goto :goto_3b

    .line 34
    :cond_a
    :try_start_a
    invoke-static {p0}, Lp5ef3dd2981/f;->b(Landroid/content/Context;)[Landroid/content/pm/Signature;

    move-result-object p0

    if-eqz p0, :cond_3b

    .line 35
    array-length v1, p0

    if-nez v1, :cond_14

    goto :goto_3b

    .line 36
    :cond_14
    const-string v1, "SHA-256"

    invoke-static {v1}, Ljava/security/MessageDigest;->getInstance(Ljava/lang/String;)Ljava/security/MessageDigest;

    move-result-object v1

    const/4 v2, 0x0

    .line 37
    :goto_1b
    array-length v3, p0

    if-ge v2, v3, :cond_39

    .line 38
    invoke-virtual {v1}, Ljava/security/MessageDigest;->reset()V

    .line 39
    aget-object v3, p0, v2

    invoke-virtual {v3}, Landroid/content/pm/Signature;->toByteArray()[B

    move-result-object v3

    invoke-virtual {v1, v3}, Ljava/security/MessageDigest;->digest([B)[B

    move-result-object v3

    invoke-static {v3}, Lp5ef3dd2981/f;->n([B)Ljava/lang/String;

    move-result-object v3

    .line 40
    invoke-virtual {v3, p1}, Ljava/lang/String;->equalsIgnoreCase(Ljava/lang/String;)Z

    move-result v3
    :try_end_33
    .catchall {:try_start_a .. :try_end_33} :catchall_3b

    if-eqz v3, :cond_36

    return v0

    :cond_36
    add-int/lit8 v2, v2, 0x1

    goto :goto_1b

    :cond_39
    const/4 p0, 0x1

    return p0

    :catchall_3b
    :cond_3b
    :goto_3b
    return v0
.end method

.method public static n([B)Ljava/lang/String;
    .registers 7

    .line 250
    array-length v0, p0

    mul-int/lit8 v0, v0, 0x2

    new-array v0, v0, [C

    const/4 v1, 0x0

    .line 251
    :goto_6
    array-length v2, p0

    if-ge v1, v2, :cond_22

    .line 252
    aget-byte v2, p0, v1

    and-int/lit16 v3, v2, 0xff

    mul-int/lit8 v4, v1, 0x2

    .line 253
    sget-object v5, Lp5ef3dd2981/f;->a:[C

    ushr-int/lit8 v3, v3, 0x4

    aget-char v3, v5, v3

    aput-char v3, v0, v4

    add-int/lit8 v4, v4, 0x1

    and-int/lit8 v2, v2, 0xf

    .line 254
    aget-char v2, v5, v2

    aput-char v2, v0, v4

    add-int/lit8 v1, v1, 0x1

    goto :goto_6

    .line 256
    :cond_22
    new-instance p0, Ljava/lang/String;

    invoke-direct {p0, v0}, Ljava/lang/String;-><init>([C)V

    return-object p0
.end method
