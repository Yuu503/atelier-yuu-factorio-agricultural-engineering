# Agricultural Engineering

> 作成日: 2026-12-30 JST
> 更新日: 2026-12-30 JST
> 作成者: Claude Code

![Three fertilizer stations spraying different solutions](docs/images/hero.png)

**Feed your farms through the logistic network.** A Factorio 2.1 (Space Age) mod. Early development (0.x): recipes, costs and balance may change.
**物流ネットワークで畑を育てます。** Factorio 2.1 (Space Age) の MOD です。試作段階 (0.x) で、レシピや数値は変わることがあります。

[日本語の詳しい文書](docs/ja-jp/README.md) ・ [English docs](docs/en-us/README.md)

## Fertilizer station / 施肥装置

![Robots deliver accelerant; trees in range grow faster](docs/images/spray-loop.webp)

The station sprays plants planted within 32x32 — by agricultural towers, by hand or by [Agricultural Robotics](https://github.com/Yuu503/atelier-yuu-factorio-agricultural-robotics) stations. Construction robots deliver the accelerant from chests in the network, or feed it with inserters. (Both sides are sped up equally in this animation.)

周り 32x32 に植えた植物へ液を撒きます。農業タワー、手植え、[Agricultural Robotics](https://github.com/Yuu503/atelier-yuu-factorio-agricultural-robotics) のどれで植えた物にも効きます。液の素は建設ロボットが箱から届けるか、インサーターで入れます。(この動画は内と外を同じ倍率で早回ししています。)

## Three solutions / 3 種の液

Choose the solution with the recipe in the lower half of the station. / 装置の下半分のレシピで選びます。

| Item / 液の素 | Effect / 効果 |
| --- | --- |
| Growth accelerant / 成長促進剤 | About 1.2x over time / 同じ時間で約 1.2 倍 |
| Concentrated growth accelerant / 高濃度成長促進剤 | About 1.5x, needs water / 約 1.5 倍 (水も要る) |
| Quality enhancer / 品質改良剤 | 25% chance of higher harvest quality / 25% の確率で収穫の品質が上がる |

A growth solution and the quality solution each apply once to a plant. Higher-quality stations use less.
成長の系統と品質の系統は、1 本の植物にそれぞれ 1 回ずつ効きます。品質の高い装置ほど消費が少なくなります。

## Getting started / 始め方

1. Research **Agricultural engineering**. / 「農業工学」を研究します。
2. Power the station and keep it in the same logistic network as a roboport (the station alone is not enough). / 装置に電気をつなぎ、ロボステーションと同じ物流ネットワークに置きます (装置だけでは働きません)。
3. Choose a recipe, then turn on automatic delivery (off when placed) or use inserters. / レシピを選び、自動配送をオンにするか (置いた時はオフ)、インサーターで入れます。

A destroyed and rebuilt station does not restore its recipe and delivery settings.
壊されて建て直した装置は、レシピと配送の設定が戻りません。

## Repository / リポジトリ

| Folder / フォルダ | Contents / 中身 |
| --- | --- |
| `mod/` | The mod itself / 配布する MOD |
| `tests/` | Headless tests / 画面なしの試験 |
| `tools/` | Packaging and capture scenes / 配布 zip の道具と撮影の場面 |

Images are captured in game with [Factorio Studio](https://github.com/Yuu503/atelier-yuu-factorio-devtools). Labels and area outlines are added by the capture scenes.
画像は [Factorio Studio](https://github.com/Yuu503/atelier-yuu-factorio-devtools) でゲーム内を撮影しました。見出しと範囲の枠は、撮影の場面で描き足しています。

## License / ライセンス

MIT
