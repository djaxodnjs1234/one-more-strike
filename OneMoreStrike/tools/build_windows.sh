#!/bin/bash
# 한 번 더 망치질 — Windows 배포 빌드 (macOS에서 실행)
#   테스트 → .exe 내보내기(게임 데이터 내장) → exe 속 데이터로 흐름 테스트 → ZIP(README·라이선스 동봉) → SHA-256
#
# 사용법:  tools/build_windows.sh
# 준비물:  Godot 4.7 export 템플릿 windows_release_x86_64.exe
#          (~/Library/Application Support/Godot/export_templates/4.7.2.stable/)
# 환경 변수(선택):
#   GODOT=/path/to/Godot           Godot 4.7 실행 파일 (기본: ~/GodotTools/Godot.app/Contents/MacOS/Godot)
#   SKIP_TESTS=1                   프로젝트 테스트 생략 (exe 속 데이터 흐름 테스트는 항상 실행)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"          # Godot 프로젝트 폴더
OUT="$(cd "$ROOT/.." && pwd)/build"
GODOT="${GODOT:-$HOME/GodotTools/Godot.app/Contents/MacOS/Godot}"
VERSION="$(grep -E '^config/version=' "$ROOT/project.godot" | cut -d'"' -f2)"
EXE_DIR="$OUT/OneMoreStrike-Windows"
EXE="$EXE_DIR/OneMoreStrike.exe"
ZIP="$OUT/OneMoreStrike-Windows-v$VERSION.zip"

echo "▶ 한 번 더 망치질 v$VERSION Windows 빌드"
[ -x "$GODOT" ] || { echo "Godot 실행 파일을 찾을 수 없습니다: $GODOT"; exit 1; }
mkdir -p "$EXE_DIR"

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

echo "▶ .exe 내보내기"
rm -f "$EXE"
"$GODOT" --headless --path "$ROOT" --export-release "Windows" "$EXE" >/dev/null 2>&1
[ -s "$EXE" ] || { echo "내보내기 실패"; exit 1; }

echo "▶ exe 속 게임 데이터로 통합 테스트"
CHECK="$(mktemp -d)"
( cd "$CHECK" && "$GODOT" --headless --main-pack "$EXE" -- --autotest --seed=12345 2>&1 | grep -E "FAIL|AUTOTEST:" ) || true
( cd "$CHECK" && "$GODOT" --headless --main-pack "$EXE" -- --autotest --seed=12345 >/dev/null 2>&1 ) || { echo "exe 데이터 테스트 실패"; rm -rf "$CHECK"; exit 1; }
rm -rf "$CHECK"

echo "▶ 라이선스 고지"
"$GODOT" --headless --path "$ROOT" -s res://tools/gen_license_notice.gd >/dev/null 2>&1 || true

echo "▶ ZIP"
STAGE="$(mktemp -d)"
PKG="$STAGE/OneMoreStrike"
mkdir -p "$PKG/Licenses"
cp "$EXE" "$PKG/"
cp "$ROOT/THIRD_PARTY_NOTICES.md" "$ROOT/GODOT_COPYRIGHT.txt" "$ROOT/fonts/OFL-NotoSansKR.txt" "$ROOT/fonts/OFL-BlackHanSans.txt" "$ROOT/assets/ui/Kenney-License.txt" "$PKG/Licenses/"
# 메모장에서 한글이 깨지지 않도록 UTF-8(BOM) · CRLF
{
  printf '\xEF\xBB\xBF'
  printf '%s\r\n' \
    "한 번 더 망치질 (One More Strike) v$VERSION - Windows" \
    "" \
    "[실행]" \
    "OneMoreStrike.exe 를 더블클릭하세요." \
    "\"Windows의 PC 보호\" 창이 뜨면 [추가 정보] -> [실행]을 누르세요." \
    "(개인이 만든 게임이라 처음 한 번 나타날 수 있습니다.)" \
    "" \
    "[Run]" \
    "Double-click OneMoreStrike.exe." \
    "If \"Windows protected your PC\" appears, click [More info] -> [Run anyway]." \
    "" \
    "Windows 10 / 11 (64-bit)"
} > "$PKG/README.txt"
rm -f "$ZIP"
( cd "$STAGE" && zip -r -X -9 -q "$ZIP" OneMoreStrike )
rm -rf "$STAGE"

echo "▶ 결과"
ls -lh "$ZIP"
shasum -a 256 "$ZIP"
echo "완료"
