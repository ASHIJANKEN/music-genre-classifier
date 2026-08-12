# 音楽ジャンル推定アプリ 仕様書

対象リポジトリ: `music-genre-classifier`（Flutterプロジェクト + 独立したPython MLスクリプト群）
調査日: 2026-08-12

---

## 1. 概要

- **アプリ名（内部）**: `music_genre_classifier`
- **表示名**: Music Genre Classifier（`MaterialApp.title` およびiOSの `CFBundleDisplayName` に設定。Android・Webは未設定のままテンプレート値）
- **目的**: ユーザーが端末から音楽ファイルを選択する、またはマイクで10秒間その場で録音すると、推論サーバー（`server/app/server.py`。自宅PC上のWSL2/Windows中継サーバー、またはGoogle Cloud Runへのデプロイのいずれか）にアップロードし、EDM系のサブジャンル（Techno / Trance / Tech House 等）を確信度（confidence）付きで推定・表示するアプリ。
- **対応プラットフォーム**: Android / iOS / Web（Flutter単一コードベース。マイク録音機能はWeb以外のみ、詳細は8章）
- **状態管理**: `provider` パッケージによる単一の `ChangeNotifierProvider`（`ModelProvider`）
- **バージョン**: `1.0.0+1`（`pubspec.yaml`）
- **推論方式**: オンデバイス推論（TFLite）は**廃止**され、Pythonサーバーにhttp(s)で問い合わせるクライアント/サーバー構成に一本化された（詳細は4章）。

> **注記**: `README.md` はかつてFlutterのデフォルトテンプレートのままだったが、コミット `abb55e8` / `1118a67` でプロジェクト固有の説明（アーキテクチャ概要、セットアップ手順、既知の制限、ライセンス）を含む形に全面改訂された。現在は `README.md` がユーザー向けの一次ドキュメント、本ドキュメント（`SPEC.md`）が詳細な技術仕様という役割分担になっている。ML側の設計判断・セットアップ手順（WSL/Windows中継・Cloud Runデプロイの双方）は引き続き `server/README.md` に詳しく記載されている。リポジトリのライセンスはAGPLv3（`LICENSE`、コミット `1118a67` で追加）。詳細は2章・5章・12章を参照。

### ML実装方針（`CLAUDE.md`）

- 自前でモデルを学習・実装する場合はPyTorchを使用する。
- 事前学習済みモデルを特徴量抽出器として利用する場合に限り、TensorFlowベースの実装（例: Essentiaの `discogs-effnet` / `genre_discogs400`）も許容される。ただし、その埋め込みの上に構築する分類器・学習パイプライン自体はPyTorchまたはscikit-learn等の軽量MLで実装する。
- 端末上のTFLite推論は既存の仕組みとして維持してよいが、新規に学習・変換スクリプトを追加する場合は学習パイプラインをPyTorchで実装し、必要に応じてONNX/TFLite形式へエクスポートする。
- 現状の実装（`server/app/genre_classifier.py`）はEssentia（TensorFlowベースの事前学習済みモデル）を特徴量抽出＋分類ヘッドとしてそのまま利用しており、自前の学習は行っていない（この方針上は許容される用法。追加学習を行う場合はPyTorchでの実装が必要）。

---

## 2. ディレクトリ構成

```
music-genre-classifier/
├── android/                 # Android platform project
├── ios/                     # iOS platform project
├── web/                     # Flutter Web
├── lib/                     # Dartアプリ本体
│   ├── main.dart
│   ├── models/genre_classification.dart
│   ├── providers/model_provider.dart      # サーバーURL・APIキーの永続化、分類呼び出し、接続状態（ヘルスチェック）監視
│   ├── screens/home_screen.dart           # マイク録音（10秒・自動分類、Web以外）+ ファイル選択UI
│   ├── services/
│   │   └── cloud_api_classifier.dart      # server/app/server.py を叩く唯一の分類器実装
│   └── widgets/
│       ├── audio_player_widget.dart       # 未使用（デッドコード、後述）
│       ├── classification_results.dart
│       ├── connection_status_indicator.dart # 推論サーバーの接続状態（接続中/未接続/確認中/不明）を表示するチップ
│       └── server_settings_sheet.dart     # 推論サーバーURL・APIキー設定ボトムシート
├── server/                   # Flutterから独立したPythonサーバープロジェクト
│   ├── README.md             # 設計判断・セットアップ手順（WSL/Windows中継・Cloud Runデプロイ）の一次資料
│   ├── app/                  # 本番デプロイ対象（Dockerビルドコンテキスト）
│   │   ├── genre_classifier.py   # Essentia (discogs-effnet + genre_discogs400) 推論本体
│   │   ├── server.py             # FastAPIサーバー（/classify, /health）。WSL直接起動・Docker/Cloud Runコンテナ起動の両対応
│   │   ├── server_windows.py     # Windows側の中継サーバー（WSL watcher.pyへ橋渡し）
│   │   ├── watcher.py            # WSL側の常駐推論プロセス（server_windows.py と対）
│   │   ├── requirements.txt      # essentia-tensorflow / fastapi / uvicorn 等
│   │   ├── Dockerfile            # Cloud Run等へのコンテナデプロイ用ビルド定義
│   │   ├── .dockerignore         # `docker build` 時の除外リスト
│   │   └── .gcloudignore         # `gcloud run deploy --source .` 時の除外リスト（Cloud Buildアップロード時に参照される）
│   └── eval/                 # 精度評価用（本番イメージには含まれない）
│       └── genre_classifier_eval.py  # reference_audio/ に対する精度評価スクリプト
├── test/
│   └── widget_test.dart      # デフォルトのスモークテスト1件のみ
├── .gitignore                # Flutterビルド成果物 + server/ の venv・モデル・参照音源 + .claude/settings.json（個人環境用設定、コミット`e72aa32`で追跡除外）を除外
├── LICENSE                   # GNU Affero General Public License v3.0（AGPLv3）。コミット`1118a67`で追加
├── pubspec.yaml / pubspec.lock
└── README.md                 # プロジェクト概要・アーキテクチャ・セットアップ手順・既知の制限・ライセンスを記載（後述）
```

`assets/models/` 以下のTFLiteモデルファイル、および `ModelSelector` ウィジェットは削除済み（後述）。Essentiaのモデルファイル（`server/app/essentia_models/`、約20MB）と評価用音源（`server/eval/reference_audio/`）はリポジトリにコミットされておらず、`.gitignore` で除外されている。`.claude/settings.json`（Claude CodeのBash許可設定）も個人環境向けとして`.gitignore`に追加され、追跡対象から外れている（コミット`e72aa32`）。

---

## 3. 依存パッケージ

### Flutter（`pubspec.yaml`）

| パッケージ | 用途 | 指定バージョン |
|---|---|---|
| `file_picker` | 音声ファイル選択（唯一の音声入力手段） | ^11.0.3 |
| `just_audio` | 音声再生（未使用ウィジェット内でのみ利用、後述） | ^0.9.36 |
| `provider` | 状態管理 | ^6.1.1 |
| `path_provider` | ファイルパス取得 | ^2.1.1 |
| `http` | 推論サーバーへのHTTP通信 | ^1.1.0 |
| `shared_preferences` | 推論サーバーURL・APIキーの永続化 | ^2.3.2 |
| `record` | マイク録音（`AudioRecorder`、10秒間・AAC-LC） | ^7.1.1 |
| `cupertino_icons` | アイコン | ^1.0.8 |
| `flutter_lints`（dev） | Lint | ^4.0.0 |

`tflite_flutter` は削除された。`pubspec.yaml` に `assets:` セクションは存在しない（TFLiteモデルアセットの宣言ごと削除されたため、旧仕様にあった `assets/sample_audio/` の不整合も解消済み）。

マイク録音用パッケージとして `record`（コミット `81fa771` で追加）が音声入力手段に加わった。録音権限の確認は `record` パッケージ自身が提供する `AudioRecorder.hasPermission()` 経由で行われ（内部でOS標準の権限ダイアログを表示する）、独立した `permission_handler` パッケージは引き続き含まれていない。

### Python（`server/app/requirements.txt`）

`essentia-tensorflow` / `fastapi` / `numpy` / `python-multipart` / `uvicorn[standard]` をバージョン固定で記載。WSL2上のvenv (`server/app/.venv-wsl/`) とDockerビルドの両方がこのファイルを共通の依存マニフェストとして参照する（Essentiaは Windows向けpip配布が無いため、WSL/Linuxでのみ動作）。

---

## 4. アーキテクチャ

### 4.1 全体構成

- `main.dart` が `ChangeNotifierProvider<ModelProvider>` でアプリ全体を包み、`HomeScreen` を唯一の画面として表示するシングルスクリーン構成（変更なし）。
- **分類ロジックは `CloudAPIClassifier`（`lib/services/cloud_api_classifier.dart`）1実装のみ**。旧仕様にあった `MusicClassifier` 抽象インターフェース（Strategyパターン）、`TensorFlowLiteClassifier`、`WebClassifier`、およびモバイル/Web間をコンパイル時に切り替える `platform_classifier_factory*.dart` 群（条件付きエクスポート）は**すべて削除**された。プラットフォーム分岐は存在しない。
- `CloudAPIClassifier` は `server/app/server.py` が公開する `POST /classify`（multipart、フィールド名 `audio`）にファイルをアップロードし、`{"primary_genre": str, "confidences": {label: float, ...}}` 形式のJSONレスポンスを受け取る。`apiKey` が空でなければ `Authorization: Bearer <apiKey>` ヘッダーを付与する（詳細は6.1節）。
- 推論サーバーのURLとAPIキーは固定ではなく、ユーザーがアプリ内の設定シート（`ServerSettingsSheet`）から入力し、`shared_preferences` に永続化する（サーバーURLのデフォルト値 `http://192.168.1.2:8000`、`lib/providers/model_provider.dart` の `defaultServerUrl`。APIキーのデフォルトは空文字）。
- `ModelProvider` は15秒間隔で `GET /health` をポーリングし（`checkConnection()` / `_startHealthChecks()`）、結果を `ConnectionStatus`（`unknown` / `checking` / `connected` / `disconnected`）として公開する。`HomeScreen` はこれを `ConnectionStatusIndicator` ウィジェット（緑=接続中、赤=未接続、オレンジ=確認中、灰=不明のアイコン+ラベル）で表示し、タップすると即座に再チェックできる。サーバーURL変更時・APIキー変更時にも自動的に再チェックが走る。
- `HomeScreen` は（Web以外のプラットフォームで）`AudioRecorder`（`record` パッケージ）によるマイク録音ボタンも備える。「Record & Classify Genre」ボタンをタップすると `hasPermission()` で権限を確認し、許可済みなら一時ディレクトリに `.m4a`（AAC-LC）で10秒間録音したのち自動的に `ModelProvider.classifyAudio()` を呼び出す（詳細は8章）。
- モデル切り替えUI（旧仕様の `ModelSelector`、オンデバイス/クラウドの切り替え）は削除された。切り替え可能なのは「どのサーバーに繋ぐか」「APIキー」のみ。

### 4.2 画面遷移

単一画面（`HomeScreen`）+ ボトムシート（`ServerSettingsSheet`、推論サーバーURL設定用）のみ。ルーティングパッケージは未使用（変更なし）。

### 4.3 データフロー

```
[音声入力] → HomeScreen
   ├─ ファイル選択: _pickAudioFile()
   │    ├─ Web: FilePicker(withData:true) → バイト列 + ファイル名を保持
   │    └─ Mobile/Desktop: FilePicker → ファイルパス + ファイル名を保持
   └─ マイク録音（Web以外）: _startRecording()
        └─ AudioRecorder で.m4a(AAC-LC)を10秒間録音 → _stopRecordingAndClassify()
           が録音ファイルパスを保持し、自動的に分類へ進む
        ↓
[ジャンル推定] → HomeScreen._classifyAudio()
   ├─ Web: ModelProvider.classifyAudioFromBytes(name, bytes)
   └─ 他: ModelProvider.classifyAudio(path)
        ↓
   ModelProvider → CloudAPIClassifier.classify(path) / .classifyBytes(name, bytes)
        ↓ HTTP POST multipart (audio) [+ Authorization: Bearer <apiKey> if set] → {serverUrl}/classify
   server/app/server.py (FastAPI) → GenreClassifier.classify(tmp_path)
        ↓ Essentia discogs-effnet embedding → genre_discogs400 分類ヘッド
        ↓ Electronic---* サブセットに絞り込み、上位5件を返却
   {"primary_genre": ..., "confidences": {...}} (JSON)
        ↓
   GenreClassification（結果データモデル） → ClassificationResults ウィジェットで表示
```

旧仕様で「未配線」と指摘されていた問題（`classifyAudioFromBytes` がバイト列を分類ロジックに渡さず破棄していた件）は**解消済み**: `CloudAPIClassifier.classifyBytes()` が `http.MultipartFile.fromBytes` でバイト列をそのままサーバーへ送信している（`lib/services/cloud_api_classifier.dart`）。

Cloud Run等TLS終端環境向けに、`ModelProvider._normalizeServerUrl()` はLAN内（`localhost`/`127.0.0.1`/`10.0.0.0/8`/`172.16.0.0/12`/`192.168.0.0/16`）以外のホストへ `http://` が指定された場合、自動的に `https://` へ補正する。これはmultipartアップロードがHTTPリダイレクト（`http://` → `https://`）を追従できず `Server returned 302` エラーになる問題（コミット `45dde98`）への対処。`CloudAPIClassifier` の分類リクエストのタイムアウトは60秒（`_classifyTimeout`）で、Cloud Runのコールドスタート（`min-instances=0` からのモデルロード待ち）を待てるよう長めに設定されている（ヘルスチェック自体のタイムアウトは5秒、`_healthCheckTimeout`）。

---

## 5. データモデル

### `GenreClassification`（`lib/models/genre_classification.dart`）

| フィールド | 型 | 説明 |
|---|---|---|
| `primaryGenre` | `String` | 最有力ジャンル |
| `genreConfidences` | `Map<String, double>` | 各ジャンルの確信度 |
| `timestamp` | `DateTime` | 推定実施時刻 |
| `audioFilePath` | `String` | 対象音声ファイルのパス/名前 |

派生プロパティ: `primaryConfidence`（最有力ジャンルの確信度）、`sortedGenres`（確信度降順ソート）。`toJson`/`fromJson` によるシリアライズに対応。（変更なし）

---

## 6. 分類器（Classifier）の詳細

### 6.1 `CloudAPIClassifier`（`lib/services/cloud_api_classifier.dart`、唯一の実装）

- モデル名: "Music Genre Classifier Server" / バージョン "1.0.0"
- `classify(audioPath)`: ファイルパスからmultipartアップロード
- `classifyBytes(fileName, bytes)`: バイト列から直接multipartアップロード（Web用）
- `checkHealth()`: `GET {baseUrl}/health` を5秒タイムアウトで叩き、200なら`true`を返す（例外・タイムアウト時は`false`）。`ConnectionStatusIndicator`の表示元。
- `POST {apiEndpoint}` へリクエストし、`apiKey` が空でなければ `Authorization: Bearer <apiKey>` ヘッダーを付与する。`ModelProvider` は `ServerSettingsSheet` で入力・保存されたAPIキーを `CloudAPIClassifier` の初期化・再生成時に渡すようになっており（`updateApiKey()`）、以前あった「常に未認証でリクエストされる」という問題は解消済み。
- レスポンスが200以外、または通信自体に失敗した場合は `ClassificationException` を送出。300〜399（リダイレクト）はスキーム不一致（`http` → `https`）を疑うヒントメッセージ付きで、タイムアウト時（60秒、`_classifyTimeout`）は専用メッセージで通知する。
- `ModelProvider`（`lib/providers/model_provider.dart`）が `apiEndpoint: '$_serverUrl/classify'`、`apiKey: _apiKey` で初期化・再生成する。サーバーURL・APIキーはいずれも `ServerSettingsSheet` から変更可能で、変更のたびに `CloudAPIClassifier` が再インスタンス化され、接続状態の再チェックも走る。

### 6.2 `server/app/genre_classifier.py`（推論本体、Essentia）

- Essentia (`essentia-tensorflow`) の事前学習済みモデルを2段構成で利用:
  - `discogs-effnet`: 1280次元の音楽埋め込みを抽出するTensorFlowベースのfeature extractor
  - `genre_discogs400`: その埋め込みを入力に、Discogsの実タクソノミー400クラスで学習済みの分類ヘッド
- `GenreClassifier.classify(path, top_k=5)` が `genre_discogs400` の400クラスのうち `Electronic---*` プレフィックスを持つクラス（25クラス）のみに絞り込み、プレフィックスを除去した上で上位5件を `{"primary_genre": str, "confidences": {label: float, ...}}` 形式で返す（`CloudAPIClassifier` が期待するレスポンス形式と一致）。
- 追加学習は行っていない（事前学習済みモデルをそのまま利用）。CLAUDE.mdの方針上、独自ラベルでの追加学習を行う場合はこの1280次元embedding上にPyTorchの分類ヘッドを学習させる想定（`server/README.md` に「次の一手（未実装）」として明記）。
- Essentia/`essentia-tensorflow` はWindows向けpip配布が無いため、**WSL2 (Ubuntu) 上でのみ動作**する。

### 6.3 `server/app/server.py`（FastAPIサーバー）

- `GenreClassifier` をFastAPIで公開する薄いHTTPラッパー。エンドポイント:
  - `GET /health` → `{"status": "ok", "model_loaded": bool}`
  - `POST /classify`（multipart、フィールド名 `audio`）→ `GenreClassifier.classify()` の結果をそのままJSONで返す
- `API_TOKEN` 環境変数が設定されていればBearerトークン認証を要求し、未設定（デフォルト）なら認証なしで受け付ける。信頼できるLAN内での利用を想定した最小構成（`server_windows.py` も同様に `API_TOKEN` によるBearer認証チェックを行う）。
- 起動コマンドは実行環境によって2通りある:
  - WSL2内の開発時: `uvicorn server:app --host 0.0.0.0 --port 8000`（`.venv-wsl/bin/uvicorn` 経由、`0.0.0.0` バインドによりLAN内のスマホ実機から接続可能。ただしWSL2のネットワーキングモードによっては別途ミラーモード設定やポートフォワードが必要。手順は `server/README.md` に記載）。
  - コンテナ実行時（Docker/Cloud Run）: `python server.py`（`server.py` の `if __name__ == "__main__":` ブロック）。`PORT` 環境変数（Cloud Runが注入、未設定時はデフォルト8000）を読み取って `uvicorn.run()` を呼び出す。同一の `server.py` がローカルWSL開発用のuvicorn CLI起動とコンテナ用エントリポイントの両方を兼ねる設計（コミット `6931a1c`）。

### 6.4 CLAP zero-shotアプローチ（見送り・削除済み）

- `laion/larger_clap_music`（PyTorch、HuggingFace `transformers`）を用いたzero-shot分類を試みたが、音声embeddingがジャンル間でコサイン類似度0.96〜0.99に潰れてしまい、近縁なEDMサブジャンルを判別する解像度が不足すると判断され不採用となった（zero-shot精度は約10%、7クラス中ランダムは14%）。
- このアプローチのコード（`ml/embeddings.py`、`ml/zero_shot_eval.py`、`ml/prompts.json`、対応する `ml/requirements.txt` の `torch`/`transformers`/`librosa` 等の依存）は**コミット `c61827d`（"Remove unused CLAP zero-shot experiment code"）で削除済み**。`ml/` ディレクトリ自体もリポジトリに存在しない。現在実際に使われているのは6.2節のEssentiaベースの経路のみで、CLAP関連コードとの同居状態は解消されている。

### 6.5 `server/eval/genre_classifier_eval.py`（評価スクリプト）

- `server/eval/reference_audio/<フォルダ名>/`（gitignore対象、手元の検証用音源）を読み込み、フォルダ名をDiscogsの実ラベルにマッピングして `GenreClassifier` の精度を測定する。
- 現時点の手元検証（20曲・7フォルダ、うちDiscogs実ラベルを持つ12曲で採点）: **top-1精度 41.7%（5/12）、top-3精度 83.3%（10/12）**。詳細は `server/README.md` を参照。

### 6.6 モデル切り替え

旧仕様にあった「オンデバイス/クラウド」のモデル切り替え（`ModelProvider.availableModels`、`ModelSelector` ボトムシート）は**削除**された。現在切り替えられるのは接続先サーバーのURLのみ（`ServerSettingsSheet`）。

---

## 7. ジャンル一覧

旧仕様にあった、Dartコード内にハードコーディングされた23ジャンル/12ジャンルのリストは**削除**された。ジャンルはすべてサーバー側（`server/app/genre_classifier.py`）の `genre_discogs400` モデルが動的に返す値に依存し、Flutter側にはジャンル名の定義・ハードコーディングは一切存在しない。

サーバー側で返され得るジャンルは、Discogsタクソノミーの `Electronic---*` サブセット（25クラス）のうち、推論結果の上位5件（`top_k=5` がデフォルト）。具体的なクラス名一覧は `genre_discogs400-discogs-effnet-1.json`（Essentiaが配布するラベルファイル、リポジトリには含まれない）に依存する。

---

## 8. 画面仕様（`HomeScreen`）

1. 起動時（`initState` → `postFrameCallback`）に `ModelProvider.initializeModel()` を実行し「Initializing model...」を表示。`shared_preferences` から保存済みサーバーURL・APIキー（無ければデフォルト値/空文字）を読み込み、`CloudAPIClassifier` を生成した後、15秒間隔のヘルスチェック（`GET /health`）を開始する（`_startHealthChecks()`）。旧仕様と異なり、初期化の完了直後から外部通信（ヘルスチェック）が発生する。
2. 初期化完了後、Card内に「Inference Server」ラベル + `ConnectionStatusIndicator`（接続状態チップ、タップで即時再チェック）+ 現在の推論サーバーURL（`modelProvider.serverUrl`）を表示（旧仕様の「モデル名・対応ジャンル数」表示は廃止）。
3. Web以外のプラットフォームでは、ファイル選択ボタンの上に「Record & Classify Genre」マイクボタンを表示する。タップすると `AudioRecorder.hasPermission()` で権限を確認し、拒否された場合は赤SnackBar「Microphone permission is required to record audio.」を表示して処理を中断する。許可済みの場合は一時ディレクトリに `.m4a`（AAC-LC）で録音を開始し、ボタンのアイコン・ラベルが録音中表示（赤い録音アイコン + 「Listening... Ns (tap to stop)」、1秒ごとにカウントダウン更新）に切り替わる。10秒経過、またはボタンの再タップのいずれかで録音を停止し、録音ファイルをそのまま渡して自動的に `_classifyAudio()` を呼び出す（ファイル選択とは別に「Classify Genre」ボタンを押す必要はない）。分類中（`modelProvider.isClassifying`）はこのボタンも無効化される。録音の開始・停止いずれの例外もSnackBar（赤）で表示。
4. 「Select Audio File」ボタン → `FilePicker`（`FileType.audio`, 単一選択, Webのみ `withData:true`）でファイル選択。
5. ファイル選択後、ファイル情報Card + 「Classify Genre」ボタンを表示（分類中は無効化）。
6. エラー発生時は赤色Card + SnackBarで表示（`ModelProvider.error` 経由、`clearError()` で解除可）。
7. 分類成功時は緑SnackBar + `ClassificationResults` ウィジェットで結果表示。
8. AppBarの設定アイコン → `ServerSettingsSheet` ボトムシートを開き、推論サーバーのURLとAPIキーをテキスト入力で変更・保存（`ModelProvider.updateServerUrl()` / `updateApiKey()`）。APIキー欄は既定で `obscureText`（伏字）表示だが、「API Keyを表示する」チェックボックスで平文表示に切り替えられる。旧仕様にあった「オンデバイス/クラウド」の選択UIは存在しない。

### 結果表示（`ClassificationResults`）

- 「Primary Genre」を強調表示（名称＋確信度%）
- 「Top Predictions」として上位5ジャンルを `LinearProgressIndicator` 付きで表示
  - 確信度 > 0.7 → 緑、> 0.4 → オレンジ、それ未満 → 赤
- 解析時刻（HH:mm:ss）をフッター表示
（変更なし）

### 未使用ウィジェット

- `AudioPlayerWidget`（`just_audio` を用いた再生UI一式）は実装済みですが、`HomeScreen` からは**どこからも呼び出されていません**（デッドコード、旧仕様から変更なし）。

---

## 9. アセット・モデルファイルの状態

- 旧仕様にあった `assets/models/music_genre_model.tflite`（プレースホルダーファイル）は**リポジトリから削除**された。`pubspec.yaml` に `assets:` 宣言自体が存在せず、`assets/sample_audio/` の不整合（宣言のみで実体なし）も解消済み。
- 推論に使うモデルファイル一式（`discogs-effnet-bs64-1.pb`, `genre_discogs400-discogs-effnet-1.pb` 等）はリポジトリにコミットされておらず、`server/README.md` の手順に従いEssentiaの配布元から個別ダウンロードして `server/app/essentia_models/`（gitignore対象）に配置する運用。Dockerデプロイ（`server/app/Dockerfile`）でも同じダウンロード元からビルド時（`docker build`実行時）に取得しており、ローカルの`essentia_models/`をイメージにCOPYする形は取っていない。
- 評価用の参照音源 `server/eval/reference_audio/` も同様にgitignore対象で、リポジトリには含まれない。

---

## 10. プラットフォーム別設定

### Android

- `applicationId` / `namespace`: `com.example.music_genre_classifier`（テンプレートのまま、未変更。`build.gradle.kts` にTODOコメントあり）
- 宣言パーミッション: `android/app/src/main/AndroidManifest.xml`（リリースビルドに含まれる本体マニフェスト）にはマイク録音機能（コミット`81fa771`）に伴い追加された `android.permission.RECORD_AUDIO` のみが宣言されている。`android.permission.INTERNET` は本体マニフェストには存在せず、Flutterツールが生成する `src/debug/` / `src/profile/` マニフェスト（開発用、コメントに"required for development"と明記）にのみ含まれる。ストレージ権限は引き続き宣言なし。
- `AndroidManifest.xml` の `<application>` に `android:usesCleartextTraffic="true"` を追加。推論サーバー（`server/app/server.py`）がLAN上で平文HTTP（TLSなし）で動作するための設定（Cloud Run利用時はHTTPSのため本来不要だが、LAN構成との両対応のため残されている）。
- リリースビルドの署名設定は**引き続きデバッグ署名のまま**（`build.gradle.kts` にTODOコメントあり、未対応）
- AGP 8.11.1 / Kotlin 2.2.20 / Java・Kotlin互換性 17（変更なし）

### iOS

- `CFBundleDisplayName`: "Music Genre Classifier"（変更なし）
- `Info.plist` に `NSAppTransportSecurity` / `NSAllowsLocalNetworking` (true) を追加。ローカルネットワーク上の平文HTTPサーバーへの接続を許可するための設定（Androidの `usesCleartextTraffic` と同じ目的）。
- マイク録音機能（コミット`81fa771`）に伴い、マイク使用許諾キー `NSMicrophoneUsageDescription`（値: "Record a short audio clip to classify its music genre."）が追加された。

### Web

- `web/index.html` / `manifest.json` のタイトル・説明はFlutterデフォルトのまま未変更
- PWAテーマカラーはFlutter既定の `#0175C2`
（変更なし）

---

## 11. テスト

- `test/widget_test.dart`: アプリ起動時に "Music Genre Classifier" と "Select Audio File" の文字列が表示されることを確認するスモークテスト1件のみ（変更なし）。
- `ModelProvider`・`CloudAPIClassifier`・`GenreClassification` の単体テスト、統合テスト、ゴールデンテストは存在しない。
- Python側（`server/`）にも自動テストは存在せず、`genre_classifier_eval.py` による手動の精度検証のみ。

---

## 12. 既知の課題・未実装事項（コード調査から判明）

1. **LAN(WSL2)構成での推論サーバー起動が手動かつ環境依存**: Essentiaが動作するのはWSL2 (Ubuntu) 上またはそれと同等のLinuxコンテナ上のみで、自宅PC上でLAN公開する運用の場合、ユーザーはPC側でサーバーを手動起動し、スマホ実機からアクセスできるようWSLのネットワーキングモード設定やポートフォワードを行う必要がある（`server/README.md` 参照）。Cloud Runへのデプロイ（コミット`6931a1c`以降）を使えばこの手動起動・ネットワーク設定の手間は避けられるが、代わりにコールドスタート（`min-instances=0` からのインスタンス起動+モデルロード待ち、初回リクエストで数十秒かかりうる）が発生する。
2. **認証はオプトイン、既定では無効**: `CloudAPIClassifier`・`ModelProvider`・`ServerSettingsSheet` によりAPIキー送信は実際に配線されているが（コミット`6931a1c`）、サーバー側で `API_TOKEN` 環境変数を明示的に設定しない限り `server/app/server.py`（および`server_windows.py`）は認証なしでリクエストを受け付ける（デフォルトは未設定）。信頼できるLAN内での利用なら支障はないが、Cloud Run等で外部公開する際に `API_TOKEN` の設定を忘れると誰でも呼び出せてしまう点は変わっていない。
3. **ジャンルラベルがサーバーのモデルに完全依存**: Flutter側にジャンル名の定義がないため、Essentia側のモデルやラベルファイルを変更すると表示内容が追随する一方、独自ジャンル区分（例: Afro Techno）はDiscogsタクソノミーに存在せず表現できない（`server/README.md` 参照）。
4. **`AudioPlayerWidget` が未使用**: 実装済みだが画面から呼び出されていない（旧仕様から変更なし）。
5. **マイク録音機能はWebでは使えない**: `record` パッケージによる録音ボタン（コミット`81fa771`）は `kIsWeb` 分岐で非Webプラットフォーム限定になっており、Web版は引き続きファイルピッカー経由の音声入力のみ。
6. **未リブランド**: アプリID（`com.example.music_genre_classifier`）、Web/Androidのタイトル等がFlutterテンプレートの初期値のまま（`README.md`自体は既に書き換え済みのためこの項目からは除く。詳細は1章・2章参照）。
7. **Androidリリース署名が未設定**: デバッグ署名でリリースビルドされる状態（TODOコメントあり、変更なし）。
8. **精度が実用段階に未達**: `genre_classifier_eval.py` による手元検証でtop-1精度41.7%（追加学習なしの事前学習済みモデルをそのまま使用した場合の数値）。README上でも、精度向上には独自ラベルでの追加学習（PyTorch分類ヘッド）が「次の一手（未実装）」として位置付けられている。
9. **Cloud Runデプロイの同時実行数が1インスタンスに制限されている**: `/classify` は同期的なCPUバウンド推論をイベントループ上で直接実行するため、`server/README.md` の推奨デプロイコマンド（コミット`cc3f730`）は `--max-instances 1` を指定している。個人利用には十分だが、複数ユーザーが同時にリクエストすると後続は待たされる（コスト面の安全装置という側面も兼ねる）。

---

## 13. Git履歴との対応

| コミット | 対応する実装 |
|---|---|
| `217340d` Initial implementation | Flutterプロジェクトの初期構築 |
| `07ec94a` Add Flutter web configuration | Web向け設定・analysis_options追加 |
| `3fba0a3` Add remaining Flutter platform files | Android/iOSプラットフォームファイル一式 |
| `4996cc1` Fix Flutter web file picker error | `home_screen.dart` の `withData: kIsWeb` / バイト列分岐の追加 |
| `a77c191` Implement TensorFlow Lite for mobile with web fallback | `platform_classifier_factory*.dart` の条件付きエクスポート機構、`TensorFlowLiteClassifier`/`WebClassifier` の分離（後に `4afa4f1` で削除） |
| `a725e12` Update pubspec.lock for TensorFlow Lite dependencies | `tflite_flutter` 等のロックファイル更新（後に `4afa4f1` で `tflite_flutter` は削除） |
| `e9c6ada` Adapt new flutter format | Gradle Kotlin DSL移行・Web bootstrap形式への追従 |
| `4afa4f1` Replace on-device TFLite classifier with server-based ML pipeline | オンデバイスTFLite関連コード（`TensorFlowLiteClassifier`/`WebClassifier`/`MusicClassifier`/`platform_classifier_factory*`/`ModelSelector`/プレースホルダーtfliteアセット）の削除。`ml/` 配下にPyTorch/TensorFlow(Essentia)ベースの学習・推論スクリプト群とFastAPIサーバーを新規追加。`CloudAPIClassifier`・`ModelProvider`・`HomeScreen` をサーバーURL設定方式に全面改修し、`ServerSettingsSheet` を新設。Android/iOSにローカルネットワーク平文HTTP許可設定を追加。 |
| `e092fbc`（`46da6b3` でマージ） Update SPEC.md to reflect server-based ML pipeline | `4afa4f1` の変更を反映したSPEC.mdの初回更新（本ドキュメントの前バージョン）。 |
| `2ce7577` Classify genre using servers on WSL and windows | Windows側の中継サーバー（`server_windows.py`）+ WSL側の常駐推論プロセス（`watcher.py`）によるLAN公開の二段構成を追加。`ConnectionStatusIndicator` ウィジェットと `ModelProvider` の接続状態監視（ヘルスチェック）を新設。 |
| `c61827d` Remove unused CLAP zero-shot experiment code | 不採用と判断されていたCLAP関連コード（`ml/embeddings.py`・`ml/zero_shot_eval.py`・`ml/prompts.json`・対応する依存定義）を削除。 |
| `81fa771`（`314e10f` でマージ） Add microphone recording flow for genre classification | `record` パッケージによるマイク録音（10秒間・自動分類）を `HomeScreen` に追加。Android/iOSにマイク権限設定（`RECORD_AUDIO` / `NSMicrophoneUsageDescription`）を追加。 |
| `b89a836` Restructure ml/ into server/app/ + server/eval/ | `ml/` を本番デプロイ対象の `server/app/` と評価用の `server/eval/` に再編（機械的なパスリネーム、本ドキュメントは現在このパス構成で記述されている）。 |
| `6931a1c` Add Cloud Run deployment for the inference server | `server.py` をDocker/Cloud Runエントリポイント化（`PORT` 環境変数対応）し、`Dockerfile` / `.dockerignore` / `.gcloudignore` を追加。それまで未配線だった `CloudAPIClassifier` のAPIキー機能を `ModelProvider` / `ServerSettingsSheet` 経由で実際に配線し、Cloud Runのコールドスタートに対応するよう分類タイムアウトを延長。 |
| `7046245` Fix Cloud Build deploy failure、`cc3f730` Recommend --max-instances 1 | Cloud Runデプロイ手順の修正（COPY構文・`.gcloudignore`欠落の修正）と、コスト安全のための `--max-instances 1` 推奨設定の追記（`server/README.md`）。 |
| `45dde98` Fix 302 error on Cloud Run classify calls, add API key visibility toggle | `ModelProvider._normalizeServerUrl()` でLAN外ホストの `http://` を `https://` へ自動補正し、multipartアップロードがHTTPリダイレクトを追従できず失敗する問題を修正。`ServerSettingsSheet` にAPIキー表示切り替えチェックボックスを追加。 |
| `abb55e8` Update README.md | `README.md` をFlutterテンプレートから実プロジェクト説明（アーキテクチャ概要・セットアップ手順・既知の制限）へ全面改訂。 |
| `e72aa32` Stop tracking .claude/settings.json | `.claude/settings.json`（個人環境向け設定）を `.gitignore` に追加し追跡対象から除外。 |
| `1118a67` Update README and add LICENSE（HEAD） | README.mdにライセンス節（AGPLv3・Essentiaモデル重みのCC BY-NC-ND 4.0ライセンスと商用利用への影響）を追記し、AGPLv3の `LICENSE` ファイルを新規追加。 |

`4afa4f1` により、本ドキュメント（`SPEC.md`）自体も初めてリポジトリに追加された。
