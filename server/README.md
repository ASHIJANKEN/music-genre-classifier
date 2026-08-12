# server — EDM subgenre classification 推論サーバー

Flutterアプリから切り離された、独立したPythonプロジェクト。目標は
**Hard Techno / Minimal Techno / Tech House のような近縁なEDMサブジャンルを、
学習用データセットを本格的に集める前に、事前学習済みモデルだけでどこまで
判別できるか**を確認すること。

**Essentia (discogs-effnet + genre_discogs400) を使う方針に決定**した。

## ディレクトリ構成

```
server/
├── app/                  # 本番デプロイ対象（Dockerビルドコンテキスト）
│   ├── server.py             # FastAPIサーバー（WSL直接公開、Docker/Cloud Runの起動経路）
│   ├── server_windows.py     # Windows側の中継サーバー（推奨のLAN公開方法、後述）
│   ├── watcher.py            # WSL側の常駐推論プロセス（server_windows.pyと対）
│   ├── genre_classifier.py   # 推論本体（Essentia discogs-effnet + genre_discogs400）
│   ├── requirements.txt      # 依存関係の単一の真実源（WSL開発・Dockerビルド共通）
│   ├── Dockerfile / .dockerignore
│   ├── essentia_models/      # gitignore対象、ビルド/セットアップ時にダウンロード
│   └── watch/                # gitignore対象、server_windows.py⇔watcher.pyの一時ファイル置き場
└── eval/                 # 精度評価用（本番イメージには含まれない）
    ├── genre_classifier_eval.py
    └── reference_audio/      # gitignore対象、手元の検証用音源
```

`app/`はEssentia推論・PyTorch追加学習を問わずサーバーとしてデプロイされるコード一式、
`eval/`は`GenreClassifier`（`app/genre_classifier.py`）を使った精度検証用の開発ツール。
Dockerビルドコンテキストは`app/`に限定しているため、`eval/`側の参照音源等がイメージに
含まれることはない。

## 実行環境について（どのターミナルを使うか）

このプロジェクトはWindows機の上でWSL2とWindowsネイティブの2つの実行環境を
使い分ける。以下、各コマンドブロックには使用するターミナルを明記しているが、
基本方針は次の通り:

| 操作 | 使うターミナル | 理由 |
| --- | --- | --- |
| Essentia/TensorFlow関連全般（`.venv-wsl`、`watcher.py`、`server.py`直接起動、Docker操作、gcloud CLI、Cloud Runスモークテスト用curlなど） | **WSL2 (Ubuntu) の bash** | `essentia-tensorflow`にWindows向けpip配布が無いため |
| Windows側の中継サーバー（`server_windows.py`、Windows側`.venv`） | **Windows PowerShell** | LAN向けにポートをbindするネイティブプロセスとして設計しているため |
| ファイアウォール/ネットワークプロファイル設定（`New-NetFirewallRule`、`netsh`、`Set-NetConnectionProfile`など） | **Windows PowerShell（管理者権限）** | Windows側の設定コマンドのため |

PowerShellで動くと明記していないコマンド（`curl -F`によるmultipart
アップロードなど）をPowerShellで実行すると、`curl`がWindowsの
`Invoke-WebRequest`エイリアスに化けていたり引数解釈が違ったりして
動かないことがある。迷ったら**WSLのbashで実行する**のが安全。

## 採用: Essentia discogs-effnet + genre_discogs400（Linux/WSL専用）

[Essentia](https://essentia.upf.edu/) の `discogs-effnet`（1280次元の音楽埋め込み）
と、それを学習データに使った `genre_discogs400`（Discogsの実タクソノミー400クラスで
学習済みの分類ヘッド）を使う。400クラスには
`Electronic---Techno` / `Hard Techno` / `Minimal Techno` / `Tech House` /
`Trance` など、EDMサブジャンルが実際に含まれている（`Electronic---*` だけで25クラス）。

**Essentia / `essentia-tensorflow` はWindows向けのpip配布が無い**（ソースも無し）ため、
このリポジトリではWSL2 (Ubuntu) 上でのみ動作する。CLAUDE.mdの「学習にはPyTorchを使う」
方針は、事前学習済みモデルを特徴量抽出器として使う範囲でTensorFlowベースの実装
（Essentia）も許可する形に更新済み。分類器ヘッド自体を新たに学習する場合は
PyTorch側で行う。

### セットアップ（WSL2 / Ubuntu のbashターミナルで実行）

```bash
# PowerShellではなく、WSLのシェル（例: ターミナルで`wsl`と打って入る）で実行する
cd /mnt/c/Users/<you>/Desktop/music-genre-classifier/server/app
python3 -m venv .venv-wsl
.venv-wsl/bin/pip install --upgrade pip
.venv-wsl/bin/pip install -r requirements.txt

mkdir -p essentia_models && cd essentia_models
curl -sSL -o discogs-effnet-bs64-1.pb \
  https://essentia.upf.edu/models/feature-extractors/discogs-effnet/discogs-effnet-bs64-1.pb
curl -sSL -o discogs-effnet-bs64-1.json \
  https://essentia.upf.edu/models/feature-extractors/discogs-effnet/discogs-effnet-bs64-1.json
curl -sSL -o genre_discogs400-discogs-effnet-1.pb \
  https://essentia.upf.edu/models/classification-heads/genre_discogs400/genre_discogs400-discogs-effnet-1.pb
curl -sSL -o genre_discogs400-discogs-effnet-1.json \
  https://essentia.upf.edu/models/classification-heads/genre_discogs400/genre_discogs400-discogs-effnet-1.json
```

`essentia_models/` と `.venv-wsl/` はgitignore対象（モデルは約20MB、著作権のある
音声ではないためコミットしても実害はないが、再ダウンロードで揃うため含めない）。

### 使い方（精度評価）

評価スクリプト（`server/eval/genre_classifier_eval.py`）はEssentia推論本体
（`server/app/genre_classifier.py`）に依存するため、専用venvは作らず`app/`の
venvを共用する。WSLのbashターミナルで実行する:

```bash
cd server
TF_CPP_MIN_LOG_LEVEL=3 CUDA_VISIBLE_DEVICES=-1 app/.venv-wsl/bin/python eval/genre_classifier_eval.py
```

`genre_classifier.py` の `GenreClassifier.classify(path)` が
`{"primary_genre": str, "confidences": {label: float, ...}}` を返す
（`CloudAPIClassifier` が期待する形式と同じ）。`genre_discogs400` の400クラスのうち
`Electronic---*`（25クラス）だけに絞り込み、プレフィックスを外して返している。
`TF_CPP_MIN_LOG_LEVEL=3 CUDA_VISIBLE_DEVICES=-1` はTensorFlowの大量ログとGPU探索の
警告を抑制するため（GTX 970はWSL経由では認識されるがCUDAランタイムが無くCPU実行になる）。

`genre_classifier_eval.py` は `reference_audio/<フォルダ名>/` を、
スクリプト内 `FOLDER_TO_LABEL` でDiscogsの実ラベルにマッピングして精度を測る
（`big_room` / `electro_swing` / `kawaii_future_base` のようにDiscogsタクソノミーに
存在しないジャンルは、正解ラベル無しの参考出力のみ）。

### 現時点の結果（手持ちの20曲、7フォルダで検証）

- 埋め込み同士のコサイン類似度に明確な構造がある（近縁ジャンル同士は高い、
  無関係なジャンル同士は低い）→ 後段の分類器が学習しやすい特徴量になっている。
- `genre_discogs400` をそのまま（追加学習なしで）使った場合:
  **top-1 精度 41.7%（5/12）、top-3 精度 83.3%（10/12）**
  （Discogsに実在するラベルを持つ techno/trance/tech_house/electro_house の
  12曲のみで採点。trance は5/5全問正解、外した曲もTech Trance⇔TechnoのようにDiscogs上
  隣接するジャンルへの取り違えで、無関係な誤爆ではない）
- `Electronic---Afro Techno` に相当するクラスはDiscogsの400クラスに**存在しない**
  （Afro系は Funk/Soul・Jazz・Latin の Afrobeat/Afro-Cuban 系のみ）。この粒度が
  必要な場合は自前の学習データが必須になる。

### 次の一手（未実装）

上位性能が欲しい場合、`GenreClassifier.embed()` が返す1280次元embeddingの上に、
自分のラベル定義（Afro Techno等の独自区分を含む）でPyTorchの小さな分類ヘッドを
学習させる。埋め込みの分離が既に良好なため、大きなデータセットは不要な見込み。

## サーバーとして起動する（Flutterアプリから利用）

Flutter側の `CloudAPIClassifier`（`lib/services/cloud_api_classifier.dart`）が
叩く `POST /classify`（multipart、フィールド名 `audio`）と `GET /health` を
公開する。レスポンスは `{"primary_genre": str, "confidences": {label: float, ...}}`。

### 採用: Windows側で中継サーバー + WSL側でwatcher（推奨）

`server.py`（WSL上で直接LAN公開）は、WSL2のNAT/ミラーネットワーキングの設定に
加えて、Windowsのネットワークプロファイル（Public/Private）がPublicだと
Windows Defender ファイアウォールが受信接続を素通しでブロックしてしまい、
`localhost`では繋がるのにLAN内の他端末からは繋がらない、という詰まりやすい
落とし穴があった。

これを避けるため、LANからの接続を受けるHTTPサーバー自体はWSLではなく
**Windows上でネイティブに**動かし（`server_windows.py`）、Essentia本体の推論だけ
WSL側の常駐プロセス（`watcher.py`）に投げる二段構成にしている。

```mermaid
sequenceDiagram
    participant Phone as スマホ<br/>(Flutterアプリ)
    participant Win as server_windows.py<br/>(Windows, 0.0.0.0:8000)
    participant Watch as app/watch/<br/>(共有ディレクトリ)
    participant WSL as watcher.py<br/>(WSL, ポーリング)

    Phone->>Win: POST /classify（音声ファイル）
    Win->>Watch: incoming/*.tmp へ書き込み→リネーム
    loop ポーリング
        WSL->>Watch: incoming/ を確認
    end
    Watch-->>WSL: 完了ファイルを検知
    WSL->>WSL: GenreClassifier.classify()
    WSL->>Watch: outgoing/<id>.json へ結果を書き込み
    loop ポーリング
        Win->>Watch: outgoing/<id>.json を確認
    end
    Watch-->>Win: 結果ファイルを読み取り
    Win-->>Phone: レスポンス返却
```

`app/watch/`はやり取り用の一時ディレクトリ（gitignore対象）で、`incoming/`に
書き込まれるファイルは一時ファイル名(`*.tmp`)へ書いてからリネームすることで
watcher側が書きかけの状態を拾わないようにしている。`watcher.py`は起動後
`app/watch/heartbeat`を定期更新しており、`server_windows.py`の`/health`は
これが5秒以内に更新されているかで`model_loaded`（＝watcherが生きているか）を
返す。

Windowsネイティブなプロセスがポートをbindするため、初回起動時に
Windows Defender ファイアウォールの標準的な「アプリの機能をブロックしました」
確認ダイアログが出る。ここで「プライベートネットワーク」（必要なら
「パブリックネットワーク」も）にチェックを入れて許可すれば、WSL2の
ミラーネットワーキングやポートフォワード設定なしにLAN内のスマホから
届くようになる。ダイアログが出ない/誤って拒否した場合は、PowerShell（管理者）で
`New-NetFirewallRule -DisplayName "Music Genre Classifier" -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow`
を実行するか、`Get-NetConnectionProfile`で対象アダプタがPublicになっていないか
確認する（自宅ルーター配下なら`Set-NetConnectionProfile -InterfaceAlias "<アダプタ名>" -NetworkCategory Private`）。

セットアップ（`.venv`は既存のWindows側venvを流用。**Windows PowerShell**で実行）:

```powershell
cd server/app
.venv\Scripts\pip install fastapi "uvicorn[standard]" python-multipart
```

起動は2プロセス必要（順不同でも動くが、`watcher.py`が先に上がっていないと
分類リクエストは`/health`チェックで即503を返す）。ターミナルを2つ開き、
片方はWSL、もう片方はWindows PowerShellにする。

WSL側（推論本体、Essentiaが動く。**WSLのbashターミナル**で実行）:
```bash
cd server/app
TF_CPP_MIN_LOG_LEVEL=3 CUDA_VISIBLE_DEVICES=-1 .venv-wsl/bin/python watcher.py
```

Windows側（LAN公開する中継サーバー、別ターミナルで。**Windows PowerShell**で実行）:
```powershell
cd server/app
.venv\Scripts\uvicorn server_windows:app --host 0.0.0.0 --port 8000
```

起動確認は `curl http://localhost:8000/health`（`model_loaded: true`なら
watcherまで生きている）。PCのLAN IPは `ipconfig`（Wi-Fi/EthernetアダプタのIPv4
アドレス）で確認し、Flutterアプリ側は起動時の設定画面（歯車アイコン）に
`http://<PCのIP>:8000/classify` の形で入力する。

認証はデフォルト未設定（`API_TOKEN` 環境変数が空ならAuthorizationヘッダーを
検証しない）。信頼できるLAN内での利用ならこのままでよいが、Cloud Run等
外部公開する場合は`API_TOKEN`を設定し、Flutterアプリ側の設定シート
（`ServerSettingsSheet`）にもAPIキーを入力する（`server_windows.py`側で
検証するので`watcher.py`側には不要）。

### 代替: WSL側で直接公開する `server.py`

WSL2のミラーネットワーキング（`.wslconfig`の`networkingMode=mirrored`）と
Windows側のネットワークプロファイルがPrivateであることの両方が揃っている
環境なら、`server.py`をWSL上で直接LAN公開する一段構成でも動く。
**WSLのbashターミナル**で実行する:

```bash
cd server/app
TF_CPP_MIN_LOG_LEVEL=3 CUDA_VISIBLE_DEVICES=-1 \
  .venv-wsl/bin/uvicorn server:app --host 0.0.0.0 --port 8000 --reload
```

ミラーモードが使えない場合のポートフォワードによるフォールバック。
`netsh`はWindows側のコマンドなので**Windows PowerShell（管理者権限で起動）**
で実行する:
```powershell
$wslIp = (wsl hostname -I).Trim().Split()[0]
netsh interface portproxy add v4tov4 listenaddress=0.0.0.0 listenport=8000 connectaddress=$wslIp connectport=8000
```
WSLのIPは再起動のたびに変わるので、その都度張り直しが必要。

## Cloud Runへのデプロイ

`server.py`はローカルWSL開発とDockerコンテナの両方から同一コードで起動できる
（`uvicorn server:app ...`はWSL開発用、`python server.py`はコンテナ用で
`PORT`環境変数を読む。詳細は`server.py`冒頭のdocstring参照）。この共通設計により
`app/`配下（`Dockerfile`のビルドコンテキスト）をそのままCloud Runにデプロイできる。

Cloud Run上ではLinuxコンテナがEssentiaごと直接動くため、ローカル開発のような
Windows/WSLの二段中継（`server_windows.py` + `watcher.py`）は不要になる。
スマホはCloud RunのURLに直接リクエストする:

```mermaid
sequenceDiagram
    participant Phone as スマホ<br/>(Flutterアプリ)
    participant CR as Cloud Run<br/>(server.py, コンテナ)

    Note over CR: min-instances 0 のため<br/>アイドル時はインスタンス無し
    Phone->>CR: POST https://.../classify<br/>Authorization: Bearer API_TOKEN
    opt コールドスタート（インスタンス0からの起動時のみ）
        CR->>CR: コンテナ起動 + GenreClassifier ロード
    end
    CR->>CR: _check_auth() でAPI_TOKENを検証
    CR->>CR: GenreClassifier.classify(audio)
    CR-->>Phone: {"primary_genre": ..., "confidences": {...}}
```

### 前提

- [gcloud CLI](https://cloud.google.com/sdk/docs/install)（WSL上にインストール、後述）
- Docker（WSL上のDocker Engineで動作確認済み。`docker --version`で確認）
- 課金が有効なGCPプロジェクト

`gcloud run deploy --source .`はソースをCloud Buildへアップロードする際に
`.dockerignore`ではなく`.gcloudignore`を見る（`.dockerignore`はCloud Build内で
`docker build`が走る段階でのみ有効）。`app/.gcloudignore`が無いと`.venv/`や
`.venv-wsl/`が丸ごとアップロードされてしまうため、`app/.gcloudignore`を用意
してある。

WSLへのgcloud CLIインストール。以降のgcloud/docker関連コマンドはすべて
**WSLのbashターミナル**で実行する（gcloud CLIをWSL側にインストールしている
ため、PowerShellにはgcloudが無い）:
```bash
curl https://sdk.cloud.google.com | bash
exec -l $SHELL
gcloud init   # ブラウザでのGoogleアカウント認証が必要
gcloud config set project <プロジェクトID>
```

### ローカルDockerビルド＆スモークテスト

`gcloud run deploy`の前に、必ずローカルでビルド・動作確認する。
**WSLのbashターミナル**で実行する（動作確認済みのDocker EngineがWSL側に
あるため）:

```bash
cd server/app
docker build -t genre-classifier .
docker run --rm -p 8080:8080 -e API_TOKEN=test-token genre-classifier
```

別のWSLターミナルで（**PowerShellではなくWSLのbashを使うこと**。
`curl -F`によるmultipartアップロードをPowerShellの`curl`（`Invoke-WebRequest`
のエイリアス）から実行すると引数の解釈が異なり動かない）:
```bash
curl http://localhost:8080/health
curl -H "Authorization: Bearer test-token" \
  -F "audio=@../eval/reference_audio/techno/<ファイル名>.mp3" \
  http://localhost:8080/classify
```

### デプロイ

**WSLのbashターミナル**（gcloud CLIをセットアップしたのと同じシェル）で
実行する:

```bash
cd server/app
gcloud run deploy genre-classifier \
  --source . \
  --region asia-northeast1 \
  --memory 2Gi --cpu 2 \
  --min-instances 0 \
  --max-instances 1 \
  --timeout 60 \
  --allow-unauthenticated \
  --set-env-vars API_TOKEN=<ランダムな長いトークン>
```

- `--min-instances 0`: 無料枠維持のためスケールtoゼロ（アイドル時課金なし。初回
  リクエストはコールドスタートでモデルロード分遅くなる）。
- `--max-instances 1`: `/classify`は同期・CPUバウンドな処理をイベントループ上で
  直接実行しているため、1インスタンスでも実質1リクエストずつしか処理できず、
  複数インスタンスにしても個人利用ではスループット上のメリットがない。むしろ
  デフォルト値（100）のままだとURLが第三者に叩かれた際の被害上限が青天井に
  なるため、明示的に1へ絞ってコスト面の安全装置にしている。
- `--allow-unauthenticated`: アクセス制御はIAMではなくアプリ層の`API_TOKEN`
  （Bearer）で行うため。
- `--memory` / `--cpu`はTensorFlow推論を見込んだ初期値。デプロイ後にCloud Run
  のメトリクスを見て調整する。

デプロイ完了後に表示されるHTTPS URL（`https://<service>-<hash>-<region>.a.run.app`）
と、上で設定した`API_TOKEN`を、Flutterアプリの設定シート（歯車アイコン）の
「Server URL」「API Key」にそれぞれ入力する。
