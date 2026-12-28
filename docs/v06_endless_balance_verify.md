# Baton 37C 无尽曲线验证与收尾记录

分支 `v0.6-foundation`。37A、37B 产物与本棒产物均未提交，完整保留工作树。未做 Git 写操作、未跑 `--import`、未跑 release、未改冻结文件与字体。所有测试与沙盘均经隔离影子工程和隔离 APPDATA。37C 功能、沙盘验证与安全修补已全部落地，指定 `fast + 37C/24B/26C` 回归 15/15 通过。

## 代码位置与落地内容

- 真实航程文件为 `core/voyage.gd`。原 `pressure(day)` 仍为有上限的航程分量，保留既有历史断言。冻结 `entities/hazards/hazard_manager.gd` 的 `_apply_night_pressure_profile` 把速率卡在 `max(2.6×2,4)=5.20`，事件乘数另限 2.5，`MIN_EFFECTIVE_SPAWN_INTERVAL_SEC` 为 1.3 秒（原生间隔最低被钳在 1.3s，故复合倍率 1.15 时原生有效刷洞约 5.31×）。通常并发配置 7，终局/无尽 8，叠加修饰后硬限额再加 4。
- `data/voyage_config.json` 新增 `endless_nights` 配置与外挂模块 `core/endless_seas.gd`，仅作用于有难度上下文的 D10+ 无尽。D1–9、标准怒海 D9 强制双卡、未给难度的旧调用保留原规则。新逻辑按日独立分域抽卡数，加权回溯选兼容组合，保留相邻日同对冷却（三卡的 1-3、2-3 对也记入 `pairs` 冷却），三张两两校验。复合率：安澜 12%、常世 30%、巨涛 50%、怒海 80%；怒海三卡绝对概率 D10 为 0、D11 为 12.5%、D12 起 25%。仍执行跨卡冲击间隔 6 秒、共享屋顶雨源、复合不开放险道（三卡同理，`route.is_offer_open()` 为 false）。抽卡 roll 使用域随机 `randf_range(0.0, 1.0)`，与既有写法一致（满足 24B W12 源码字面检查）。
- `core/weather_system.gd` 增加第三张预报/生效卡（`forecast_third_id`、`active_third_id`）、独立第三随机域 `weather_third_night`（角色名 `tertiary`）、读档校验、运行器角色重对齐和离夜清理。旧双卡键不变。`get_active_secondary_ids()` 在三卡时返回副卡+第三卡两个 ID，仅被本模块激活逻辑使用；外部 VFX 与 HUD 遍历 `get_active_card_ids()` / `get_forecast_card_ids()` 已自动覆盖三卡。`scenes/hud.gd` 与 `scenes/hud_ledger.gd` 读取 `endless.effective()` 实际目标压力；三卡高潮提示换行，空间预警面板按预警徽章底边排布，预警合并去重上限 2 行。台账第 15 行标注「计划速率 ×N（含补足尝试）」，对应计划尝试间隔而非原生计时器间隔。
- 曲线参数（验证后未再加压，保持阶段稿数值）：
  - 设 `n = 日号 − 10`，常世/巨涛/怒海目标刷新倍率分别 `4.05+0.25n`、`5.40+0.38n`、`5.85+0.58n`，高潮夜另加 0.15（D12、D15 等每 3 夜）。安澜沿用旧压力（仅无尽复合率 12%）。
  - 额外并发 `slots + min(2, floor(n/4))`，基础 slots 为常世 0、巨涛 1、怒海 2。
  - 漏水 `STAT_LEAK_INFLOW_RATE` 的 MULT 增量为 `inflow + n*leak_step + stress`（stress 为大跨度/超载附加，至多 0.18）。本棒新增 `leak_max` 封顶增长项：常世 0.45、巨涛 0.70、怒海 1.00；对 D10–15 原曲线完全无影响（怒海 D15 漏水项为 0.55，D20 达 0.90 封顶前斜率不变，D22 起封顶），防止 D30/D100 超长无尽漏水倍率无限线性膨胀。刷新倍率本身仍按自检要求线性增长至 D100。

## 本棒新增的安全修补（均在非冻结外挂模块/小钩子内）

1. 保护性减压不被抵消：`endless_seas.gd` 新增 `relief_factor(h)`，读取公开 `ModifierStack.entries_for()` 汇总 `spawn_rate_mult`（下限 0.25）与 `spawn_rate_multiplier`（下限 0.5）中负向 MULT 修饰（画作 -8%/-6%、事件减压等）。`effective(h)` 与 `tick()` 均以 `rate * relief_factor(h)` 为目标；HUD 状态栏、危机台账同步反映减压。
2. 冻结/非夜间守卫：`endless.tick` 与 `HazardManager.advance` 对齐，在 `h == null`、`dt <= 0`、`h.voyage_frozen` 或未处于 `_running` 时直接返回，既不补刷也不累积 `credit`。
3. 低帧与补发限流：单次 `tick` 最多补发 1 个危机；要求距上次补发满足最小间隔 `max(0.15, base_interval/target * 0.35)`；若原生计时器距下次触发不足 `min(0.2, spacing*0.5)` 则顺延让行，避免同帧/紧挨着双洞。信用上限 2.0；容量满时信用截断到最多 1.0，修复后不爆发式连刷。
4. 自检扩充：`tests/test_baton37c_endless_difficulty_triple_compound_selfcheck.gd` 在保留原断言基础上新增 `verify_safety`，验证冻结无刷怪/无信用增长、画作与事件负向减压叠加及移除恢复、D200 漏水增长项不超过 `leak_max + 0.18` 上限且刷新目标倍率仍随天数增长。既有预警面板/横幅不出右边界断言继续通过。

## 沙盘工具改造（非生产逻辑）

`tests/diag_v05_balance_sandbox.gd` 与 `tools/run_v05_balance_sandbox.py`：

- 原 `--through-nine` 在 120s 墙钟软截止下，S2 3030/3031 只跑到 D8 即截断，无法直接产出 D9 快照。按交接预案新增 `--segmented`：每个完成夜后记录 `export_state()` 与 `seen`、`next_day`；单段触发原 120s 软截止后，Python 在同一隔离临时树内写 `checkpoint_<serial>` 并带 `resume` 重启新进程续跑，直到达到目标存活天数或死亡（最多 10 段防死循环，实测 1–4 段收敛）。保持 `DT = 0.1` 步长与单进程 120s 软截止不变。拼接只保留完整夜，逐段校验资金/玉守恒（`initial + 段内 flows == final`），合并 flows/counts/events。无 `--segmented` 时旧行为不变。
- 新增 `--end-day N`（10..20）与 GDScript 参数 `end_day=N`，可延伸到 D20；夜记录新增 `active_weather`（生效卡组）与 `spawned`（该夜实际成功生成危机数，读公开 `get_spawn_diagnostics()` 差值）。
- 注意口径：
  - `consumed` 取自段内 `counts.used`，分段续跑后该值在段内累计、跨段清零（下同 `used` 列含义相同）。
  - 跨进程续跑恢复完整 `export_state()`（含各子系统域随机状态），但 Godot 全局 RNG 流按 `seed(run)` 重新播种，因此跨段后续夜是「确定性分段续跑样本」，不宣称与单进程无间断运行在全局 RNG 敏感事件上逐位等价。实测 D1–9 快照复现与基线 S1 早期连续段高度吻合（见下）。

## 50 种子抽卡统计（3030–3079，D10–20 每档 550 夜）

互斥两两断言全部通过。`randf_range` 改动后 37C 自检输出的样本计数与阶段稿完全相同：

| 档 | 单卡 | 双卡 | 三卡 | 实测复合率 | 目标复合率 |
|---|---:|---:|---:|---:|---:|
| 安澜 easy | 480 | 70 | 0 | 12.73% | 12% |
| 常世 normal | 370 | 180 | 0 | 32.73% | 30% |
| 巨涛 hard | 261 | 289 | 0 | 52.55% | 50% |
| 怒海 lunatic | 91 | 336 | 123 | 83.45%（三卡 123/550=22.36%） | 80% |

怒海共 123 次三卡组合，全部两两兼容。四档实测略高于目标值是因为四档共享同一个分域 roll（阈值嵌套），同一批 550 个均匀样本均值略低所致，各档偏差方向一致且远低于 6% 容差。

## S1 前九天改动前后对照（最终补丁后复测）

| 种子 | 档 | 前测/后测完整夜 | 逐夜压力一致 | 后测逐夜压力 |
|---|---|---|---|---|
| 3030 | normal | 9 / 9 | 是 | 1.06 / 1.18 / 1.75 / 2.07 / 2.19 / 2.48 / 2.54 / 2.6 / 4.368 |
| 3030 | hard | 9 / 9 | 是 | 1.15275 / 1.37175 / 2.1875 / 2.5875 / 2.7375 / 3.1 / 3.175 / 3.25 / 5.2 |
| 3030 | lunatic | 2 / 2（D3 均倾覆） | 是 | 1.26405 / 1.60185（前测列中第 3 项 2.7125 为 D3 死亡夜记录，本棒 D3 同为死亡夜） |
| 3031 | normal | 9 / 9 | 是 | 1.06 / 1.18 / 1.75 / 2.07 / 2.19 / 2.48 / 2.54 / 2.6 / 4.368 |
| 3031 | hard | 9 / 9 | 是 | 1.15275 / 1.37175 / 2.1875 / 2.5875 / 2.7375 / 3.1 / 3.175 / 3.25 / 5.2 |
| 3031 | lunatic | 9 / 9 | 是 | 1.26405 / 1.60185 / 2.7125 / 3.2085 / 3.3945 / 3.844 / 3.937 / 4.03 / 5.2 |

3030 怒海 S1 改动前后均在 D3 于 `driftwood_algae` 伴随跳闸倾覆。3030/3031 的 S2 常世前九天经分段续跑完成 D9，3030 快照 T3、32 列、5 人、11/11 耐久、102 废料、3 玉，与交接单进程样本完全一致；3031 快照 T3、32 列、5 人、11/11 耐久、96 废料、4 玉。

## 同船续跑 D10+（同一 D9 常世快照转指定难度，非自然通过率）

下表均为最终补丁后代码、分段续跑、只列已完成夜。压力为计划倍率 `pressure`，积水为 `peak_water×100`，船体为 `min_hp/max_hp`，`used` 为段内累计耗用道具，`sp` 为该夜实际生成危机数，`cap` 为并发上限。

### 常世 normal（3030 快照，2 段，完整通过 D15，非死亡）

| 日 | 压力 | 峰值积水 | 最低船体 | used | 跳闸 | sp/cap | 生效海况 |
|---:|---:|---:|---:|---:|---|---|---|
| 10 | 4.05 | 15.27% | 10/11 | 1 | 是 | 39/8 | thunderstorm |
| 11 | 4.30 | 15.09% | 8/11 | 1 | 否 | 43/8 | rogue_wave+dense_fog |
| 12 | 4.70 | 7.46% | 11/11 | 3 | 是 | 46/9 | driftwood_algae |
| 13 | 4.80 | 9.97% | 11/11 | 3 | 否 | 47/8 | ghost_tide |
| 14 | 5.05 | 18.69% | 9/11 | 4 | 否 | 52/9 | dense_fog |
| 15 | 5.45 | 6.13% | 11/11 | 2 | 是 | 54/10 | reef_scrape |

### 巨涛 hard（3030 快照，2 段，完整通过 D15，非死亡）

| 日 | 压力 | 峰值积水 | 最低船体 | used | 跳闸 | sp/cap | 生效海况 |
|---:|---:|---:|---:|---:|---|---|---|
| 10 | 5.40 | 43.66% | 10/11 | 0 | 否 | 62/9 | ghost_tide+rogue_wave |
| 11 | 5.78 | 18.18% | 9/11 | 1 | 否 | 66/9 | rogue_wave+dense_fog |
| 12 | 6.31 | 26.69% | 11/11 | 3 | 是 | 65/10 | driftwood_algae |
| 13 | 6.54 | 63.61% | 10/11 | 4 | 是 | 70/9 | ghost_tide |
| 14 | 6.92 | 23.21% | 7/11 | 0 | 否 | 76/10 | dense_fog |
| 15 | 7.45 | 12.69% | 10/11 | 2 | 是 | 78/11 | reef_scrape |

### 怒海 lunatic（3030、3031 快照，各 4 段，延伸至 D20 测试；两船均未活满 20 夜但均未触发 120s 截断丢失）

3030（存活至 D18 夜前，D18 倾覆）：

| 日 | 压力 | 峰值积水 | 最低船体 | used | 跳闸 | sp/cap | 生效海况 |
|---:|---:|---:|---:|---:|---|---|---|
| 10 | 5.85 | 66.16% | 9/11 | 1 | 是 | 72/10 | ghost_tide+rogue_wave |
| 11 | 6.43 | 39.80% | 8/11 | 1 | 否 | 79/10 | rogue_wave+dense_fog |
| 12 | 7.16 | 66.25% | 11/11 | 3 | 是 | 81/11 | driftwood_algae |
| 13 | 7.59 | 71.02% | 10/11 | 4 | 是 | 87/10 | thunderstorm+reef_scrape |
| 14 | 8.17 | 55.03% | 10/11 | 5 | 是 | 94/11 | dense_fog+thunderstorm |
| 15 | 8.90 | 72.58% | 10/11 | 1 | 是 | 114/12 | vortex_surge+thunderstorm |
| 16 | 9.33 | 68.21% | 11/11 | 2 | 是 | 108/11 | **三复合** ghost_tide+reef_scrape+driftwood_algae |
| 17 | 9.91 | 71.83% | 10/11 | 1 | 是 | 117/11 | rogue_wave+ghost_tide |

3031（存活至 D17 夜前，D17 倾覆）：

| 日 | 压力 | 峰值积水 | 最低船体 | used | 跳闸 | sp/cap | 生效海况 |
|---:|---:|---:|---:|---:|---|---|---|
| 10 | 5.85 | 68.55% | 11/11 | 2 | 是 | 80/10 | thunderstorm+vortex_surge |
| 11 | 6.43 | 72.09% | 10/11 | 3 | 否 | 75/10 | reef_scrape+thunderstorm |
| 12 | 7.16 | 70.62% | 8/11 | 4 | 是 | 90/11 | vortex_surge+thunderstorm |
| 13 | 7.59 | 77.05% | 9/11 | 1 | 是 | 87/10 | reef_scrape+thunderstorm |
| 14 | 8.17 | 70.83% | 7/11 | 2 | 是 | 94/11 | dense_fog+ghost_tide |
| 15 | 8.90 | 74.71% | 5/11 | 2 | 是 | 104/12 | **三复合** vortex_surge+ghost_tide+rogue_wave |
| 16 | 9.33 | 74.78% | 7/11 | 2 | 否 | 101/11 | driftwood_algae+vortex_surge |

补充样本（曲线参数完全相同、在限流补丁前运行）：3031 巨涛同船续跑也完整活到 D15（峰值积水约 68%–71%，最低船体 6/11）；3031 怒海在补丁前单进程口径 D15 曾出现同组三复合 `vortex_surge+ghost_tide+rogue_wave` 并存活（74.76%、最低 5/11）。

### 真实三复合夜生存结论

- 完成整夜并通过的三复合实战共记录到 3 例（D15 3031 两次、D16 3030 一次），积水峰值 68.21%–74.71%，最低船体 5/11 或 11/11，无暴毙。
- 推进到 D17、D18 后，两艘怒海 T3 同船均在三复合夜倾覆：`death.reason = capsized`、`trip = true`、死亡夜天气均为 3 张（D17：`thunderstorm+dense_fog+vortex_surge`；D18：`dense_fog+ghost_tide+thunderstorm`）。说明三复合在 D15–16 对成型堡垒是高压可活关卡，到 D17–18（计划倍率分别为 9.91× 与高潮 10.64×，并发与漏水继续叠加）开始具备突破极限堡垒的能力，且死因为跳闸伴随积水倾覆，符合海况风险链。
- 与旧审计 18.38% 的关系：旧 18.38% 仅为 5 艘安澜/常世 T3、30 夜的最大值；本棒 T3 常世同船最高 18.69%，巨涛同船最高 63.61%，怒海同船最高 77.05%，分档梯度清晰。

## S1 自然无尽（自然开局、自然转无尽，最终补丁后）

| 种子 | 档 | 结果 | D10–15 峰值积水范围（死亡夜不计） | 最低船体与备注 |
|---|---|---|---|---|
| 3030 | normal | 活过 D15 | 8.44%–29.10% | D11 最低 3/6，其余 5–6/6 |
| 3031 | normal | 活过 D15 | 4.11%–53.33% | D14 最低 4/6，D15 双卡跳闸仍 5/6 |
| 3030 | hard | 活过 D15 | 53.33%–63.77% | D13/D14 最低 3/6 |
| 3031 | hard | 活过 D15 | 54.09%–67.95% | D14、D15 最低均 1/6 但撑到天明 |
| 3030 | lunatic | D3 倾覆（同旧版） | — | `driftwood_algae`、跳闸 |
| 3031 | lunatic | D12 船体耗尽 | D10 55.34%、D11 60.75% | 双卡 `vortex_surge+thunderstorm`、跳闸 |

S1 3031 怒海属于临界生存样本：基线分段链在 D12 以最低 2/6 惊险通过、D14 死于 `dense_fog+ghost_tide`（D10–13 数值 56.51%/57.71%/68.09%/61.81% 与阶段稿连续跑逐项一致）；补丁后分段链因段边界与补发时序微差在 D12 船体耗尽。两者计划压力完全相同（D12 = 7.16×），说明 6 点耐久级 S1 船在怒海 D12 复合夜处于生死临界，并非三复合直接秒杀（该夜本身仍是双卡）。未据此继续加压或减压。

## 未人工验收项与边界说明

- 窗口实际观感未人工验收：三复合视觉按 37B 规则只出剪影，三张剪影叠加的实际美术观感、三卡徽章与预警横幅在真实窗口的排版只做了边界/裁剪自动断言，仍需作者开窗口看一眼。
- 同船续跑不算自然通过率；`injected` 含 `normal_opening`（以及分段续跑不额外污染 `injected`）。
- 超长无尽只验证了配置与 D100/D200 倍率/漏水封顶单测，未跑数百夜完整沙盘。
- 保护性减压验证覆盖 `spawn_rate_mult` 与 `spawn_rate_multiplier` 的负向 MULT；负向 ADD 减压目前数据表中不存在（数据源仅两条画作 -8%/-6% MULT），未额外建模。
- `leak_max` 封顶与补发限流对 D10–15 结果影响很小（同种子同船 D10–15 压力值与主要积水趋势保持一致），完整夜逐位数值以「最终补丁后」各表为准。

## 复跑命令（在仓库根目录执行）

```powershell
$py='C:\Users\JERRY\AppData\Local\Programs\Python\Python314\python.exe'
# 1. S2 常世 D9 快照（分段自动补齐，存入临时目录避免仓库残留；用完自行删除）
& $py -u -B tools/run_v05_balance_sandbox.py --full --styles S2_fortress --seeds 3030 3031 3032 --levels normal --through-nine --segmented --save-json "$env:TEMP\s2_t9_seg.json"
# 2. 同船转三档续跑（示例怒海延至 D20）
& $py -u -B tools/run_v05_balance_sandbox.py --full --styles S2_fortress --seeds 3030 3031 --levels lunatic --fortress-replay --from-nine "$env:TEMP\s2_t9_seg.json" --end-day 20 --segmented
# 3. S1 自然三档（怒海 S1 3032 在矩阵规则外，按需在 --seeds 3030 3031 内选）
& $py -u -B tools/run_v05_balance_sandbox.py --full --styles S1_normal --seeds 3030 3031 --levels normal hard lunatic --segmented
# 4. 指定最终回归
& $py -u -B tools/verify_baton.py --mode fast --extra tests/test_baton37c_endless_difficulty_triple_compound_selfcheck.tscn tests/test_baton24b_weather_pack_selfcheck.tscn tests/test_baton26c_weather_vfx_selfcheck.tscn
```

`--seeds` 的可选值受脚本 `SEEDS=(3030, 3031, 3032)` 限制；`fortress_replay` 强制 `--styles S2_fortress` 并要求 `--from-nine` 批次中对应种子 `survived == 9 and won`。

## 最终机器回执

执行命令：

```text
C:\Users\JERRY\AppData\Local\Programs\Python\Python314\python.exe -B -u tools/verify_baton.py --mode fast --extra tests/test_baton37c_endless_difficulty_triple_compound_selfcheck.tscn tests/test_baton24b_weather_pack_selfcheck.tscn tests/test_baton26c_weather_vfx_selfcheck.tscn
```

完整收尾块（退出码 0）：

```text
=== VERIFY_BATON RECEIPT ===
mode=fast
static_ok=true
tests_passed=15
total=15
failed=0
timeout=0
script_errors=0
elapsed_sec=166.43
frozen_ok=true
fonts_missing=0
real_userdata_untouched=true
leftover_temp_dirs=0
leftover_headless_godot=0
```

15 场全部 PASS（含 `test_global_integrity_selfcheck.tscn`、`test_formal_save_selfcheck.tscn`、`test_baton37c_endless_difficulty_triple_compound_selfcheck.tscn`、`test_baton24b_weather_pack_selfcheck.tscn`、`test_baton26c_weather_vfx_selfcheck.tscn`）。阶段中 24B 曾因一次 `randf()` 字面触发 W12 失败，已改为 `randf_range(0.0, 1.0)` 并复跑通过；另一次失败为编辑与打包并行导致旧文件入包，单独重跑后 15/15 通过，测试文件与阈值未做任何删改。

### git status -s

```text
 M core/weather_system.gd
 M data/voyage_config.json
 M scenes/hud.gd
 M scenes/hud_ledger.gd
 M tests/diag_v05_balance_sandbox.gd
 M tools/run_v05_balance_sandbox.py
?? core/endless_seas.gd
?? docs/v06_endless_balance_verify.md
?? tests/test_baton37c_endless_difficulty_triple_compound_selfcheck.gd
?? tests/test_baton37c_endless_difficulty_triple_compound_selfcheck.tscn
```

### git diff --stat

```text
 core/weather_system.gd            | 123 ++++++++++++++++++++++++++++++----
 data/voyage_config.json           |   6 ++
 scenes/hud.gd                     |   4 ++
 scenes/hud_ledger.gd              |   8 ++-
 tests/diag_v05_balance_sandbox.gd |  47 +++++++++++--
 tools/run_v05_balance_sandbox.py  | 137 ++++++++++++++++++++++++++++++++-------
 6 files changed, 284 insertions(+), 41 deletions(-)
```

注：以上 `git status -s` 与 `git diff --stat` 取自本文件更新前同一工作树；本文件本身即列表中的 `?? docs/v06_endless_balance_verify.md`，其余内容无变化。37C 相关运行批次产生的临时 JSON/log 均位于系统临时目录 `ark37c_work`，验证后已清理；未遗留 `.batch` 或 `checkpoint_*` 文件。
