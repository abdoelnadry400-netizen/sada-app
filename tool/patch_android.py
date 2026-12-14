#!/usr/bin/env python3
"""يظبط مشروع أندرويد اللي Flutter بيولّده: minSdk، native libs، مكتبة yt-dlp، والاسم."""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ANDROID = ROOT / "android"
YTDL = "0.18.1"


def log(msg):
    print(f"[patch] {msg}")


def patch_gradle():
    kts = ANDROID / "app" / "build.gradle.kts"
    groovy = ANDROID / "app" / "build.gradle"
    if kts.exists():
        p, is_kts = kts, True
    elif groovy.exists():
        p, is_kts = groovy, False
    else:
        sys.exit("build.gradle مش موجود")
    s = p.read_text(encoding="utf-8")
    orig = s

    # 1) minSdk = 24
    s = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 24", s)
    s = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 24", s)
    s = re.sub(r"minSdk\s*=\s*\d+", "minSdk = 24", s)
    s = re.sub(r"minSdkVersion\s+\d+", "minSdkVersion 24", s)

    # 2) packaging: useLegacyPackaging = true
    if "useLegacyPackaging" not in s:
        block = ("    packaging {\n        jniLibs {\n            useLegacyPackaging = true\n        }\n    }\n"
                 if is_kts else
                 "    packagingOptions {\n        jniLibs {\n            useLegacyPackaging = true\n        }\n    }\n")
        idx = s.find("android {")
        if idx == -1:
            sys.exit("مش لاقي بلوك android")
        brace = s.find("{", idx)
        s = s[:brace + 1] + "\n" + block + s[brace + 1:]

    # 3) مكتبات youtubedl-android
    if "youtubedl-android" not in s:
        deps = (
            f'    implementation("io.github.junkfood02.youtubedl-android:library:{YTDL}")\n'
            f'    implementation("io.github.junkfood02.youtubedl-android:ffmpeg:{YTDL}")\n'
            if is_kts else
            f"    implementation 'io.github.junkfood02.youtubedl-android:library:{YTDL}'\n"
            f"    implementation 'io.github.junkfood02.youtubedl-android:ffmpeg:{YTDL}'\n"
        )
        if re.search(r"^dependencies\s*\{", s, re.M):
            s = re.sub(r"(^dependencies\s*\{)", r"\1\n" + deps, s, count=1, flags=re.M)
        else:
            s += "\ndependencies {\n" + deps + "}\n"

    p.write_text(s, encoding="utf-8")
    log(f"{p.name}: minSdk=24, legacy packaging, yt-dlp deps ({'changed' if s != orig else 'already'})")


def patch_manifest():
    p = ANDROID / "app" / "src" / "main" / "AndroidManifest.xml"
    s = p.read_text(encoding="utf-8")

    if 'android:extractNativeLibs' not in s:
        s = s.replace("<application", '<application\n        android:extractNativeLibs="true"', 1)

    # صلاحيات الشبكة: Flutter بيحطها في مانيفست الـdebug بس، فنسخة الـrelease
    # بتطلع من غير إنترنت (وده اللي كان بيخلي yt-dlp يفشل بـ"No address associated with hostname")
    for perm in ("android.permission.INTERNET", "android.permission.ACCESS_NETWORK_STATE"):
        if perm not in s:
            idx = s.find(">")
            s = s[:idx + 1] + f'\n    <uses-permission android:name="{perm}" />' + s[idx + 1:]

    if "RECORD_AUDIO" not in s:
        s = s.replace("<manifest", '<manifest', 1)
        idx = s.find(">")
        s = s[:idx + 1] + '\n    <uses-permission android:name="android.permission.RECORD_AUDIO" />' + s[idx + 1:]

    s = re.sub(r'android:label="[^"]*"', 'android:label="esma3"', s, count=1)
    p.write_text(s, encoding="utf-8")
    log("AndroidManifest: label=esma3, extractNativeLibs, RECORD_AUDIO")


def patch_identity():
    """applicationId + namespace = com.rom2na.esma3"""
    for name in ("build.gradle.kts", "build.gradle"):
        p = ANDROID / "app" / name
        if not p.exists():
            continue
        s = p.read_text(encoding="utf-8")
        s = re.sub(r'namespace\s*=\s*"[^"]*"', 'namespace = "com.rom2na.esma3"', s)
        s = re.sub(r'namespace\s+"[^"]*"', 'namespace "com.rom2na.esma3"', s)
        s = re.sub(r'applicationId\s*=\s*"[^"]*"', 'applicationId = "com.rom2na.esma3"', s)
        s = re.sub(r'applicationId\s+"[^"]*"', 'applicationId "com.rom2na.esma3"', s)
        p.write_text(s, encoding="utf-8")
        log(f"{name}: applicationId=com.rom2na.esma3")
        break


def patch_release_no_minify():
    """إطفاء R8 (minify/shrink) في نسخة الـrelease: بيتسبب في كراش فوري لو مكتبة
    زي yt-dlp بتستخدم كلاسات بالاسم."""
    for name in ("build.gradle.kts", "build.gradle"):
        p = ANDROID / "app" / name
        if not p.exists():
            continue
        s = p.read_text(encoding="utf-8")
        kts = name.endswith(".kts")
        if not re.search(r"release\s*\{", s):
            log(f"{name}: مفيش بلوك release")
            return
        if kts:
            s = re.sub(r"(?m)^\s*isMinifyEnabled\s*=\s*\w+\s*$", "", s)
            s = re.sub(r"(?m)^\s*isShrinkResources\s*=\s*\w+\s*$", "", s)
            lines = "\n            isMinifyEnabled = false\n            isShrinkResources = false"
        else:
            s = re.sub(r"(?m)^\s*minifyEnabled\s+\w+\s*$", "", s)
            s = re.sub(r"(?m)^\s*shrinkResources\s+\w+\s*$", "", s)
            lines = "\n            minifyEnabled false\n            shrinkResources false"
        m = re.search(r"release\s*\{", s)
        brace = s.index("{", m.start())
        s = s[:brace + 1] + lines + s[brace + 1:]
        p.write_text(s, encoding="utf-8")
        log(f"{name}: R8 off in release")
        return


if __name__ == "__main__":
    patch_gradle()
    patch_manifest()
    patch_identity()
    patch_release_no_minify()
