#!/bin/zsh -f
set -euo pipefail

fail() {
  print -u2 -r -- "$1"
  exit 1
}

version=1.0.1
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
      print 'openrecorder-mac [--dmg FILE] [--dest DIRECTORY]'
      print 'Installs into ~/Applications. Uses the bundled DMG or downloads it from GitHub Releases.'
      exit 0 ;;
    *) fail "未知选项：$1" ;;
  esac
done

[[ "$(uname -s)" == Darwin ]] || fail '此安装包仅适用于 macOS。'
systemVersion=$(sw_vers -productVersion)
(( ${systemVersion%%.*} >= 13 )) || fail '录屏工坊需要 macOS 13 或更高版本。'
if [[ "$(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null)" == 1 ]]; then
  cpu=arm64
  expected=127a045fd7a2e88c225cd26baf834e4c6188dfb07435f84e91c4fd4fbab0eea0
else
  [[ "$(uname -m)" == x86_64 ]] || fail '此安装包仅适用于 Apple 芯片或 Intel Mac。'
  cpu=x86_64
  expected=9a297611d2e25f3a94580c6d763d80000000a168b0f5b191db8b319d598673ce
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
    image="$work/$asset"
    if ! curl --proto '=https' --proto-redir '=https' -fsSL "https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v$version/$asset" -o "$image"; then
      command -v gh >/dev/null || fail 'Download failed. Supply a local image with --dmg.'
      gh release download "v$version" --repo github.com/Vito-Lin-AIer/OpenRecorder --pattern "$asset" --dir "$work" --clobber
    fi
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
