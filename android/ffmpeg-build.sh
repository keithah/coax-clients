#!/usr/bin/env bash
# Builds the LGPL FFmpeg libraries of the Android app, and Media3's JNI on top of them, into lib/ beside this folder.
# The app ships this script, as the LGPL asks for: alone, it builds FFmpeg without that JNI. Needs Linux x86_64 with make, gcc, nasm, curl, unzip and xz.
set -euo pipefail

version=9.1
# From ffmpeg-9.1.tar.xz, after its .asc verified against release key FCF986EA15E6E293A5644F10B4322F04D67658D8.
sha256=1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433
ndk=r29
# Of the archive whose SHA-1 Google's SDK repository lists.
ndk_sha256=4abbbcdc842f3d4879206e9695d52709603e52dd68d3c1fff04b3b5e7a308ecf

root=$(cd "$(dirname "$0")/.." && pwd)
work=$root/build
mkdir -p "$work"
cd "$work"
die() { echo "ffmpeg-build: $*" >&2; exit 1; }
fetch() { # address, file, SHA-256
  [ -f "$2" ] || curl -fsSL -o "$2" "$1"
  echo "$3  $2" | sha256sum -c - || { rm -f "$2"; die "wrong SHA-256"; }
}
fetch "https://ffmpeg.org/releases/ffmpeg-$version.tar.xz" ffmpeg.tar.xz "$sha256"
fetch "https://dl.google.com/android/repository/android-ndk-$ndk-linux.zip" ndk.zip "$ndk_sha256"
rm -rf src android-ndk-$ndk "$root/lib"
mkdir src
tar -xf ffmpeg.tar.xz -C src --strip-components 1
unzip -q ndk.zip "android-ndk-$ndk/toolchains/llvm/*"
export PATH=$work/android-ndk-$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin:$PATH

for abi in arm64-v8a armeabi-v7a x86_64; do
  pages=(-Wl,-z,max-page-size=16384)
  case $abi in
    arm64-v8a) triple=aarch64-linux-android25; cpu=(--arch=aarch64) ;;
    armeabi-v7a) triple=armv7a-linux-androideabi25; cpu=(--arch=arm --cpu=armv7-a); pages=() ;;
    x86_64) triple=x86_64-linux-android25; cpu=(--arch=x86_64) ;;
  esac
  rm -rf "$abi"
  mkdir -p "$abi" "$root/lib/$abi"
  cd "$abi"
  # Names only, no paths: this line ends up inside the libraries. Media3 asks for `mp3` when it has MP2, and that decoder does both.
  # Only enable bwdif. FFmpeg also builds the shared LGPL field-handling code in yadif_common.c.
  ../src/configure \
    --enable-cross-compile --target-os=android "${cpu[@]}" --cc=$triple-clang --cxx=$triple-clang++ \
    --ar=llvm-ar --nm=llvm-nm --ranlib=llvm-ranlib --strip=llvm-strip --extra-ldflags="${pages[*]}" \
    --disable-everything --disable-autodetect --disable-network --disable-programs --disable-doc --disable-debug \
    --disable-avdevice --disable-avformat --disable-swscale \
    --enable-shared --disable-static --enable-decoder=ac3,eac3,mp3,dca,mpeg2video --enable-filter=bwdif 2>&1 | tee configure.log
  # configure only warns about a wrong name or an unmet dependency.
  if grep -E 'did not match anything|WARNING: Disabled' configure.log; then die "configure dropped a part"; fi
  make -j"$(nproc)"
  cp libavutil/libavutil.so libswresample/libswresample.so libavcodec/libavcodec.so libavfilter/libavfilter.so "$root/lib/$abi/"
  [ ! -f "$root/jni/ffmpeg_jni.cc" ] || $triple-clang++ -shared -fPIC -O2 -Wall -fvisibility=hidden -fno-exceptions -fno-rtti -fno-threadsafe-statics -nostdlib++ \
    "${pages[@]}" -Wl,--no-undefined -Wl,-soname,libffmpegJNI.so -ffile-prefix-map="$root"=. -I. -I../src \
    "$root/jni/ffmpeg_jni.cc" -L"$root/lib/$abi" -lavfilter -lavcodec -lswresample -lavutil -landroid -llog -o "$root/lib/$abi/libffmpegJNI.so"
  cd "$root/lib/$abi"
  llvm-strip --strip-unneeded ./*.so

  for lib in *.so; do
    dynamic=$(llvm-readelf -dW "$lib")
    if grep -q TEXTREL <<<"$dynamic"; then die "$abi/$lib: Android does not load text relocations"; fi
    allowed='avutil|swresample|avcodec|c|m|dl|log'
    if [ "$lib" = libffmpegJNI.so ]; then allowed+='|avfilter|android'; fi
    if grep NEEDED <<<"$dynamic" | grep -vE "\[lib($allowed)\.so\]"; then die "$abi/$lib needs that"; fi
    if [ $abi != armeabi-v7a ] && llvm-readelf -lW "$lib" | awk '$1 == "LOAD" && $NF != "0x4000" { bad = 1 } END { exit !bad }'; then
      die "$abi/$lib is not for 16 KB pages"
    fi
    [ "$lib" = libffmpegJNI.so ] && continue
    # What avutil_license() and avutil_configuration() answer, and their like of the other three.
    text=$(strings -a "$lib")
    grep -qx "${lib%.so} license: LGPL version 2.1 or later" <<<"$text" || die "$abi/$lib does not say LGPL 2.1"
    if grep -E -- '--enable-(gpl|nonfree|version3)|GPL version 3|(^|[^L])GPL version|unredistributable' <<<"$text"; then die "$abi/$lib: license"; fi
  done
  cd "$work"
done

cd "$root"
sha256sum lib/*/*.so | tee build/SHA256SUMS
du -ch lib/*/*.so
strings -a lib/arm64-v8a/libavutil.so | grep -E 'license:|--enable-cross'
