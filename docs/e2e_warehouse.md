# 倉庫ウィンドウのカードのゲーム内テスト（1.1.0）

倉庫ウィンドウに足した騒音・公害のカード（`ipd_warehouse.res.lua`、`::WarehouseEowExtensionPoint` の order 15）を、ゲームを動かして確認する手順。コマンドは remote probe の `tf3ctl.py` を使う（下では `$TF3CTL` と書く。`python3 <remote probe のフォルダ>/tools/tf3ctl.py --owner <名前>`）。クリック・キーは送らない。ウィンドウは `window` 命令で開く。

単体テスト（`luajit tests/run.lua`）が確認していること: プラグインの登録（res の型・order・export）、倉庫の entity の EMISSION_EMITTER から読むこと、同じ construction の別の部分（駅など）を足さないこと、emitter が無い・entity が無い・nil・userdata・読むと例外のときの扱い。ここでは、ゲームの中でしか分からないことだけを見る。

## 前提

- ゲームが止まっている間に、`local/mods/hummer_industry_pollution_display_1` をこのリポジトリの確認したいコミットに合わせる。合わせたら `git -C <そのフォルダ> rev-parse HEAD` がそのハッシュで、`mod.json` の `revision` が `10100` であることを見る。
- `local/staging_area/` に同じ modId のフォルダが残っていないこと（残っていると、ゲームが古い写しを読むことがある）。
- 試験用のセーブ（プレイ用のセーブは使わない）。要るもの:
  - バニラの倉庫を 1 つ以上（在庫が少しでも入っていると、値が在庫で動くことも見られる）。
  - Drive-in Warehouses（mod.io 6432550、modId `drive_in_warehouses_1`）の倉庫を、`drive_in_layout` が 1 のものと 0 のもの、1 つずつ。1 は Drive-in、0 はボタンをまだ押していないもので、どちらも Drive-in の形で駅が付く。2 は Classic で、駅が無くバニラの倉庫と同じ形なので、1. で足りる（Drive-in のソース `warehouse.script.lua` の `isClassic` は 2 だけを Classic と見る。計測でも、2 のときは駅が無く、1 と 0 のときは駅があった）。
  - 産業を 1 つと車庫を 1 つ（退行を見るため。下の 3.）。
  - 自分のウィンドウを開いたままにする MOD の入っていないセーブ。そういう MOD の入ったセーブを使うときは、その MOD の試験用の隠すイベントを、撮る前に `$TF3CTL event <その名前>` で 1 回送る。
- 起動の例: `$TF3CTL launch --load <セーブ> --add drive_in_warehouses_1`（そのセーブに Drive-in が入っていないとき。`--add` には mod.json の modId を渡す。フォルダの名前ではない）。

## 1. バニラの倉庫

1. 倉庫を探す: `$TF3CTL entities --kind warehouse`。各行の `id`（倉庫の entity）と construction を控える。
2. 値を読む（読むだけ）:
   `$TF3CTL eval 'local e = api.engine.getComponent(<id>, api.type.ComponentType.EMISSION_EMITTER); return { noise = e and e.noisePower, pollution = e and e.pollutionPower }'`
   カードに出るはずの値は、それぞれ `floor(x + 0.5)`。
3. ウィンドウを開く: `$TF3CTL window --entity <id> --focus`。ほかのウィンドウは閉じない（`window --close-all` は使わない決まりで、クリックも送らない）。重なるウィンドウを出さないために、そういう MOD の入っていないセーブを使うか、その MOD の隠すイベントを最初に 1 回送っておく（前提）。
4. 4 秒待ってから `$TF3CTL frame --out <png>` を 2 回撮り、2 枚目を見る（1 枚目はカメラの移動の前の絵のことがある）。
5. 見ること:
   - 倉庫ウィンドウのいちばん上（「在庫」のセクションの上）に、産業ウィンドウと同じ形の騒音・公害のカードがある。
   - 数字が 2. の値の丸めと同じ（ゲームが進んでいると、読んだときから少し動くことがある。動いたら 2. と 4. をもう一度）。
   - 「在庫」「統計」のセクションが、いつもどおり下に並んでいる。
6. ログ: `$TF3CTL log --grep "\[IPD\]" --tail 20`。何も出ていないこと（このMODは、読むのに失敗したときだけ `[IPD] emission read failed: ...` を出す）。
7. （任意）在庫で動くこと: `$TF3CTL run --days 30 --speed 16`（試験用のセーブなので 16 まで。`--force` は付けない）で時間を進め、在庫の量が変わったあと、2. と 3.〜5. をもう一度。在庫が増えると数字も増える（排出のゲームスクリプトは、倉庫の emitter を、在庫 / 容量（0〜1）に応じて、モデルの idle の値から power の値までの間で書く）。モデルに power の値が無い倉庫では、在庫が増えても数字は動かない。それは不具合ではない。

## 2. Drive-in Warehouses の倉庫

`drive_in_layout` が 1 のものと 0 のもの（どちらも駅が付く Drive-in の形）、それぞれで行う。

1. construction と駅を読む（読むだけ）:
   `$TF3CTL eval 'local c = api.engine.getComponent(<construction>, api.type.ComponentType.CONSTRUCTION); return { file = c.fileName, layout = c.params.drive_in_layout, stations = c.stations, subconstructions = c.subconstructions }'`
   layout が 1 か 0 で、`stations` に駅があること（2 なら Classic で駅が無いので、この段の倉庫にはならない）。
2. 排出を読む（読むだけ）。倉庫の entity・駅の entity（1. の `stations` の中身）・construction の、それぞれの EMISSION_EMITTER:
   `$TF3CTL eval 'local E = api.type.ComponentType.EMISSION_EMITTER; local function em(id) local e = api.engine.getComponent(id, E); if not e then return "none" end; return { noise = e.noisePower, pollution = e.pollutionPower } end; local c = api.engine.getComponent(<construction>, api.type.ComponentType.CONSTRUCTION); local st = {}; for i, s in ipairs(c.stations) do st[i] = { id = s, emission = em(s) } end; return { warehouse = em(<倉庫の id>), construction = em(<construction>), stations = st }'`
   3 つとも記録する。駅に排出があるときだけ、カードの値が倉庫の分だけで駅の分を足していないことを、ゲームの中で判定できる（駅も construction も `none` なら、足していても値は同じで、この点は判定できない。そのときは単体テストに任せ、「駅に排出なし」と記録する）。前の計測では、駅にも construction にも EMISSION_EMITTER は無かった。
3. 倉庫の entity で開く: `$TF3CTL window --entity <倉庫の id> --focus` → 1. の 4.〜6. と同じに見る。倉庫ウィンドウが開き、カードが出て、値が 2. の倉庫の entity の EMISSION_EMITTER の丸めと同じこと。駅に排出があるときは、値が倉庫と駅の和でないこと。
4. どのウィンドウが開くかを見る。`window --entity` は、ベースの `selectEntity` と同じ道（`view_manager_util.wouldCreateView`）でウィンドウを選ぶので、クリックで「その entity が選ばれたとき」に開くウィンドウと同じになる。
   - `$TF3CTL window --entity <construction>` → 開いたウィンドウ（倉庫・駅・construction のどれか）と、そのタイトルを frame で控える。
   - `$TF3CTL window --entity <駅の entity>`（1. の `stations` の中身）→ 同じく控える。
   - バニラの `wouldCreateView` は、construction の subconstructions に WAREHOUSE があれば倉庫ウィンドウを、なければ subconstructions の駅の station group を選ぶ。バニラの倉庫の construction は subconstruction を持たないので、construction の id で開くと construction のウィンドウになる見込み（未確認）。
5. 記録すること: レイアウトごとに「2. の 3 つの EMISSION_EMITTER（無ければ none）」「construction の id → 開いたウィンドウ」「駅の id → 開いたウィンドウ」「倉庫の id → 倉庫ウィンドウにカードが出たか」。

### クリックで選ばれる entity

建物の絵をクリックしたときに、倉庫の entity・駅・construction のどれが選ばれるかは、`window` 命令では分からない（tf3ctl はクリックを送らない）。これは手動の確認に回す: Drive-in の倉庫の建物と、荷さばきの場所（駅の部分）をそれぞれクリックし、開いたウィンドウを記録する。

## 3. 産業と車庫（退行）

`ipd.script.lua` は、産業・倉庫・車庫の 3 つのプラグインを 1 つのファイルで登録している。倉庫のために足した `ug_require`（`warehouse_eow.script.tl`）がゲームの中で失敗すると、産業と車庫のカードも出なくなる。そのため、ほかの 2 つも開いて見る。

1. 産業: `$TF3CTL entities --kind industry` で `id` を控え、`$TF3CTL window --entity <id> --focus`（名前で開くなら `window --industry <名前>`）。
2. 車庫: `$TF3CTL depots` で `id` を控え、`$TF3CTL window --entity <id> --focus`。
3. それぞれ 1. の 4. と同じに撮って見る: 産業ウィンドウでは生産ルールとブースターの間に、車庫のウィンドウでは整備プールのすぐ下に、騒音・公害のカードがいつもどおり出ている。1. の 6. と同じく `[IPD]` のログが無い。

## 合格の条件

- バニラの倉庫: 倉庫ウィンドウの在庫の上にカードが出て、値が EMISSION_EMITTER の丸めと同じ。`[IPD]` のログが無い。
- Drive-in の倉庫（layout 1 と 0）: 倉庫の entity で開いた倉庫ウィンドウに、同じ条件でカードが出る。2. の 2. の 3 つの EMISSION_EMITTER が記録されている。
- 産業ウィンドウと車庫のウィンドウにも、いつもどおりカードが出る（3.）。
- 2. の 4. と「クリックで選ばれる entity」の記録が残っている。

## 結果で決めること

- 倉庫ウィンドウのカードを、このまま 1.1.0 として出してよいか。
- Drive-in の倉庫をクリックして駅のウィンドウが開くなら、駅のウィンドウにも倉庫の値のカードを足すか（1.1.0 では足していない）。

## 終わったら

`quit` で止め、`keep-log` を取る。試験用のセーブにだけ保存する。
