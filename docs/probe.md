# remote probe で読める内部の状態

この MOD は、remote probe（`hummer_remote_probe`）の拡張の口（`content/remote_probe_ext.lua`）で、カードが何を読み、何を出すかを、ウィンドウを開かずに外から読める。命令は 2 つで、どちらもゲームを読むだけ（`tag = "reads"`）。そのため `--read-only` を付けて、どのゲームにでも、いつでも送れる（ゲームを変える命令を先に送る必要は無い）。

```sh
python3 <remote probe のフォルダ>/tools/tf3ctl.py mod hummer_industry_pollution_display kinds --read-only
python3 <remote probe のフォルダ>/tools/tf3ctl.py mod hummer_industry_pollution_display inspect '{"entity": 12345}' --read-only
python3 <remote probe のフォルダ>/tools/tf3ctl.py mod hummer_industry_pollution_display inspect '{"entities": [12345, 12346], "kind": "station_group"}' --read-only
```

答えは、ウィンドウのプラグインと同じ関数（`content/gui/ipd_read.lua`）で、その時点のエンジンの値から計算したもの。描いたウィンドウの写しではない（remote probe の命令は、ウィンドウの react の状態を読めないため）。カードは毎ステップ同じ計算をするので、ウィンドウが開いていれば、次のステップのカードと同じ値になる。

## kinds

カードを出すウィンドウの種類ごとに、ウィンドウ・拡張点・order。

```json
{ "industry":      { "window": "industry", "extensionPoint": "IndustryEowExtensionPoint", "order": 15 },
  "depot":         { "window": "depot / maintenance station", "extensionPoint": "MaintenanceStationEowExtensionPoint", "order": 25 },
  "warehouse":     { "window": "warehouse", "extensionPoint": "WarehouseEowExtensionPoint", "order": 15 },
  "station_group": { "window": "station", "extensionPoint": "StationGroupEowExtensionPoint", "order": 50 } }
```

## inspect

引数:

| 名前 | 意味 |
|---|---|
| `entity` | ウィンドウを開く entity の id（産業・車庫やメンテナンス用建物・貨物倉庫・駅グループ） |
| `entities` | `entity` の代わりに、id の並び。答えは `{ "results": [...] }` で、1 つずつ下の形 |
| `kind` | 省くと entity の component から決める。`industry`・`depot`・`warehouse`・`station_group` のどれかを渡すと、その種類のウィンドウとして読む |

種類の決め方（`kind` を省いたとき）: `STATION_GROUP` → `station_group`、`WAREHOUSE` → `warehouse`、`VEHICLE_DEPOT` → `depot`（車庫もメンテナンス用建物もこれを持つ）、`INDUSTRY` → `industry`。この順に見て、最初に当たったもの。駅（`STATION`）の entity は駅グループではないので `unknown-kind` になる。駅のウィンドウを見るときは、駅グループの id を渡す。

1 つの entity の答え:

| 項目 | 意味 |
|---|---|
| `entity` | 渡した id |
| `kind` | 読んだ種類 |
| `detectedKind` | component から決めた種類（無ければ省かれる）。`kind` を渡したときに、食い違いが分かる |
| `window` | `kinds` のその種類の行 |
| `exists` | entity があるか |
| `sources` | emitter を探した entity の並び。産業は construction の subconstructions、車庫と貨物倉庫はその entity 自身、駅グループは中の駅（STATION_GROUP の `stations` のうち、まだあるもの） |
| `emitters` | `sources` のうち EMISSION_EMITTER を持つもの。1 つずつ `entity`・`noisePower`・`pollutionPower`（丸める前の値） |
| `noise`・`pollution` | カードに出る値（`emitters` の合計を `floor(x + 0.5)` で丸めたもの） |
| `count` | `emitters` の数 |
| `card` | カードを出すか |
| `reason` | `card` の理由（下） |
| `error` | 読むのに失敗したときのエラーの文 |

`reason`:

| 値 | card | 意味 |
|---|---|---|
| `emitter` | true | emitter が 1 つ以上ある。値が 0 でもカードを出す（使われていないバスターミナル、緑化しきった産業、空の車庫など） |
| `no-emitter` | false | emitter が 1 つも無い（駅グループなら、中の駅がどれも排出の定義を持たない小さな停留所や産業の荷積み場、または中の駅が 0） |
| `no-entity` | false | entity が無い |
| `unknown-kind` | false | `kind` を省き、component からも種類が決まらない |
| `bad-entity` | false | `entities` の中に数でないものがある |
| `read-failed` | false | エンジンの読み取りで例外が出た（`error` にその文）。ウィンドウでは、このときカードを出さず、ログに `[IPD] emission read failed: ...` を 1 回出す |

引数の誤り（`entity` も `entities` も無い、知らない `kind`、`entities` が並びでない）は、`ok: false` のエラーで返る。
