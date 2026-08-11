# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Machine Learning Framework

- 自前でモデルを学習・実装する場合は **PyTorch** を使用すること。
- 事前学習済みモデルを特徴量抽出器（埋め込み抽出）として利用する場合に限り、実装がTensorFlowベースのもの（例: Essentia の `discogs-effnet` / `genre_discogs400` など）も許可する。ただし、その埋め込みの上に構築する分類器・学習パイプライン自体はPyTorch（または scikit-learn 等の軽量ML）で実装すること。
- 端末上での推論（Flutterアプリ内、`tflite_flutter` によるオンデバイス推論）は既存の仕組みとして維持して構わないが、新規にモデルを学習・変換するスクリプトを追加する場合は、学習パイプラインはPyTorchで実装し、必要であればONNXやTFLite形式へエクスポートする形をとること。
