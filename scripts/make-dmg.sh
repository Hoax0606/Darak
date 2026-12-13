#!/bin/zsh
# Darak 배포 파일(DMG, ZIP)을 만든다. 터미널에서 실행한다:  ./scripts/make-dmg.sh
# 결과는 dist/ 에 생긴다. Finder 창 배치를 위해 처음 한 번 터미널의 Finder 제어(자동화) 허용 창이 뜰 수 있다.
set -euo pipefail

ROOT="${0:A:h:h}"
VOLUME="Darak"
VERSION=$(xcodebuild -project "$ROOT/Darak.xcodeproj" -configuration Release -showBuildSettings 2>/dev/null \
    | awk '$1 == "MARKETING_VERSION" { print $3; exit }')
WORK=$(mktemp -d /tmp/darak-dist.XXXXXX)
OUT="$ROOT/dist"
mkdir -p "$OUT"

if [[ -d "/Volumes/$VOLUME" ]]; then
    echo "/Volumes/$VOLUME 가 이미 마운트되어 있습니다. 먼저 꺼내 주세요." >&2
    exit 1
fi

echo "▸ Release 빌드 ($VERSION)"
xcodebuild -project "$ROOT/Darak.xcodeproj" -scheme Darak -configuration Release \
    -derivedDataPath "$WORK/build" build -quiet
APP="$WORK/build/Build/Products/Release/Darak.app"

echo "▸ ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$OUT/Darak-$VERSION.zip"

echo "▸ DMG 내용 준비"
STAGE="$WORK/stage"
mkdir -p "$STAGE/.background"
ditto "$APP" "$STAGE/Darak.app"
ln -s /Applications "$STAGE/Applications"
# 배경은 1x 한 장만 쓴다. 1x+2x를 합친 TIFF는 Finder가 화면(Retina/일반)에 따라 2배로 그리는 경우가 있었다.
sips -s dpiWidth 72 -s dpiHeight 72 "$ROOT/scripts/dmg/background.png" --out "$STAGE/.background/background.png" >/dev/null

echo "▸ 쓰기 가능한 DMG 만들고 Finder 창 꾸미기"
hdiutil create -srcfolder "$STAGE" -volname "$VOLUME" -fs HFS+ -format UDRW "$WORK/rw.dmg" -quiet
DEVICE=$(hdiutil attach -readwrite -noverify -noautoopen "$WORK/rw.dmg" | awk '/Apple_HFS/ { print $1 }')

# 창 480x580(배경) + 제목 막대 약 28 = bounds 높이 608(추정), 아이콘 128, 위에 앱 / 아래에 Applications (배경 그림의 화살표와 맞춘 위치).
osascript <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOLUME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set pathbar visible of container window to false
        set the bounds of container window to {200, 120, 680, 728}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 128
        set text size of viewOptions to 12
        set background picture of viewOptions to file ".background:background.png"
        set position of item "Darak.app" of container window to {240, 170}
        set position of item "Applications" of container window to {240, 430}
        -- 크기를 한 번 바꿨다 되돌려야 Finder가 창 크기를 .DS_Store에 저장한다(create-dmg와 같은 처리).
        set the bounds of container window to {200, 120, 670, 718}
        set the bounds of container window to {200, 120, 680, 728}
        close
        open
        update without registering applications
        delay 1
        close
    end tell
end tell
APPLESCRIPT

# 마운트했을 때 디스크 아이콘을 앱 아이콘으로 보이게 한다.
# Finder 창 설정이 .VolumeIcon.icns와 사용자 지정 아이콘 표시를 지우므로 반드시 그 뒤에 넣는다.
cp "$APP/Contents/Resources/Darak.icns" "/Volumes/$VOLUME/.VolumeIcon.icns"
SetFile -a C "/Volumes/$VOLUME"
sync
hdiutil detach "$DEVICE" -quiet

# 떼어 낸 이미지에 아이콘이 남았는지 확인한다.
mkdir -p "$WORK/check"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$WORK/check" "$WORK/rw.dmg" -quiet
if [[ ! -f "$WORK/check/.VolumeIcon.icns" ]] || ! GetFileInfo -a "$WORK/check" | grep -q C; then
    hdiutil detach "$WORK/check" -quiet
    echo "볼륨 아이콘이 DMG에 남지 않았습니다." >&2
    exit 1
fi
hdiutil detach "$WORK/check" -quiet

rm -f "$OUT/Darak-$VERSION.dmg"
hdiutil convert "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$OUT/Darak-$VERSION.dmg" -quiet
rm -rf "${WORK:?}"

echo "▸ 완료"
shasum -a 256 "$OUT/Darak-$VERSION.dmg" "$OUT/Darak-$VERSION.zip"
