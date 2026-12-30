# 開発と試験

> 作成日: 2026-12-30 JST
> 更新日: 2026-12-30 JST
> 作成者: Claude Code

PowerShell 7、Python 3、Steam 版の Factorio 2.1 (Space Age) を使います。Factorio は標準の場所にある前提です。違う場合は各スクリプトの先頭の指定を直してください。Factorio の起動中は中止します。

| 実行するもの | 内容 |
| --- | --- |
| `tests/Test-Network.ps1` | 画面なしの試験 |
| `tests/Start-Check.ps1` | 画面で触る地図を作って起動する。`-Language en` で言語を指定。`-NoLaunch` は起動しない |
| `tests/Load-Network.ps1` | 画面なしの負荷測定 |
| `python -I tools/package.py` | 配布 zip を `dist/` に作る |

`Test-Network.ps1` と `Start-Check.ps1` は Agricultural Robotics も読み込みます。隣に `atelier-yuu-factorio-agricultural-robotics` のクローンが無い場合は、`-Robotics` にその `mod` フォルダを指定してください。

## 別の MOD から液を足す

段の表は `mod-data` の `agricultural-engineering` (`data_type` は `agricultural-engineering.tiers`) にあります。レシピ (分類 `agronet-fertilizing`) と液を足し、`data.tiers` に `kind` (`growth` か `quality`)、`rank`、`time`、`yield`、`quality` を載せます。`kind` ごとに `rank` の一番高いものが効きます。

## GitHub で配布 zip を作る

`.github/workflows/package.yml` が、ゲームを使わずに `mod/` を固めます。

- `info.json` の版と同じ `v<版>` のタグを push すると、zip を付けたリリースができます。
- Actions の画面から手動で動かすと、zip は実行結果の成果物になります。成果物は包み直されず、`名前_版.zip` がそのまま落ちてくるので、mods フォルダに置けます。

画像の参照の漏れと、ゲームで動くことは確かめません。タグを打つ前に、手元で `python -I tools/package.py` を実行してください。
