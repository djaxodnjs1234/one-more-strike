# 한 번 더 망치질 (One More Strike) — 작업 안내

Godot 4 검 강화 게임. 게임패드 우선, 마우스·키보드도 지원. 한국어 + 영어. macOS + Windows.

## 사용자
- 한국어로, 쉽게 설명. 개발 도구에 익숙하지 않음.
- **글자·설명·스토리를 싫어함.** 화면 글은 최소한으로 짧게.
- 커밋·푸시는 요청할 때만.
- 이 파일(CLAUDE.md)도 저장소에 올린다 (2026-12-09 사용자 요청). **공개 저장소**이므로 이메일 같은 개인 정보는 적지 않는다.

## 지켜야 할 규칙
- 모든 문자열은 `OneMoreStrike/scripts/loc.gd`에 **ko와 en 둘 다**. 영어도 자연스럽게.
- 밸런스 수치는 `scripts/balance.gd`에만 둔다 (다른 곳에 숫자 하드코딩 금지, 문구도 수치에서 계산).
- 효과음은 `tools/gen_sfx.py`로 합성, 음이 있는 소리는 **C장조** 안에서.
- 게임패드·마우스·키보드 모두 동작해야 함. Mac 전용 코드 금지.
- 자동 로드(Settings, Sfx, Profile, Main)는 `-s` 스크립트에서 못 씀. GameState는 Profile을 참조하지 않는다.

## 명령어 (`OneMoreStrike` 폴더에서)
```
G=~/GodotTools/Godot.app/Contents/MacOS/Godot
$G --headless --path . -s res://tests/unit_tests.gd                 # 규칙 테스트 (1299개)
$G --headless --path . -- --autotest --seed=12345                   # 화면 흐름 테스트 (155개)
$G --always-on-top --disable-vsync --max-fps 60 --path . -- --capture=/절대경로 --seed=7 --lang=ko  # 화면 캡처 (en도 확인)
$G --headless --path . -s res://tests/balance_sim.gd -- --players=200 --hours=14 [--policy=balanced|careful|greedy]
$G --headless --path . -s res://tools/print_tables.gd               # 수치 표 출력
$G --headless --path . --import                                      # 새 에셋 가져오기
$G --headless --path . -s res://tools/gen_relic_icons.gd           # 유물 아이콘 다시 굽기 (assets/relics_src → assets/relics)
$G --headless --path . --export-release "Windows" ../build/OneMoreStrike-Windows/OneMoreStrike.exe  # Windows 빌드 (exe 하나에 데이터 내장)
$G --headless --main-pack ../build/OneMoreStrike-Windows/OneMoreStrike.exe -- --autotest --seed=12345  # Windows 빌드 데이터로 흐름 테스트
```
Windows 템플릿은 `windows_release_x86_64.exe`만 설치돼 있음 (~/Library/Application Support/Godot/export_templates/4.7.2.stable/).

## 현재 상태: v1.4.0 (2026-12-09 커밋 b59f3f4 · 푸시 · GitHub 릴리스 완료)
릴리스: https://github.com/djaxodnjs1234/one-more-strike/releases/tag/v1.4.0 (Windows zip · macOS dmg/zip). README·GUIDE·CHANGELOG·스크린샷(ko 22장·en 10장, `21-goals` 추가)도 v1.4에 맞춤.

게임 구조 (v1.3에서 정함):
- **주문**: 끝없이 이어짐. 납품마다 요구 단계 +1, 5번째마다 큰 의뢰. 의뢰는 안정/고수익 2개.
- **환생**: 일시정지 메뉴에서 언제든. 이번 삶에 번 금화 → **불씨**(√(금화/EMBER_DIV)). 파산하면 자동 환생, 불씨 70%.
- **영구 강화 10종** (불씨로 구매, 환생해도 유지). 일부는 항구·왕성에 가야 열림.
- **피버**: 20타마다 3타 공짜 · 대성공 2배 · 파괴 −25%.
- **대장간 7곳**: 마을 → 항구 → 왕성만 구현, 화산·빙하·천공·신의 대장간은 "준비 중".
  - 이동 조건 = 목표 단계 검 N자루 (마을 +17×4, 항구 +19×3, 왕성 +20×3 = 전설). 개수는 환생해도 유지, 이동하면 0.
  - 사용자 요청: 장소 이동은 **빡세게**, 이동하면 확실한 이득.
- 새 검 값은 주문 단계가 높을수록 비싸짐 (`ForgeRules.blank_cost`).

v1.4 (사용자 첫 플레이 피드백 "튜토리얼 없음 · 망치 너무 빠름 · 목표가 안 보임 · 유물 별로 · UI가 평평한 2D · 수상한 꾸러미 빼기"):
- 첫 주문 스포트라이트 안내 (`main.coach_step`, `hud._draw_coach`), 첫 삶 망치 느리게 시작 (`INTRO_SLOW_*`).
- 목표 화면 `Screen.GOALS` (첫 납품 뒤 1번 + 일시정지 메뉴).
- 유물: 아이콘 = game-icons.net(CC BY 3.0, **크레딧 필수**: 타이틀·크레딧 페이지·README·THIRD_PARTY_NOTICES), 효과 문구 = `Campaign.tool_short` (수치에서 계산), 긴 설명 삭제, 발동 시 아이콘 팝.
- 유물 수치: 운·금화 계열만 강화, 가격 ×1.15. **쌍둥이 모루 +4는 너무 셈** (항구 55→29분) → +3 유지.
- 나무 틀 UI = Kenney UI Pack Adventure (CC0) `assets/ui`, `ui_kit._wood/_framed`.

밸런스 결과 (봇 200명 중앙값, 사람은 약 1.3~1.5배):
첫 환생 17분 · 항구 54분(환생 3번) · 왕성 1시간 56분 · 전설 2시간 48분 · 파산 46%.

화면 캡처 팁: 게임 창이 다른 창에 가려지면 macOS가 느리게 돌려 캡처가 멈춘 듯 보임 → 위 명령처럼 `--disable-vsync --max-fps 60`을 붙인다.

## 남은 할 일
- 사용자가 직접 플레이해 보고 피드백 줄 예정 → 수치만 조정.
- 시뮬레이션에서 삶의 약 46%가 파산으로 끝남. 플레이 피드백 보고 판단.
- Windows 빌드는 **실제 Windows PC에서 아직 안 돌려 봄** (서명 없음 → SmartScreen 경고).
- 나중에: 나머지 대장간 4곳.
