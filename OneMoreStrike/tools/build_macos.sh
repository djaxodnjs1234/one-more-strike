#!/bin/bash
# 한 번 더 망치질 — macOS 배포 빌드
#   테스트 → .app 내보내기 → 한국어 앱 이름 → 서명 → 검증 → ZIP·DMG → SHA-256
#
# 사용법:  tools/build_macos.sh
# 환경 변수(선택):
#   GODOT=/path/to/Godot           Godot 4.7 실행 파일 (기본: ~/GodotTools/Godot.app/Contents/MacOS/Godot)
#   SKIP_TESTS=1                   테스트 생략
#   DEVELOPER_ID="Developer ID Application: 이름 (TEAMID)"   Apple 개발자 인증서로 서명 (없으면 ad-hoc 서명)
#   NOTARY_PROFILE=프로필이름       `xcrun notarytool store-credentials`로 저장한 공증 프로필 (DEVELOPER_ID와 함께)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"          # Godot 프로젝트 폴더
OUT="$(cd "$ROOT/.." && pwd)/build"
GODOT="${GODOT:-$HOME/GodotTools/Godot.app/Contents/MacOS/Godot}"
VERSION="$(grep -E '^config/version=' "$ROOT/project.godot" | cut -d'"' -f2)"
APP="$OUT/OneMoreStrike.app"
ZIP="$OUT/OneMoreStrike-macOS-v$VERSION.zip"
DMG="$OUT/OneMoreStrike-macOS-v$VERSION.dmg"

echo "▶ 한 번 더 망치질 v$VERSION macOS 빌드"
[ -x "$GODOT" ] || { echo "Godot 실행 파일을 찾을 수 없습니다: $GODOT"; exit 1; }
mkdir -p "$OUT"

echo "▶ 에셋 가져오기"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true

if [ "${SKIP_TESTS:-0}" != "1" ]; then
  echo "▶ 단위 테스트"
  "$GODOT" --headless --path "$ROOT" -s res://tests/unit_tests.gd 2>&1 | grep -E "FAIL|UNIT TESTS" || true
  "$GODOT" --headless --path "$ROOT" -s res://tests/unit_tests.gd >/dev/null 2>&1 || { echo "단위 테스트 실패"; exit 1; }
  echo "▶ 통합 테스트 (입력 주입)"
  "$GODOT" --headless --path "$ROOT" -- --autotest --seed=12345 2>&1 | grep -E "FAIL|AUTOTEST:" || true
  "$GODOT" --headless --path "$ROOT" -- --autotest --seed=12345 >/dev/null 2>&1 || { echo "통합 테스트 실패"; exit 1; }
fi

echo "▶ .app 내보내기"
rm -rf "$APP"
"$GODOT" --headless --path "$ROOT" --export-release "macOS" "$APP" >/dev/null 2>&1
[ -x "$APP/Contents/MacOS/OneMoreStrike" ] || { echo "내보내기 실패"; exit 1; }

echo "▶ 앱 이름 지역화 (한국어: 한 번 더 망치질 / 영어: One More Strike)"
RES="$APP/Contents/Resources"
mkdir -p "$RES/ko.lproj" "$RES/en.lproj"
printf '"CFBundleDisplayName" = "한 번 더 망치질";\n"CFBundleName" = "한 번 더 망치질";\n' > "$RES/ko.lproj/InfoPlist.strings"
printf '"CFBundleDisplayName" = "One More Strike";\n"CFBundleName" = "One More Strike";\n' > "$RES/en.lproj/InfoPlist.strings"
PLIST="$APP/Contents/Info.plist"
plutil -replace LSHasLocalizedDisplayName -bool YES "$PLIST"
plutil -replace CFBundleDevelopmentRegion -string ko "$PLIST"
plutil -replace CFBundleLocalizations -json '["ko","en"]' "$PLIST"
rmdir "$APP/Contents/Frameworks" 2>/dev/null || true

echo "▶ 라이선스 고지 동봉 (앱 안 Contents/Resources/Licenses)"
"$GODOT" --headless --path "$ROOT" -s res://tools/gen_license_notice.gd >/dev/null 2>&1 || true
LIC="$RES/Licenses"
mkdir -p "$LIC"
cp "$ROOT/THIRD_PARTY_NOTICES.md" "$ROOT/GODOT_COPYRIGHT.txt" "$ROOT/fonts/OFL-NotoSansKR.txt" "$ROOT/fonts/OFL-BlackHanSans.txt" "$ROOT/assets/ui/Kenney-License.txt" "$LIC/"

echo "▶ 서명"
if [ -n "${DEVELOPER_ID:-}" ]; then
  codesign --force --deep --options runtime --timestamp -s "$DEVELOPER_ID" "$APP"
else
  codesign --force --deep --options runtime -s - "$APP"
  echo "  (Apple 개발자 인증서가 없어 ad-hoc 서명했습니다)"
fi
codesign --verify --deep --strict "$APP"
echo "  서명 검증 통과"

echo "▶ ZIP"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

if [ -n "${DEVELOPER_ID:-}" ] && [ -n "${NOTARY_PROFILE:-}" ]; then
  echo "▶ 공증 (notarytool)"
  xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm -f "$ZIP"
  ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
fi

echo "▶ DMG"
STAGE="$(mktemp -d)"
ditto "$APP" "$STAGE/OneMoreStrike.app"
ln -s /Applications "$STAGE/Applications"
ditto "$LIC" "$STAGE/Licenses"
rm -f "$DMG"
if hdiutil create -volname "One More Strike" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null 2>&1; then
  echo "  $DMG"
else
  echo "  (DMG 생성 실패 — ZIP만 사용하세요)"
fi
rm -rf "$STAGE"

echo "▶ 결과"
ls -lh "$ZIP" "$DMG" 2>/dev/null || true
shasum -a 256 "$ZIP" "$DMG" 2>/dev/null || true
echo "완료"
