# 音楽ジャンル推定アプリ 仕様書

対象リポジトリ: `music-genre-classifier`（Flutterプロジェクト）
調査日: 2026-08-11

---

## 1. 概要

- **アプリ名（内部）**: `music_genre_classifier`
- **表示名**: Music Genre Classifier（iOSの `CFBundleDisplayName` のみ設定。Android・Webは未設定のままテンプレート値）
- **目的**: ユーザーが端末から音楽ファイルを選択すると、機械学習モデル（TensorFlow Lite）またはクラウドAPIによってエレクトロニック系音楽のジャンルを推定し、確信度（confidence）付きで結果を表示するアプリ。
- **対応プラットフォーム**: Android / iOS / Web（Flutter単一コードベース）
- **状態管理**: `provider` パッケージによる単一の `ChangeNotifierProvider`（`ModelProvider`）
- **バージョン**: `1.0.0+1`（`pubspec.yaml`）

> **注記**: `README.md` はFlutterのデフォルトテンプレートのままで、プロジェクト固有の説明は記載されていません。本ドキュメントが実質的な唯一の仕様資料です。

---

## 2. ディレクトリ構成

```
music-genre-classifier/
├── android/                 # Android platform project
├── ios/                     # iOS platform project
├── web/                     # Flutter Web
├── lib/                     # Dartアプリ本体（11ファイル）
│   ├── main.dart
│   ├── models/genre_classification.dart
│   ├── providers/model_provider.dart
│   ├── screens/home_screen.dart
│   ├── services/            # 分類器（Strategy パターン）+ プラットフォーム分岐
│   └── widgets/
├── assets/
│   └── models/music_genre_model.tflite   # ※プレースホルダー（後述）
├── test/
│   └── widget_test.dart     # デフォルトのスモークテスト1件のみ
├── pubspec.yaml / pubspec.lock
└── README.md                # 未編集（Flutterテンプレートのまま）
```

学習用スクリプト・Pythonコード・Notebook・データセット等は**リポジトリ内に一切存在しません**。モデルは外部で学習されたものを組み込む前提の構成ですが、実体は未投入です。

---

## 3. 依存パッケージ（`pubspec.yaml`）

| パッケージ | 用途 | 指定バージョン | ロック済みバージョン |
|---|---|---|---|
| `tflite_flutter` | オンデバイスTFLite推論 | ^0.12.1 | 0.12.1 |
| `file_picker` | 音声ファイル選択（唯一の音声入力手段） | ^11.0.3 | 11.0.3 |
| `just_audio` | 音声再生 | ^0.9.36 | 0.9.46 |
| `provider` | 状態管理 | ^6.1.1 | 6.1.5 |
| `path_provider` | ファイルパス取得 | ^2.1.1 | 2.1.5 |
| `http` | クラウドAPI通信 | ^1.1.0 | 1.5.0 |
| `cupertino_icons` | アイコン | ^1.0.8 | 1.0.8 |
| `flutter_lints`（dev） | Lint | ^4.0.0 | 4.0.0 |

`assets:` 宣言:
```yaml
assets:
  - assets/models/
  - assets/sample_audio/
```
⚠️ `assets/sample_audio/` はpubspec.yamlに宣言されていますが、**実ディレクトリが存在しません**（パッケージング上の不整合）。

マイク録音用パッケージ（`record` 等）や権限管理パッケージ（`permission_handler`）は**含まれていません**。音声入力はファイルピッカー経由のみです。

---

## 4. アーキテクチャ

### 4.1 全体構成

- `main.dart` が `ChangeNotifierProvider<ModelProvider>` でアプリ全体を包み、`HomeScreen` を唯一の画面として表示するシングルスクリーン構成。
- 分類ロジックは `MusicClassifier` 抽象インターフェース（Strategyパターン）を介して3実装に差し替え可能:
  - `TensorFlowLiteClassifier`（オンデバイス、モバイル/デスクトップ用）
  - `WebClassifier`（Web用モック実装）
  - `CloudAPIClassifier`（クラウドAPI呼び出し）
- モバイル/Web間の切り替えは、Dartのコンディショナルエクスポート（`dart.library.io` の有無で分岐）により**コンパイル時**に行われる:

```dart
// lib/services/platform_classifier_factory.dart
export 'platform_classifier_factory_web.dart'
  if (dart.library.io) 'platform_classifier_factory_mobile.dart';
```

- モバイル/デスクトップ → `TensorFlowLiteClassifier()`（`tflite_flutter` を利用）
- Web → `WebClassifier()`（`tflite_flutter`/`dart:io` を一切使わない純Dartのモック）

### 4.2 画面遷移

単一画面（`HomeScreen`）+ ボトムシート（`ModelSelector`、モデル切り替え用）のみ。ルーティングパッケージは未使用。

### 4.3 データフロー

```
[ファイル選択] → HomeScreen._pickAudioFile()
   ├─ Web: FilePicker(withData:true) → バイト列 + ファイル名を保持
   └─ Mobile/Desktop: FilePicker → ファイルパス + ファイル名を保持
        ↓
[ジャンル推定] → HomeScreen._classifyAudio()
   ├─ Web: ModelProvider.classifyAudioFromBytes(name, bytes)
   └─ 他: ModelProvider.classifyAudio(path)
        ↓
   ModelProvider → 選択中の MusicClassifier.classify(...)
        ↓
   GenreClassification（結果データモデル） → ClassificationResults ウィジェットで表示
```

⚠️ `classifyAudioFromBytes` は内部で `classify(fileName)` を呼ぶのみで、**バイト列自体は分類ロジックに渡されていません**（配線が未完成）。

---

## 5. データモデル

### `GenreClassification`（`lib/models/genre_classification.dart`）

| フィールド | 型 | 説明 |
|---|---|---|
| `primaryGenre` | `String` | 最有力ジャンル |
| `genreConfidences` | `Map<String, double>` | 各ジャンルの確信度 |
| `timestamp` | `DateTime` | 推定実施時刻 |
| `audioFilePath` | `String` | 対象音声ファイルのパス/名前 |

派生プロパティ: `primaryConfidence`（最有力ジャンルの確信度）、`sortedGenres`（確信度降順ソート）。`toJson`/`fromJson` によるシリアライズに対応。

---

## 6. 分類器（Classifier）の詳細

### 6.1 共通インターフェース — `MusicClassifier`（`lib/services/music_classifier.dart`）

```
classify(audioPath) / getSupportedGenres() / modelName / modelVersion
/ isOnlineModel / initialize() / dispose()
```
例外型: `ClassificationException`。

### 6.2 `TensorFlowLiteClassifier`（モバイル/デスクトップ用）

- モデル名: "TensorFlow Lite Electronic Music Classifier" / バージョン "1.0.0" / オフライン動作
- `initialize()`: `Interpreter.fromAsset('assets/models/music_genre_model.tflite')` でモデル読込。読込失敗時は例外を握りつぶし、モックにフォールバック。
- 推論時の出力テンソル形状: `[1, 23]`（ジャンル数分）
- **入力特徴量抽出（`_extractAudioFeatures`）は未実装**: 実際には音声を一切デコードせず、`DateTime.now()` ベースの疑似乱数128次元ベクトルを返すダミー実装です（MFCC・メルスペクトログラム等のDSP処理、サンプルレート・窓長の定義は**コード中に存在しません**）。
- Web環境では常に `_mockClassification` を使用。

### 6.3 `WebClassifier`（Web用モック）

- モデル名: "Web Mock Classifier"、オフライン動作扱い
- `tflite_flutter` を一切importしない純Dart実装
- `initialize()` は 500ms 待機するのみ
- `classify()` は 2秒待機後、ファイル名の部分文字列マッチ（`house`→House、`trance`→Trance、`drum`/`bass`→Drum & Bass、`dubstep`→Dubstep、`ambient`→Ambient、それ以外→Techno）でジャンルを決定し、確信度は疑似乱数で生成。

### 6.4 `CloudAPIClassifier`（クラウドAPI、未接続）

- モデル名: "Cloud API Music Classifier" / バージョン "2.0.0" / オンライン動作
- `http.MultipartRequest('POST', apiEndpoint)` でファイルをアップロードし、JSONレスポンス（`confidences` マップ + `primary_genre`）を期待する実装自体は存在。
- ただし `ModelProvider` からは以下のプレースホルダー値でインスタンス化されており、**実際に動作するバックエンドは存在しません**:
  ```dart
  CloudAPIClassifier(
    apiEndpoint: 'https://api.example.com/classify',
    apiKey: 'your-api-key-here',
  )
  ```
- 対応ジャンルは12種類（下記6.5参照、23種の部分集合）。

### 6.5 モデル切り替え（`ModelProvider`）

- `availableModels = ['tensorflow_lite', 'cloud_api']`
- 表示名（`getModelDisplayName`）:
  - `tensorflow_lite` → Web上では「Web Mock Classifier」、それ以外は「TensorFlow Lite (Local)」
  - `cloud_api` → 「Cloud API (Online)」
- UIの `ModelSelector`（ボトムシート）から切り替え可能。

---

## 7. ジャンル一覧

### 7.1 オンデバイス／Web用（23ジャンル、`TensorFlowLiteClassifier` と `WebClassifier` に重複定義）

Techno, House, Trance, Hard Techno, Deep House, Progressive House, Tech House, Minimal Techno, Progressive Trance, Uplifting Trance, Psychedelic Trance, Drum & Bass, Dubstep, Breakbeat, Hardcore, Ambient, Downtempo, Electro, Industrial, Acid House, Acid Techno, Hardstyle, Gabber

### 7.2 クラウドAPI用（12ジャンル、上記の部分集合）

Techno, House, Trance, Drum & Bass, Dubstep, Ambient, Breakbeat, Hardcore, Progressive House, Deep House, Hard Techno, Minimal Techno

> いずれもラベルファイル（labels.txt/json）は存在せず、Dartコード内に文字列リストとして**重複してハードコーディング**されています。

---

## 8. 画面仕様（`HomeScreen`）

1. 起動時（`initState` → `postFrameCallback`）に `ModelProvider.initializeModel()` を実行し「Initializing model...」を表示。
2. 初期化完了後、現在のモデル名と対応ジャンル数をCardで表示。
3. 「Select Audio File」ボタン → `FilePicker`（`FileType.audio`, 単一選択, Webのみ `withData:true`）でファイル選択。
4. ファイル選択後、ファイル情報Card + 「Classify Genre」ボタンを表示（分類中は無効化）。
5. エラー発生時は赤色Card + SnackBarで表示（`ModelProvider.error` 経由、`clearError()` で解除可）。
6. 分類成功時は緑SnackBar + `ClassificationResults` ウィジェットで結果表示。
7. AppBarの設定アイコン → `ModelSelector` ボトムシートを開き、推論モデル（オンデバイス/クラウド）を切り替え。

### 結果表示（`ClassificationResults`）

- 「Primary Genre」を強調表示（名称＋確信度%）
- 「Top Predictions」として上位5ジャンルを `LinearProgressIndicator` 付きで表示
  - 確信度 > 0.7 → 緑、> 0.4 → オレンジ、それ未満 → 赤
- 解析時刻（HH:mm:ss）をフッター表示

### 未使用ウィジェット

- `AudioPlayerWidget`（`just_audio` を用いた再生UI一式）は実装済みですが、`HomeScreen` からは**どこからも呼び出されていません**（デッドコード）。

---

## 9. アセット・モデルファイルの状態

- `assets/models/music_genre_model.tflite` は**12バイトのプレースホルダーテキストファイル**（中身は文字列 `"placeholder\n"` のみ）であり、実際に学習済みのTFLiteモデル（FlatBuffer形式）ではありません。
- そのため `Interpreter.fromAsset()` は実運用上**常に失敗**し、`TensorFlowLiteClassifier` は事実上**常にモック分類（疑似乱数ベース）にフォールバックしている**状態です。
- `assets/sample_audio/` はpubspec.yamlに宣言のみで実体なし。
- Git履歴を確認する限り、これまで一度も実モデルファイルや学習パイプラインがコミットされたことはありません。

---

## 10. プラットフォーム別設定

### Android

- `applicationId` / `namespace`: `com.example.music_genre_classifier`（テンプレートのまま、未変更）
- 宣言パーミッション: `android.permission.INTERNET` のみ（マイク・ストレージ権限は宣言なし）
- リリースビルドの署名設定が**デバッグ署名のまま**（コード中にTODOコメントあり、要対応）
- AGP 8.11.1 / Kotlin 2.2.20 / Java・Kotlin互換性 17

### iOS

- `CFBundleDisplayName`: "Music Genre Classifier"（唯一カスタマイズ済みの箇所）
- マイク使用許諾キー（`NSMicrophoneUsageDescription`）等は**未設定**（録音機能がないため整合的）

### Web

- `web/index.html` / `manifest.json` のタイトル・説明はFlutterデフォルトのまま未変更
- PWAテーマカラーはFlutter既定の `#0175C2`

---

## 11. テスト

- `test/widget_test.dart`: アプリ起動時に "Music Genre Classifier" と "Select Audio File" の文字列が表示されることを確認するスモークテスト1件のみ。
- `ModelProvider`・各Classifier・`GenreClassification` の単体テスト、統合テスト、ゴールデンテストは存在しません。

---

## 12. 既知の課題・未実装事項（コード調査から判明）

1. **実モデル未投入**: `music_genre_model.tflite` はプレースホルダーで、推論は常にモック（疑似乱数）にフォールバックする。
2. **特徴量抽出が未実装**: 音声デコード・MFCC/メルスペクトログラム等のDSP処理が存在せず、疑似乱数128次元ベクトルを入力としている。サンプルレートや窓長などの定数も未定義。
3. **`assets/sample_audio/` の不整合**: pubspec.yamlに宣言されているが実体なし。
4. **クラウドAPI未接続**: エンドポイント・APIキーがプレースホルダー値のままで、実バックエンドが存在しない。
5. **ジャンルラベルの重複定義**: 23ジャンル（オンデバイス/Web用）と12ジャンル（クラウド用）がコード内に別々にハードコーディングされ、一元管理されていない。
6. **`AudioPlayerWidget` が未使用**: 実装済みだが画面から呼び出されていない。
7. **マイク録音機能なし**: 音声入力はファイルピッカー経由のみ。録音用パッケージ・権限も未実装。
8. **バイトデータの配線が不完全**: Web向けに渡される音声バイト列が、分類ロジックまで到達せずファイル名のみ利用される。
9. **未リブランド**: アプリID（`com.example.music_genre_classifier`）、README、Web/iOSタイトル等がFlutterテンプレートの初期値のまま。
10. **Androidリリース署名が未設定**: デバッグ署名でリリースビルドされる状態（TODOコメントあり）。

---

## 13. Git履歴との対応

| コミット | 対応する実装 |
|---|---|
| `217340d` Initial implementation | Flutterプロジェクトの初期構築 |
| `07ec94a` Add Flutter web configuration | Web向け設定・analysis_options追加 |
| `3fba0a3` Add remaining Flutter platform files | Android/iOSプラットフォームファイル一式 |
| `4996cc1` Fix Flutter web file picker error | `home_screen.dart` の `withData: kIsWeb` / バイト列分岐の追加 |
| `a77c191` Implement TensorFlow Lite for mobile with web fallback | `platform_classifier_factory*.dart` の条件付きエクスポート機構、`TensorFlowLiteClassifier`/`WebClassifier` の分離 |
| `a725e12` Update pubspec.lock for TensorFlow Lite dependencies | `tflite_flutter` 等のロックファイル更新 |
| `e9c6ada` Adapt new flutter format（HEAD） | Gradle Kotlin DSL移行・Web bootstrap形式への追従 |

現時点まで、実モデルファイルや学習パイプラインを追加するコミットは一度もありません。
