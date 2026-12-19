#!/bin/bash
# 只检查或构建，不启动应用，也不运行测试。
set -euo pipefail
cd "$(dirname "$0")"
mode="${1:-check}"
case "$mode" in
    check|app) ;;
    *) printf '用法：/bin/bash build.sh [check|app]\n' >&2; exit 2 ;;
esac

export DEVELOPER_DIR=/Library/Developer/CommandLineTools
export SDKROOT="$DEVELOPER_DIR/SDKs/MacOSX.sdk"
tools="$DEVELOPER_DIR/usr/bin"
if [[ ! -x "$tools/swiftc" || ! -d "$SDKROOT" ]]; then
    printf '找不到本机的 Apple Swift 编译器或 macOS SDK，已停止。\n' >&2
    exit 1
fi
export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
root="$PWD/.build/checks"
mkdir -p "$root"/{home,tmp,modules,cache}
export HOME="$root/home" CFFIXED_USER_HOME="$root/home" XDG_CACHE_HOME="$root/cache"
export TMPDIR="$root/tmp/" CLANG_MODULE_CACHE_PATH="$root/modules"
export SWIFT_MODULE_CACHE_PATH="$root/modules" SWIFT_DRIVER_MODULE_CACHE_PATH="$root/modules"
flags=(-swift-version 6 -sdk "$SDKROOT" -target arm64-apple-macosx14.0
       -parse-as-library -module-cache-path "$root/modules" -warnings-as-errors)

/usr/bin/plutil -lint Resources/Info.plist
"$tools/swiftc" "${flags[@]}" -typecheck Sources/*.swift
if [[ "$mode" == check ]]; then
    printf '源码已通过类型检查。未运行应用。\n'
    exit 0
fi

stage="$(/usr/bin/mktemp -d "$PWD/.build/package.XXXXXXXX")"
app="$stage/Jarvis.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$stage/Jarvis.iconset"
/usr/bin/sips -s format png Resources/Jarvis.svg --out "$stage/master.png" >/dev/null
for width in 16 32 128 256 512; do
    name="$stage/Jarvis.iconset/icon_${width}x${width}"
    /usr/bin/sips -z "$width" "$width" "$stage/master.png" --out "$name.png" >/dev/null
    /usr/bin/sips -z "$((width * 2))" "$((width * 2))" "$stage/master.png" --out "$name@2x.png" >/dev/null
done
/usr/bin/iconutil -c icns "$stage/Jarvis.iconset" -o "$app/Contents/Resources/Jarvis.icns"
/bin/cp -X Resources/Info.plist "$app/Contents/Info.plist"
"$tools/swiftc" "${flags[@]}" -O -module-name Jarvis -emit-executable Sources/*.swift \
    -o "$app/Contents/MacOS/Jarvis"
# 仅供本机使用。临时签名不需要开发者账号、证书或时间戳服务。
/usr/bin/codesign --force --sign - --timestamp=none "$app"
/usr/bin/codesign --verify --strict "$app"
if [[ -e "$PWD/Jarvis.app" ]]; then
    if [[ -L "$PWD/Jarvis.app" || "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$PWD/Jarvis.app/Contents/Info.plist")" != local.prototype.jarvis ]]; then
        printf '现有目录不是 Jarvis 原型，已保留原文件。\n' >&2
        exit 1
    fi
    /bin/mv "$PWD/Jarvis.app" "$stage/previous.app"
fi
if ! /bin/mv "$app" "$PWD/Jarvis.app"; then
    if [[ -d "$stage/previous.app" ]]; then /bin/mv "$stage/previous.app" "$PWD/Jarvis.app"; fi
    exit 1
fi
printf '已构建 %s，未启动。\n' "$PWD/Jarvis.app"
