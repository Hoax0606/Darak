<div align="center">

<img src="docs/images/icon.png" width="128" alt="Darak 아이콘">

# Darak

**macOS 27 메뉴바를 위한 다락.**<br>
자주 쓰는 아이콘은 그대로, 가끔 쓰는 아이콘은 다락에 넣어 두었다가 필요할 때 꺼내 씁니다.

![macOS 27](https://img.shields.io/badge/macOS-27%20Golden%20Gate-111827?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138?logo=swift&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-3FBF9A)
[![Release](https://img.shields.io/github/v/release/Hoax0606/Darak?label=download&color=FFD56B)](https://github.com/Hoax0606/Darak/releases/latest)

</div>

<p align="center">
  <img src="docs/images/layout.png" width="820" alt="배치 화면">
</p>

## 소개

macOS 27부터 메뉴바 아이콘은 MenuBarAgent가 한 창에 모아 그립니다. 그래서 예전 방식(거대한 빈 아이콘으로 밀어내기, 아이콘 창 옮기기)을 쓰던 메뉴바 정리 앱들이 제대로 동작하지 않게 됐습니다.

Darak은 macOS 27이 제공하는 설정을 그대로 사용해서 아이콘을 숨기고 순서를 바꿉니다. 아이콘을 숨겨도 **시계·배터리·와이파이 같은 Apple 항목은 평소처럼 바로 열리고**, 순서를 바꿀 때 **마우스 포인터가 움직이지 않습니다.**

## 기능

| | |
|---|---|
| **세 구역** | **Shown**(항상 보임), **Hidden**(필요할 때 꺼내 봄), **Always Hidden**(배치 화면에서만 보임) |
| **배치 화면** | 실제 메뉴바 아이콘 모양 그대로 세 줄에 보여 주고, 끌어다 놓으면 바로 적용됩니다 |
| **아이콘 순서 바꾸기** | 아이콘 하나하나의 순서를 바꿉니다. Stats처럼 아이콘이 여러 개인 앱도 각각 옮길 수 있습니다 |
| **Darak Bar** | 메뉴바에 마우스를 올리면 아래에 숨긴 아이콘이 나타나고, 누르면 그 앱의 메뉴가 열립니다 |
| **메뉴바 안에서 펼치기** | Bar 대신, 메뉴바 빈 곳을 클릭해서 숨긴 아이콘을 왼쪽 끝에 펼치고 접을 수도 있습니다 |
| **아이콘 간격** | 아이콘 사이 간격과 선택 여백을 조절합니다 |
| **로그인 시 실행** | 로그인할 때 자동으로 시작합니다 |

### Darak Bar

<p align="center">
  <img src="docs/images/bar.png" width="396" alt="Darak Bar">
</p>

메뉴바 어디에 마우스를 올려도 숨긴 아이콘이 메뉴바 바로 아래에 Liquid Glass 줄로 나타납니다. 아이콘을 누르면 그 앱만 잠깐 메뉴바에 꺼내 메뉴를 열고, 메뉴를 닫으면 다시 숨깁니다.

### 설정

<p align="center">
  <img src="docs/images/general.png" width="820" alt="일반 설정">
</p>

- **일반**: 숨긴 아이콘을 보여 주는 방식(Darak Bar / 메뉴바 안에서 펼치기), 로그인 시 실행
- **배치**: 세 줄 배치 화면
- **간격**: 아이콘 간격과 선택 여백(로그아웃 후 다시 로그인하면 모든 아이콘에 적용)
- **권한**: 필요한 권한의 상태와 시스템 설정 바로가기
- **정보**: 버전과 라이선스

## 설치

1. [Releases](https://github.com/Hoax0606/Darak/releases/latest)에서 **`Darak-x.y.z.dmg`**를 내려받습니다. (ZIP도 있습니다.)
2. DMG를 열고 **Darak을 Applications 폴더로 끌어다 놓습니다.**
3. 응용 프로그램에서 Darak을 실행합니다.
   - 처음 실행하면 **"Apple이 악성 코드가 없음을 확인할 수 없습니다"** 같은 경고가 뜹니다. Darak은 아직 Developer ID 서명과 Apple 공증을 받지 않았기 때문입니다.
   - **시스템 설정 → 개인정보 보호 및 보안**으로 가서 아래쪽의 **"그래도 열기"**를 누른 뒤 다시 실행합니다.
   - 또는 터미널에서 `xattr -dr com.apple.quarantine /Applications/Darak.app`를 실행해도 됩니다.
4. 설정 창의 **권한** 탭에서 손쉬운 사용, 전체 디스크 접근(필수)과 화면 기록(선택)을 허용합니다.

Darak을 종료하면 숨겼던 아이콘이 모두 다시 나타납니다. 지우려면 Darak을 종료한 뒤 응용 프로그램에서 휴지통으로 옮기면 됩니다.

## 사용법

1. Darak을 실행하면 설정 창이 열립니다. (로그인 시 자동 실행일 때는 조용히 시작합니다.)
2. **배치** 탭에서 아이콘을 Hidden이나 Always Hidden 줄로 끌어다 놓습니다. 같은 줄 안에서 끌면 순서가 바뀝니다.
3. 숨긴 아이콘은 메뉴바에 마우스를 올려 Darak Bar에서 꺼내 씁니다.
4. Darak은 메뉴바에 자기 아이콘을 두지 않습니다.
   - **메뉴바 빈 곳 우클릭**: 배치 설정 / 종료 메뉴
   - **Darak을 다시 실행**: 설정 창 열기

## 요구 사항

- macOS 27 이상 (27.0.1에서 개발하고 확인했습니다)
- 빌드하려면 Xcode 27

### 권한

| 권한 | 필수 | 용도 |
|---|---|---|
| 손쉬운 사용 | 필수 | 메뉴바 클릭을 알아채고, 아이콘 위치를 읽습니다 |
| 전체 디스크 접근 | 필수 | 아이콘을 숨기고 순서를 바꾸는 시스템 메뉴바 설정을 고칩니다 |
| 화면 기록 | 선택 | 배치 화면과 Darak Bar에 실제 아이콘 모양을 보여 줍니다. 없으면 앱 아이콘이 보입니다 |

Darak은 네트워크에 연결하지 않습니다.

## 빌드

직접 빌드할 수도 있습니다.

```sh
git clone https://github.com/Hoax0606/Darak.git
open Darak/Darak.xcodeproj
```

1. 타깃 **Darak → Signing & Capabilities**에서 Team을 자신의 계정으로 바꿉니다.
2. **Product → Run**(⌘R)으로 실행하거나, **Product → Archive**로 앱을 만들어 `/Applications`(응용 프로그램)에 넣습니다.
3. 앱 위치나 서명이 바뀌면 권한을 다시 허용해야 할 수 있습니다.

배포용 DMG와 ZIP은 터미널에서 `./scripts/make-dmg.sh`를 실행하면 `dist/`에 만들어집니다.

## 동작 방식

| 하는 일 | 방법 |
|---|---|
| 아이콘 숨기기 | 시스템 설정 → 메뉴 막대의 "메뉴 막대에서 허용" 앱별 스위치(`group.com.apple.controlcenter`의 `trackedApplications`)를 끄고 켭니다. 숨김 제한 방식이 아니라서 다른 아이콘의 클릭에 영향이 없습니다 |
| 순서 바꾸기 | 메뉴바 배치 표(`com.apple.MenuBar`의 `TrailingItemPreferredPositions`) 값을 고칩니다. MenuBarAgent가 바로 다시 배치하므로 드래그를 흉내 낼 필요가 없습니다 |
| 아이콘 위치와 모양 | 위치는 손쉬운 사용 API로 읽고, 모양은 ScreenCaptureKit으로 메뉴바 창만 찍어서 배경 없이 저장합니다 |
| 숨긴 앱 메뉴 열기 | 그 앱의 스위치만 잠깐 켜고, 메뉴바에 나타나면 대신 눌러 메뉴를 연 뒤, 메뉴가 닫히면 다시 끕니다 |

Darak이 끈 앱은 따로 기억해 두었다가 종료할 때 다시 켭니다. 사용자가 시스템 설정에서 직접 끈 앱은 건드리지 않습니다.

> [!WARNING]
> 다른 앱의 그룹 컨테이너 설정을 바꾸기 위해 CoreFoundation의 비공개 함수를 사용합니다. 그래서 App Store에는 올릴 수 없고, macOS 업데이트로 동작이 바뀔 수 있습니다.

## 알려진 제약

- **숨김은 앱 단위입니다.** 아이콘이 여러 개인 앱은 순서는 아이콘마다 바꿀 수 있지만, 숨기면 그 앱의 아이콘이 모두 숨겨집니다.
- **Apple 항목**(와이파이, 블루투스, 배터리 등)은 Darak이 숨기지 않습니다. 배치 화면의 "Apple 항목 숨기기…"를 누르면 시스템 설정의 메뉴 막대 화면이 열립니다. 시계는 숨길 수 없습니다.
- 숨긴 아이콘을 누르면, 메뉴가 그 앱의 원래 자리(Darak Bar 바로 위)에서 열립니다.
- Darak이 강제 종료되면 숨긴 앱이 꺼진 채로 남습니다. Darak을 다시 실행하거나 시스템 설정 → 메뉴 막대에서 켜면 돌아옵니다.
- 시스템 메뉴바 목록에 없는 앱(메뉴바에 한 번도 나온 적 없는 앱 등)은 숨길 수 없습니다.
- 아이콘 간격은 로그아웃 후 다시 로그인해야 모든 앱에 적용됩니다.

## 감사의 말

- [menu-hider](https://github.com/SkyCTing/menu-hider) (MIT): macOS 27 MenuBarAgent 연결 코드 일부를 가져왔습니다. 해당 파일에 원래 라이선스 고지가 있습니다.
- [Bartender](https://www.macbartender.com), [Ice](https://github.com/jordanbaird/Ice), [Thaw](https://github.com/thaw-app/Thaw), [bar27](https://github.com/ATTILA-KRB/bar27)의 동작과 공개된 기록을 참고했습니다. 이 프로젝트들의 코드는 포함하지 않았습니다.

## 라이선스

[MIT](LICENSE)
