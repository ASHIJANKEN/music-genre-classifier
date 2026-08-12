# ML scaffold — EDM subgenre classification

Flutterアプリから切り離された、独立したPythonプロジェクト。目標は
**Hard Techno / Minimal Techno / Tech House のような近縁なEDMサブジャンルを、
学習用データセットを本格的に集める前に、事前学習済みモデルだけでどこまで
判別できるか**を確認すること。

2つのアプローチを試した結果、**Essentia (discogs-effnet + genre_discogs400) を
使う方針に決定**した。CLAPは同じ理由で見送っている（詳細は下記）。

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

### セットアップ（WSL2 / Ubuntu）

```bash
# Windows側で完結させたい場合は WSL のシェルに入って実行する
cd /mnt/c/Users/<you>/Desktop/music-genre-classifier/ml
python3 -m venv .venv-wsl
.venv-wsl/bin/pip install --upgrade pip
.venv-wsl/bin/pip install essentia-tensorflow numpy fastapi "uvicorn[standard]" python-multipart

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

### 使い方

```bash
cd ml
TF_CPP_MIN_LOG_LEVEL=3 CUDA_VISIBLE_DEVICES=-1 .venv-wsl/bin/python genre_classifier_eval.py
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
  隣接するジャンルへの取り違えで、CLAPのときのような無関係な誤爆ではない）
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

```
スマホ → server_windows.py（Windows, 0.0.0.0:8000）
              ↓ ml/watch/incoming/ に音声ファイルを書き込み
         watcher.py（WSL, ポーリング）が検知して分類
              ↓ ml/watch/outgoing/<id>.json に結果を書き込み
         server_windows.py が結果ファイルをポーリングして読み取りレスポンス
```

`ml/watch/`はやり取り用の一時ディレクトリ（gitignore対象）で、`incoming/`に
書き込まれるファイルは一時ファイル名(`*.tmp`)へ書いてからリネームすることで
watcher側が書きかけの状態を拾わないようにしている。`watcher.py`は起動後
`ml/watch/heartbeat`を定期更新しており、`server_windows.py`の`/health`は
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

セットアップ（`.venv`はCLAP実験でも使っている既存のWindows側venvを流用）:

```powershell
cd ml
.venv\Scripts\pip install fastapi "uvicorn[standard]" python-multipart
```

起動は2プロセス必要（順不同でも動くが、`watcher.py`が先に上がっていないと
分類リクエストは`/health`チェックで即503を返す）。

WSL側（推論本体、Essentiaが動く）:
```bash
cd ml
TF_CPP_MIN_LOG_LEVEL=3 CUDA_VISIBLE_DEVICES=-1 .venv-wsl/bin/python watcher.py
```

Windows側（LAN公開する中継サーバー、別ターミナルで）:
```powershell
cd ml
.venv\Scripts\uvicorn server_windows:app --host 0.0.0.0 --port 8000
```

起動確認は `curl http://localhost:8000/health`（`model_loaded: true`なら
watcherまで生きている）。PCのLAN IPは `ipconfig`（Wi-Fi/EthernetアダプタのIPv4
アドレス）で確認し、Flutterアプリ側は起動時の設定画面（歯車アイコン）に
`http://<PCのIP>:8000/classify` の形で入力する。

認証は未設定（`API_TOKEN` 環境変数が空ならAuthorizationヘッダーを検証しない）。
信頼できるLAN内での利用を想定した最小構成で、レンタルサーバー等に置く場合は
`API_TOKEN` を設定し、Flutterアプリ側にもAPIキー入力を追加する想定
（`server_windows.py`側で検証するので`watcher.py`側には不要）。

### 代替: WSL側で直接公開する `server.py`

WSL2のミラーネットワーキング（`.wslconfig`の`networkingMode=mirrored`）と
Windows側のネットワークプロファイルがPrivateであることの両方が揃っている
環境なら、`server.py`をWSL上で直接LAN公開する一段構成でも動く。

```bash
cd ml
TF_CPP_MIN_LOG_LEVEL=3 CUDA_VISIBLE_DEVICES=-1 \
  .venv-wsl/bin/uvicorn server:app --host 0.0.0.0 --port 8000
```

ミラーモードが使えない場合のポートフォワードによるフォールバック:
```powershell
$wslIp = (wsl hostname -I).Trim().Split()[0]
netsh interface portproxy add v4tov4 listenaddress=0.0.0.0 listenport=8000 connectaddress=$wslIp connectport=8000
```
WSLのIPは再起動のたびに変わるので、その都度張り直しが必要。

## 見送り: CLAP (`laion/larger_clap_music`)

`embeddings.py` / `zero_shot_eval.py` に実装が残っている（PyTorch、Windows上の
`.venv` でそのまま動く）。テキストプロンプトとの類似度だけで判定するzero-shot方式を
試したが、以下の理由でこのタスクには不十分と判断した。

- 当初、`transformers`のバージョンによってAPIが違う問題（`get_text_features`が
  返す型、`processor`の引数名 `audios`/`audio`）や、テキスト側の `pooler_output`
  （RoBERTaのNSP形式プーリング）が無関係な文章同士でもコサイン類似度0.999超に
  潰れるという実装上のバグを発見し、平均プーリングに切り替えて修正した。
- 修正後も、音声embedding自体がジャンルをまたいでコサイン類似度0.96〜0.99に
  潰れており、これはコードの不具合ではなく `larger_clap_music` の音声表現が
  近縁なEDMサブジャンルを解像するだけの粒度を持っていないことが原因と判明。
  zero-shot精度は最終的に10%程度（7クラス中、ランダムは14%）で頭打ち。

`prompts.json` はCLAP用のプロンプト上書き設定として残っているが、現状は使っていない。
