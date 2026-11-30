# 駅ウィンドウのカードのゲーム内テスト（1.2.0）

駅ウィンドウ（駅グループのウィンドウ）に足した騒音・公害のカード（`ipd_station_group.res.lua`、`::StationGroupEowExtensionPoint` の order 50）と、remote probe の読む口（`content/remote_probe_ext.lua`、[probe.md](probe.md)）を、ゲームを動かして確認する手順。コマンドは remote probe の `tf3ctl.py` を使う（下では `$TF3CTL` と書く。`python3 <remote probe のフォルダ>/tools/tf3ctl.py --owner <名前>`）。クリック・キーは送らない。ウィンドウは `window` 命令で開く。

単体テスト（`luajit tests/run.lua`）が確認していること: プラグインの登録（res の型・order・export）、駅グループの中の駅（STATION_GROUP の `stations`）の EMISSION_EMITTER を合計すること、駅グループ自身の emitter を読まないこと、emitter の無い駅だけ・中の駅が 0・駅グループの component が無い・entity が無い・nil・消えた駅・userdata・読むと例外のときの扱い、値が 0 の emitter でもカードを出すこと、probe の `inspect` と `kinds` の答えの形と、カードと同じ値になること。ここでは、ゲームの中でしか分からないことだけを見る。

## 前提

- ゲームが止まっている間に、`local/mods/hummer_industry_pollution_display_1` をこのリポジトリの確認したいコミットに合わせる。確認するのは release のコミット（タグ `v1.2.0`）。合わせたら `git -C <そのフォルダ> rev-parse HEAD` がそのハッシュで、`mod.json` の `revision` が `10200` であることを見る（release の前のコミットは `10100` のまま）。
- 1.2.0 でファイル（`ipd_read.lua`・`ipd_station_group.res.lua`・`remote_probe_ext.lua`）が増えた。ゲームは起動のときに MOD のファイルを覚えるので、合わせたあとはゲームを起動し直す（セーブの読み直しでは足りない）。
- 1. の 5. の `eval` は、tf3ctl の設定で `eval` を有効にしていないと断られる。無効なら 1. の 5. を飛ばし、`inspect` の値だけで判定する。
- `local/staging_area/` に同じ modId のフォルダが残っていないこと（残っていると、ゲームが古い写しを読むことがある）。
- 試験用のセーブ（プレイ用のセーブは使わない）。要るもの:
  - 鉄道駅（モジュール式）を 1 つ以上。列車が発着していると、値が動くことも見られる。
  - バスターミナルを 2 つ: 路線が使っているものと、使われていないもの（前の計測では、使われていないバスターミナルは noisePower・pollutionPower とも 0 だった）。
  - 道路停留所（道路の脇の小さな停留所）を 1 つ。
  - 産業の荷積み場の駅（産業の construction に付いている駅）を 1 つ。
  - 退行を見るための、産業・車庫・貨物倉庫を 1 つずつ（下の 4.）。
  - （あれば）中の駅が 2 つ以上の駅グループ。前の計測（試験用のセーブ 2 つ、駅グループ 17 個）では、すべて中の駅が 1 つだった。見つからなければ、合計は単体テストに任せ、「中の駅が 2 つ以上の駅グループなし」と記録する。
  - （あれば）駅ウィンドウにカードを足すほかの MOD（order 90・100 を使うものがある。order 15 や order 無し（0）のものもあり、それらはこのカードより上に来る）。並び順を見るため。無ければ「ほかの MOD なし」と記録する。
  - 自分のウィンドウを開いたままにする MOD の入っていないセーブ。そういう MOD の入ったセーブを使うときは、その MOD の試験用の隠すイベントを、撮る前に `$TF3CTL event <その名前>` で 1 回送る。

## 1. 駅グループを探して、probe で読む（読むだけ）

1. 駅グループの一覧: `$TF3CTL stations`。各行の `id`（駅グループの entity）・`name`・`stationIds`（中の駅の id。`stations` は数）を控える。上の前提の種類ごとに 1 つずつ選ぶ。
2. probe の口が出ているか: `$TF3CTL mod --list`（読むだけ）で、`hummer_industry_pollution_display` に `inspect` と `kinds` があること（`broken` に出ていないこと）。
3. `$TF3CTL mod hummer_industry_pollution_display kinds --read-only` → `station_group` の行が `StationGroupEowExtensionPoint`、order 50。
4. 選んだ駅グループをまとめて読む:
   `$TF3CTL mod hummer_industry_pollution_display inspect '{"entities": [<id>, <id>, ...]}' --read-only`
   それぞれの `kind` が `station_group`、`sources` が 1. の `stationIds` と同じ並び、`card` と `reason` を控える。
5. probe とは別の道で、同じ値かを見る（読むだけ）。各駅グループの中の駅ごとに:
   `$TF3CTL eval 'local g = api.engine.getComponent(<id>, api.type.ComponentType.STATION_GROUP); local out = {}; for i, s in ipairs(g.stations) do local e = api.engine.getComponent(s, api.type.ComponentType.EMISSION_EMITTER); out[i] = { station = s, noise = e and e.noisePower, pollution = e and e.pollutionPower } end; return { group = api.engine.getComponent(<id>, api.type.ComponentType.EMISSION_EMITTER) ~= nil, stations = out }'`
   4. の `emitters` の値と同じこと（ゲームが進んでいると少し動くことがある。動いたら止めて読み直す）。`group` が false（駅グループ自身には emitter が無い）であることも記録する。
6. 見込み（前の計測から）:
   - 鉄道駅・使われているバスターミナル: `card` true、`reason` `emitter`。
   - 使われていないバスターミナル: `card` true、値 0 / 0。
   - 道路停留所・産業の荷積み場の駅: `card` false、`reason` `no-emitter`。

## 2. 駅ウィンドウを開いて見る

1. のそれぞれの駅グループで:

1. ウィンドウを開く: `$TF3CTL window --entity <id> --focus`。ほかのウィンドウは閉じない（`window --close-all` は使わない決まりで、クリックも送らない）。
2. 4 秒待ってから `$TF3CTL frame --out <png>` を 2 回撮り、2 枚目を見る（1 枚目はカメラの移動の前の絵のことがある）。
3. 見ること:
   - `card` が true の駅: 駅ウィンドウの上（通知があれば、そのすぐ下。order が 50 より小さいほかの MOD のカードがあれば、その下）、待合室のバーと「ターミナル」の見出しより上に、産業ウィンドウと同じ形の騒音・公害のカードがある。数字が 1. の 4. の `noise`・`pollution` と同じ。
   - `card` が false の駅: カードが無く、ほかの並びはいつもどおり。通知と待合室の間に、空いた余白ができていない（カードを出さないときも、中が空のレイアウトを 1 つ返すため）。
   - order 90・100 のほかの MOD のカードがあるときは、このカードがそれらより上にある。
   - 待合室・ターミナル・統計が、いつもどおり下に並んでいる。
4. ログ: `$TF3CTL log --grep "\[IPD\]" --tail 20`。何も出ていないこと（この MOD は、読むのに失敗したときだけ `[IPD] emission read failed: ...` を出す）。

カードがどの駅でも出ず、probe の `inspect` では `card` が true のとき: プラグインがウィンドウに届いていない。`ipd.script.lua` は拡張点を `ug_require "::/gui/entity_window/station_group/station_group_eow.script.tl"` で読む（バニラの station_group.tl は `"/gui/..."` で読む）。倉庫（1.1.0）と同じ書き方なので同じものを指す見込みだが、ここで違えば、その書き方を疑う。

## 3. 値が動くこと（任意）

`$TF3CTL run --days 30 --speed 16`（試験用のセーブなので 16 まで。`--force` は付けない）で時間を進め、1. の 4. と 2. をもう一度。列車やバスの発着で値が変わるなら、カードの数字も probe の値と同じに変わる。値がどの量で決まるか（発着の数・待っている人など）は、この MOD は計算しないので、確認しない。

## 4. 産業・車庫・貨物倉庫（退行）

`ipd.script.lua` は、4 つのプラグインを 1 つのファイルで登録している。駅のために足した `ug_require`（`station_group_eow.script.tl`）や `ipd_read.lua` がゲームの中で失敗すると、ほかのカードも出なくなる。そのため、ほかの 3 つも開いて見る。

1. 産業: `$TF3CTL entities --kind industry` で `id` を控え、`$TF3CTL window --entity <id> --focus`。
2. 車庫: `$TF3CTL depots` で `id` を控え、`$TF3CTL window --entity <id> --focus`。
3. 貨物倉庫: `$TF3CTL entities --kind warehouse` で `id` を控え、`$TF3CTL window --entity <id> --focus`。
4. それぞれ 2. の 2. と同じに撮って見る: 産業ウィンドウでは生産ルールとブースターの間に、車庫のウィンドウでは整備プールのすぐ下に、倉庫ウィンドウでは在庫の上に、騒音・公害のカードがいつもどおり出ている。
5. 3 つの id を probe でも読む: `$TF3CTL mod hummer_industry_pollution_display inspect '{"entities": [<産業>, <車庫>, <倉庫>]}' --read-only`。`kind` がそれぞれ `industry`・`depot`・`warehouse` で、`noise`・`pollution` がカードの数字と同じ。
6. 2. の 4. と同じく `[IPD]` のログが無い。

## 合格の条件

- `mod --list` に `inspect` と `kinds` が出る。`inspect` が `--read-only` で答える。
- emitter のある駅（鉄道駅・バスターミナル）の駅ウィンドウで、カードが通知の下・待合室の上に出て、数字が probe の `noise`・`pollution` と、1. の 5. の値の合計の丸めと同じ。使われていないバスターミナルでは 0 / 0 のカードが出る。
- emitter の無い駅（道路停留所・産業の荷積み場）には、カードが出ず、余白もできない。
- 産業・車庫・貨物倉庫のウィンドウにも、いつもどおりカードが出る（4.）。
- `[IPD]` のログが無い。

## 記録すること

駅グループごとに「id・名前・中の駅の数・各駅の EMISSION_EMITTER（無ければ none）・駅グループ自身の emitter の有無・`inspect` の `card` と `reason` と値・カードが出たか・カードの位置」。中の駅が 2 つ以上の駅グループと、ほかの MOD のカードの有無。

## 結果で決めること

- 駅ウィンドウのカードを、このまま 1.2.0 として出してよいか。
- 位置（order 50）がほかの MOD のカードと並んで不自然でないか。不自然なら order を変える。

## 終わったら

`quit` で止め、`keep-log` を取る。試験用のセーブにだけ保存する。
