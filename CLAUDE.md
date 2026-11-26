# 給 Claude 的專案規則（安全小隊）

這份是這個專案的「記憶」。每個在這個專案裡工作的 Claude 都要照著做。它是「畫畫小鎮」（https://github.com/yaufan/APP_Kids_Paint）、「字母寵物」（https://github.com/yaufan/APP_Kids_Paint_for_learning_writing）、「動物小餐廳」（https://github.com/yaufan/APP_Kids_Cook）、「小卡認天下」（https://github.com/yaufan/APP_Kids_Card_Game）、「想一想樂園」（https://github.com/yaufan/APP_Kids_Brainstorming）、「眼尖尖大挑戰」（https://github.com/yaufan/APP_Kids_FalseCharge）、「迷宮小冒險」（https://github.com/yaufan/APP_Kids_maze）和「小小生活家」（https://github.com/yaufan/APP_Kids_live_circ）的兄弟 APP，技術和流程照那邊（畫風不同），這裡寫這個專案自己的事。程式的架構最接近小小生活家（Python 畫 SVG、ParentPass、休息時間），有疑問先看那邊怎麼做。

## 和使用者合作
- **一律用繁體中文回覆**，用白話說明，少用技術名詞；要用的話順便解釋。
- 使用者用手機上的 Claude App 看對話，**打不開 artifact 連結**。圖片、影片、聲音、QR code 都用傳檔案的方式（SendUserFile）給。
- 設計階段：每個想法都畫成草圖（`docs/mockups/`）傳給使用者看，再問。
- 之後每做完一版：給示範影片片段、手機截圖、下載 QR code（和畫畫小鎮一樣）。
- 有要使用者決定的事，列出選項和我的建議，再問。
- 不要開 pull request，除非使用者要求。用了網路搜尋，回覆最後附「Sources:」和連結。

## 這個 APP
- 給 **3～6 歲**的小朋友，在台灣，國語為主：學安全。小朋友自己當戴安全帽的小隊員，三個幫手（汪汪警察、喵喵消防員、兔兔護士）。
- 四個世界（0.1 共 14 關）：馬路世界（紅綠燈、過馬路五步「集轉探避揮」、牽手不追球、安全帶和安全帽、走失了）、救災世界（地震趴掩穩、火災低姿勢和 119、颱風）、身體世界（身體紅綠燈、說「不要！」；0.1 做前兩關，預設打開、家長可以關，第一次先給家長看說明）、家裡世界（廚房、客廳、浴室、陽台找危險）。
- 每關結尾有給家長的問題卡和一句「回真實生活做做看」；獎勵只有徽章和家長打勾的「真實生活金徽章」，沒有分數。
- 內容不嚇人：平靜、就事論事，沒有可怕的畫面。
- 走失那關只存家長打的電話和小朋友怎麼叫爸媽，不存地址、不存全名，只存在手機裡。不用麥克風（「大聲說一次」是大按鈕）。
- 設計在 [docs/design.md](docs/design.md)，改設計時一起改它；草圖在 `docs/mockups/`。
- 畫風：**漫畫網點風**，只做一種（平塗、深藍細框、網點陰影、速度線、爆炸框的漫畫字）。flutter_svg 不能用 pattern／mask，網點用 Python 算成一顆一顆的小圓，漫畫字由 Flutter 用字型畫。要和兄弟 APP 的畫風**不一樣**。
- 每次玩多久由家長設定（預設 15 分鐘），時間到了溫柔地休息，說「換你去做了！」。
- 免費版：馬路世界全部＋地震一關；完整版：全部。購買只在家長模式。
- 技術名稱：Flutter 專案 `safety_team`、applicationId `com.yaufan.safetyteam`、APK `safety-team-版本-arm64.apk`、簽章環境變數 `SAFETY_TEAM_KEYSTORE`。
- 資安：不接受別的 APP 傳來的頁面（`flutter_deeplinking_enabled` 關掉、`overridePlatformDefaultLocation`），家長模式只能從家長關卡進去（`ParentPass`），不要任何權限。
- 不連網、不定位、沒有廣告、沒有帳號。以後上架要收費：免費下載一部分，一次買斷完整版，購買只在家長模式（要過家長關卡）。
- 每個動作都要有音效，全部用程式合成。
- 授權：非商業使用（`LICENSE`），中英文版本；別人做的部分（字型）在 `NOTICE.md`。
- 名稱：安全小隊。GitHub：https://github.com/yaufan/APP_Kids_Safety

## GitHub Actions
- 工作流程（照心情小屋，2026-11-15 加好；第一次放上 main 前要先問）：
  - `app.yml`（App）：推到 `main` 而且改到 `app/**` 時跑分析、全部測試（含完整流程）、打包 APK，約 15～20 分鐘。
  - `release.yml`（Release）：推到 `main` 而且改到 `app/pubspec.yaml`、`CHANGELOG.md` 或它自己時，版本還沒發布過就打包三個 APK 放上 Releases，約 20 分鐘；版本沒變約 1 分鐘。
  - `cleanup.yml`：手動，刪舊的建置檔案，約 1 分鐘。
- 推工作分支（`claude/...`）不會啟動任何工作流程。
- 簽章：和畫畫小鎮用**同一把測試金鑰**（別名 `kidspaint`），Secrets 名稱一樣：`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`，要放在這個專案的 Actions → Secrets → Repository secrets。指紋 `TEST_KEY_SHA256` 寫在工作流程裡。以後上架要換成正式的上傳金鑰。
- 發新版本：`app/pubspec.yaml` 的 `version`、`app/lib/app/version.dart` 的預設值、`CHANGELOG.md` 最上面一段（`## 版本 …`）三個要一致（`test/version_test.dart` 檢查）。
- **任何會啟動 Actions 的動作，都要先問使用者，等使用者同意才做**，問的時候說清楚四件事：
  1. 會跑哪些工作流程。
  2. 這次大約用掉幾分鐘。
  3. 這個月目前用了多少。
  4. 跑完大約還剩多少。

  規則和畫畫小鎮的 `CLAUDE.md` 一樣；那個帳號每月 2,000 分鐘是所有私有專案共用的，Mac 主機的 1 分鐘算 10 分鐘。

## Git
- **發布新版本、做成可以安裝的 APK、給下載 QR code**：照 skill `release-kids-app`（`.claude/skills/release-kids-app/SKILL.md`），兄弟 APP 共用同一份。
- 在系統指定的 `claude/...` 工作分支上開發，commit 完就推這個分支。
- commit 訊息用英文寫清楚改了什麼和為什麼，結尾加系統要求的署名行。不要寫模型名稱。
- 不能 commit：金鑰、密碼、不公開的文件、`__pycache__`。

## 和畫畫小鎮共用的做法（開始寫程式時照著做）
- Flutter 3.47.8、Riverpod、flutter_svg、audioplayers、flutter_tts。存檔是一個 JSON 檔（`app/lib/core/store.dart`），沒有用 drift，所以本機跑測試**不用** sqlite 那段，直接 `flutter test`。
- 觸控：用原始的手指事件（`Listener`），手指一碰就畫。不要用拖曳手勢，它要移動 36 點才開始，小朋友短短的一筆會不見。
- 圖和聲音都用程式產生（SVG 用 Python 畫；聲音用 numpy 合成），不用別人的素材。
- 本機測試：在 `app/` 裡 `flutter test`（不含 `test/flow_test.dart`），`flutter analyze` 要零問題。以後加了 drift，才照畫畫小鎮的 `tools/run_tests.sh`（pubspec 的 sqlite 那段不能 commit）。
- 完整流程和截圖：`flutter test test/flow_test.dart`，截圖在 `app/build/screenshots/`。
- 示範影片（每一版都要給使用者）：在 `app/` 裡 `flutter test test/demo/demo_video_test.dart --dart-define=DEMO=true`（約 5～10 分鐘，要 ffmpeg），再在專案根目錄 `python3 tools/demo_audio.py` 把背景音樂和音效混進去。輸出 `app/build/demo/demo.mp4`；`chapters.txt` 是每一段開始的格數（每秒 10 格），用來剪新功能的片段。

## 程式在哪裡
- `app/lib/core/`：世界、14 關、幫手、安全大人、真實生活清單的名字（`content.dart`）；每一關的畫面和步驟（`levels.dart`：小小和大的差別、`crossWords` 集轉探避揮、`bodySpots` 身體紅綠燈的位置）；畫面裡的東西和它們的狀態（`scene.dart`：4:3 的框、`Look` 位置、`Sprite` 狀態）；步驟的種類（`steps.dart`：點、拖、選、按住、數字鍵盤、大聲說一次、找危險）；一關玩到哪裡（`run.dart`：純 Dart，測試直接玩完每一關）；設定、小隊員的樣子、存檔（`game.dart`：電話只存在這裡，不進 log；`Sitting` 這次玩了多久、`GateLock` 家長關卡連錯的鎖 1／5／15 分鐘）；存檔、聲音（`sounds.dart`：媒體音量、不搶聲音）、語音（`voice.dart`：只念最新的一句、背景不念）。
- `app/lib/app/`：路由和休息時間（`app.dart`，`RestGuard`：家長關卡、`/parent`、`/intro` 和背景的時間不算玩的時間，在背景不檢查；玩到哪裡存成 `Sitting`，關掉 10 分鐘內再打開接著算；手機時間往回調不多玩、不提早結束休息；切到背景時關掉家長的頁面）、`hero_art.dart`（小隊員的圖換成小朋友選的安全帽和膚色）、`widgets.dart`（`Pressable` 原始手指事件、漫畫字、對話框、爆炸框、`SystemBack` 手機的返回鍵、`IdleClose` 家長的頁面 5 分鐘沒碰就關、`HushOnLeave` 離開畫面停掉自己的話）。
- `app/lib/features/`：第一次選樣子（`setup/`）、基地（`base/`）、世界（`world/`）、關卡（`level/`：`scene_view.dart` 畫面和拖放、`step_panel.dart` 下面的按鈕和鍵盤、`level_screen.dart` 做完的頁）、安全帽（`helmet/`）、身體世界的家長說明（`intro/`，「我看過了」要過家長關卡）、休息（`rest/`）、家長關卡和家長模式（`parent/`）。
- 圖：`design/art/`（`kit.py` 漫畫網點畫法：shapely 形狀＋真的小圓網點＋clipPath＋深藍框；`hero.py` 15 個姿勢 × 4 種髮型、`helpers.py`、`road.py`、`rescue.py`、`body.py`、`home.py`、`badges.py`、`ui.py`、`icon.py`；`build.py all`、`sheet`、`fluttercheck`），約定在 `docs/art.md`；聲音：`design/sounds/make_sounds.py`（45 個檔）。

## 目前的狀態（2026-11-26）
- 0.1.1 已發布（2026-11-15）：Releases 有三個 APK，App 和 Release 都成功（0.1.0 同一天發布；第一次 Secrets 密碼貼錯，重貼後才成功）。
- **0.1.2 做好了、還沒發布**（在 `claude/relaxed-albattani-6mbwpz` 分支；推 `main` 要先問使用者）。本機分析、單元和畫面測試、手機和平板的完整流程、示範影片都過了。修的問題：
  - 身體世界的家長說明：「我看過了，開始」要先過家長關卡（小朋友自己按不會打開）。
  - 「大」的電話和 119 鍵盤：同一個數字按錯三次，對的數字發亮。
  - 玩的時間：背景的時間不算、在背景不會開始休息；關掉 10 分鐘內再打開接著算（存在存檔）；家長關卡上的時間不算；手機時間往回調不會提早結束休息；休息關掉 APP 也還在。
  - 手機的返回鍵不會關掉 APP（回到畫面上返回鍵去的地方）。
  - 家長關卡、家長模式、身體世界說明：切到背景或 5 分鐘沒碰就回到基地；家長關卡連錯的鎖 1／5／15 分鐘，存在存檔裡。
  - 聲音用媒體音量、不搶聲音（震動和靜音也聽得到）；音樂開和停照順序。Android 11 以上找得到手機的語音；語音在背景不念、只念最新的一句；離開畫面停掉那個畫面的話。
  - 不備份、不搬到新手機（電話真的只存在這支手機裡）；打包時多檢查相機、麥克風、聯絡人、照片的權限。
  - 小手機上身體紅綠燈的說明不會被切掉。
  - 測試在 `app/test/screens_test.dart`（0.1.2 的幾組）、`safety_test.dart`、`rules_test.dart`。
- 還沒修的小問題：時間到時正在玩的那一關直接被中斷（兄弟 APP 讓那一輪先玩完）；家長模式改電話改到一半就離開，存的是改到一半的號碼；360×640 的矮手機上，關卡的數字鍵盤最下面一排要往下捲才看得到。
- 還沒在真手機上試過：TTS 的聲音和速度、拖東西和按住的手感、聲音好不好聽（做的時候沒辦法用耳朵聽）、靜音和震動模式下的聲音、切到背景再回來時語音會不會接著說、Android 12 以上的備份真的關掉了，要使用者裝到手機後再看。
