#!/bin/zsh -f
set -euo pipefail

fail() {
  print -u2 -r -- "$1"
  exit 1
}

version=1.0.0
destination="$HOME/Applications"
image=''
while (( $# )); do
  case "$1" in
    --dest)
      destination=${2:?请提供安装目录}
      shift 2 ;;
    --dmg)
      image=${2:?请提供 DMG 路径}
      shift 2 ;;
    -h|--help)
      print 'openrecorder-install [--dmg 文件路径] [--dest 安装目录]'
      print '默认安装到 ~/Applications。优先使用随附的 DMG，否则通过 GitHub CLI 下载。'
      exit 0 ;;
    *) fail "未知选项：$1" ;;
  esac
done

[[ "$(uname -s)" == Darwin ]] || fail '此安装包仅适用于 macOS。'
systemVersion=$(sw_vers -productVersion)
(( ${systemVersion%%.*} >= 13 )) || fail '录屏工坊需要 macOS 13 或更高版本。'
if [[ "$(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null)" == 1 ]]; then
  cpu=arm64
  expected=939a0a1816de4b93321bf28af51feea6b037beb5dc73a1e4933a095334fbe893
else
  [[ "$(uname -m)" == x86_64 ]] || fail '此安装包仅适用于 Apple 芯片或 Intel Mac。'
  cpu=x86_64
  expected=916e196c0c36ea207964f32b4d4facc154c10fa5b74eec3a3dd3c3f669365edd
fi

asset="OpenRecorder-$version-macOS-$cpu.dmg"
destination=${destination:a}
target="$destination/OpenRecorder.app"
print -r -- "录屏工坊 $version ($cpu) → $target"
work=$(mktemp -d "${TMPDIR:-/tmp}/OpenRecorder.XXXXXXXX")
mountpoint="$work/volume"
staging=''
cleanup() {
  if [[ -d "$mountpoint" ]]; then
    if ! hdiutil detach "$mountpoint" -quiet; then
      print -u2 "请手动推出 $mountpoint"
      return 1
    fi
  fi
  rm -rf -- "$work"
  if [[ -n "$staging" ]]; then rm -rf -- "$staging"; fi
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP

if [[ -z "$image" ]]; then
  image="${0:A:h}/$asset"
  if [[ ! -f "$image" ]]; then
    command -v gh >/dev/null || fail '请安装 GitHub CLI 或通过 --dmg 指定本地安装包。'
    gh auth status --hostname github.com >/dev/null 2>&1 || fail '请先执行 gh auth login，或通过 --dmg 指定本地安装包。'
    gh release download "v$version" --repo github.com/Vito-Lin-AIer/OpenRecorder --pattern "$asset" --dir "$work"
    image="$work/$asset"
  fi
fi
[[ -f "$image" ]] || fail "找不到安装包：$image"
digest=$(shasum -a 256 < "$image")
[[ ${digest%% *} == "$expected" ]] || fail "校验失败，请确认使用 $cpu 版的 $asset。"
hdiutil attach -readonly -nobrowse -noautoopen -quiet -mountpoint "$mountpoint" "${image:a}"
sourceApp="$mountpoint/OpenRecorder.app"
codesign --verify --deep --strict "$sourceApp"
[[ "$(plutil -extract CFBundleIdentifier raw "$sourceApp/Contents/Info.plist")" == org.openrecorder.app ]] || fail '应用标识不符。'

mkdir -p "$destination"
zmodload zsh/system
lockFile="${TMPDIR:-/tmp}/org.openrecorder.install-$UID.lock"
touch "$lockFile"
zsystem flock -t 0 "$lockFile" || fail '正在安装录屏工坊，请稍后重试。'
if [[ -e "$target" || -L "$target" ]]; then
  if [[ ! -L "$target" ]] && diff -qr "$sourceApp" "$target" >/dev/null && codesign --verify --deep --strict "$target"; then
    print '相同版本已安装。'
    exit 0
  fi
  fail '目标位置已有其他内容，请通过 --dest 选择其他目录。'
fi

staging=$(mktemp -d "$destination/.OpenRecorder.XXXXXXXX")
ditto "$sourceApp" "$staging/OpenRecorder.app"
codesign --verify --deep --strict "$staging/OpenRecorder.app"
mv "$staging/OpenRecorder.app" "$target"
print -r -- "安装完成：$target"
