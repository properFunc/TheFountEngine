#!/bin/sh
set -eu

android=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$android")
app="$root/boot"
out="$android/out"
name=FountWindow
package=org.fount.window
if [ "$#" -gt 0 ]; then
    app=$(cd "$1" && pwd)
    out="$app/out"
    name=$(basename "$app")
    case "$name" in
        [!a-zA-Z]*|*[!a-zA-Z0-9_]*) echo "Use an Android package identifier for the app folder" >&2; exit 1 ;;
    esac
    package="org.fount.$name"
fi
mkdir -p "$out"
cd "${FOUNT_ANDROID_TOOLS:-/public/.local/share/gpu-probes/apk}"

build_object() {
    source_dir=$1
    object=$2
    shift 2
    odin build "$source_dir" -collection:fount="$root" -target:freestanding_arm64 -build-mode:obj \
        -no-entry-point -reloc-mode:pic -o:speed -out:"$out/$object.o" "$@"
}

# Only the SDL object defines the window and event entry points
build_object "$root/fount_sdl" fount_sdl -define:FOUNT_LINK_SDL=false
build_object "$android" fount_android -define:FOUNT_LINK_SDL=true
build_object "$root/fount_engine" fount_engine -define:FOUNT_LINK_SDL=true
ar rcs "$out/libfount.a" "$out/fount_engine.o" "$out/fount_android.o" "$out/fount_sdl.o"

build_object "$app" app
cc -shared -nostdlib -Wl,-soname,libmain.so,-z,defs,-z,max-page-size=16384,--allow-shlib-undefined \
    "$out/app.o" "$out/libfount.a" \
    -L. -lSDL3 /system/lib64/libc.so -o "$out/libmain.so"

manifest="$android/AndroidManifest.xml"
if [ "$#" -gt 0 ]; then
    sed "s/android:label=\"Fount Window\"/android:label=\"$name\"/" "$manifest" > "$out/AndroidManifest.xml"
    manifest="$out/AndroidManifest.xml"
fi

libs=lib/x86_64-linux-gnu
qemu-x86_64 "$libs/ld-linux-x86-64.so.2" --library-path "$libs" android-15/aapt2 \
    link -I android-35/android.jar --rename-manifest-package "$package" --manifest "$manifest" -o "$out/unsigned.apk"

# Package the shared libraries alongside the existing SDL activity
python3 - "$out" <<'PY'
import sys
import zipfile
from pathlib import Path

out = Path(sys.argv[1])
with zipfile.ZipFile(out / "unsigned.apk", "a", compression=zipfile.ZIP_DEFLATED) as apk:
    apk.write("classes.dex")
    apk.write(out / "libmain.so", "lib/arm64-v8a/libmain.so")
    apk.write("libSDL3.so", "lib/arm64-v8a/libSDL3.so")
    apk.write("LICENSE.txt", "assets/SDL3-LICENSE.txt")
PY

apk="$out/$name.apk"
signer=android-15/lib/apksigner.jar
java -jar "$signer" sign --ks debug.p12 --ks-pass pass:android --out "$apk" "$out/unsigned.apk"
java -jar "$signer" verify "$apk"
echo "Verified $apk"

download=/sdcard/Download/$name.apk
cp "$apk" "$download"
cmp "$apk" "$download"
echo "Copied $download"
