# 서드파티 고지 (Third-Party Notices)

이 게임(한 번 더 망치질 / One More Strike)의 코드·효과음·문장과 대부분의 그림은 이 프로젝트에서 직접 만들었습니다.
아래는 게임에 포함된 외부 구성 요소의 저작권과 라이선스입니다.

## Godot Engine — MIT License
이 게임은 Godot Engine 4.7.2로 만들어졌습니다. https://godotengine.org/license

Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md).
Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## FreeType
Portions of this software are copyright © 1996-2025 The FreeType Project (www.freetype.org). All rights reserved.

## 엔진에 포함된 그 밖의 구성 요소
Godot에 포함된 서드파티 구성 요소(HarfBuzz, ICU, ENet, Mbed TLS, SDL, zlib 등)의 저작권 표시와 라이선스 전문은
**[GODOT_COPYRIGHT.txt](GODOT_COPYRIGHT.txt)** 에 있습니다. 이 파일은 엔진에서 직접 뽑아 만들었고(`tools/gen_license_notice.gd`),
배포본에는 앱 안 `Contents/Resources/Licenses/` 폴더와 DMG의 `Licenses` 폴더에 함께 들어 있습니다.

## 글꼴 — SIL Open Font License 1.1
- Noto Sans KR — Copyright 2014-2021 Adobe (fonts/OFL-NotoSansKR.txt)
- Black Han Sans — Copyright 2015 The Black Han Sans Project Authors (fonts/OFL-BlackHanSans.txt)

글꼴은 수정하지 않고 게임에 포함했으며, 글꼴만 따로 판매하지 않습니다.

## 그림
- **나무 틀·고리** (`assets/ui/`): Kenney, "UI Pack - Adventure" — CC0 1.0 (퍼블릭 도메인). https://kenney.nl
  라이선스 원문: `assets/ui/Kenney-License.txt`
- **유물 아이콘** (`assets/relics/`): game-icons.net — Creative Commons Attribution 3.0 (CC BY 3.0). https://creativecommons.org/licenses/by/3.0/
  원본 흰 실루엣에 색 그라데이션·외곽선·그림자를 더했습니다 (`tools/gen_relic_icons.gd`). 원본: `assets/relics_src/`
  - Icons made by **Lorc** (https://lorcblog.blogspot.com): anvil, scales, anvil-impact, feather, hammer-drop, fire-ring, rune-stone, gem-pendant, scroll-unfurled
  - Icons made by **Delapouite** (https://delapouite.com): hammer-break, drum, horseshoe, scabbard, ticket
  - Icons made by **Willdabeast** (http://wjbstories.blogspot.com): gold-bar
  - Icons made by **Caro Asercion**: coinflip

## 효과음
모든 효과음은 tools/gen_sfx.py로 직접 합성했습니다 (외부 음원·라이브러리 없음).

## 영감
이 게임은 강화 게임 장르와 ForgeTax(GraveYardDev)에서 영감을 받아 새로 만든 독립 작품입니다.
ForgeTax 및 그 개발사와는 아무 관계가 없으며, 다른 게임의 이름·화면·그래픽·사운드·문장·수치·코드를 사용하지 않았습니다.
