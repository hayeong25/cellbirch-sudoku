# Cellbirch Sudoku

Flutter로 만든 Android와 iOS용 스도쿠 게임 앱

## 화면

| Entry | Home | Play |
| :---: | :---: | :---: |
| <img src="https://github.com/user-attachments/assets/5fe7ba4e-acd5-45c5-9383-a2a0723ec4de" alt="Entry" width="195"> | <img src="https://github.com/user-attachments/assets/f46602ce-b6ec-4862-9a65-147cc5a655e1" alt="Home" width="195"> | <img src="https://github.com/user-attachments/assets/44adf781-e184-46d2-a786-0ce2de972071" alt="Play" width="195"> |

| Complete | Stats | Settings |
| :---: | :---: | :---: |
| <img src="https://github.com/user-attachments/assets/08527cb2-a715-47d1-ad83-8023b1e1d61f" alt="Complete" width="195"> | <img src="https://github.com/user-attachments/assets/9d5a0a5c-4123-46b2-bd33-e770d010daaa" alt="Stats" width="195"> | <img src="https://github.com/user-attachments/assets/1c7c6cd5-423f-4607-9850-1ceeb6eca7e5" alt="Settings" width="195"> |

## 아키텍처

Android 빌드는 `android/`, iOS 빌드는 `ios/`의 Flutter 호스트 사용

```text
Cellbirch Sudoku
├── lib/                                                 # Flutter 공통 앱 코드
│   ├── main.dart                                        # 앱 진입점, 초기화, 화면 전환과 세션 연결
│   ├── ui/                                              # Flutter 화면과 레이아웃
│   ├── game/                                            # 스도쿠 규칙·퍼즐·게임 상태
│   │   ├── game_controller.dart                         # 게임 입력, 타이머, 세션 저장 제어
│   │   ├── sudoku_game.dart                             # 보드 규칙, 메모, 실행 취소
│   │   ├── puzzle_catalog.dart                          # 퍼즐 카탈로그, 난이도, 일일 퍼즐 선택
│   │   └── game_snapshot.dart                           # 게임 진행 스냅샷과 직렬화
│   └── storage/                                         # 저장소 연동과 프로필 관리
│       ├── game_store.dart                              # 저장소 인터페이스와 네이티브 채널
│       └── game_profile.dart                            # 프로필 설정, 기록, 저장 형식 이전
├── android/                                             # Flutter 앱의 Android 프로젝트
│   └── app/
│       └── src/
│           └── main/
│               └── kotlin/
│                   └── dev/
│                       └── sudoku/
│                           └── offline/
│                               └── AndroidGameStore.kt  # DataStore 게임 진행 저장·복구
├── ios/                                                 # Flutter 앱의 iOS 프로젝트
│   └── Runner/
│       └── IOSGameStore.swift                           # iOS 게임 진행·프로필 파일 저장과 복구
├── assets/                                              # Flutter 배포용 퍼즐, 아이콘, 라이선스
│   ├── fonts/                                           # 앱 글꼴과 OFL 라이선스
│   └── puzzles.json                                     # 배포 퍼즐과 고정 ID
├── test/                                                # Flutter 단위·위젯 테스트
├── integration_test/                                    # 통합 테스트
├── tools/                                               # 퍼즐 생성, Android QA, 출시 검증
└── docs/                                                # 공개 문서
    └── release/                                         # 개인정보처리방침과 이용약관
```