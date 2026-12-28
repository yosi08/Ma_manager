#!/bin/zsh
# ./build.sh          → 빌드 (결과: ~/Library/Caches/MaManager-build/MaManager.app)
# ./build.sh install  → 만든 뒤 ~/Applications에 설치하고 실행
set -e
cd "$(dirname "$0")"

# 바탕화면(iCloud 등)은 파일에 확장 속성을 붙여 서명이 실패하므로 캐시 폴더에서 만든다
APP=~/Library/Caches/MaManager-build/MaManager.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macosx14.0" Sources/*.swift -o "$APP/Contents/MacOS/MaManager"
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "빌드 완료: $APP"

if [[ "$1" == "install" ]]; then
    mkdir -p ~/Applications
    pkill -x MaManager || true
    rm -rf ~/Applications/MaManager.app
    cp -R "$APP" ~/Applications/
    open ~/Applications/MaManager.app
    echo "설치 완료: ~/Applications/MaManager.app"
fi
