# TouhouArk v0.5｜事件池与 35 人扩容审计

## 总策划速览摘要

基线 `v0.5-crew-and-events` · `8218f31` · 只读。以下概率是指定阵容和扩建路径下的计算值。详细口径、来源及待核实项见各节。

1. **先修探查选池。** 80 张覆盖 80/210 对（38.10%），21 人无孤岛。但无冷却的首次探查人人都有优先级 15 的个人日常，优先级 0 的双人卡全部出局。建议在混池排序前分流，保留单人派出。
2. **先决定满员时是否照抽。** 主情景 D4–7 只有三次招募曝光，D6 满位。蕾米莉亚任船长时 D7 结束显式配对从 20.00% 降至 10.30%。灵梦任船长时，同窗口刷到魔理沙从 24.29% 降至 18.56%。
3. **14 人全挤在 D4–7**，按日 1/3/7/3。D7、D8 高优先级可能连续截断新增卡。建议保留剧情日，招募内部试行一席亲和、其余普通抽取，明确是否跨优先级。
4. **218 包、319 个不同事件 ID**，12 包达 350 行。最紧包按门禁计 482 行，只剩 18 行。157 个选项去提示后只加废料，宜优先分化。四类结构出场最少的是灵乌路空（14 张）。
5. **先补阵营再用亲和。** 现役羁绊 27 组，抢修速度共 12 档。新人 12 人空标签，全部缺默认朝向，需确认船长资格和五态朝向。
6. **只取筛出的 56 JSON 与 98 PNG。** 图片尺寸均符合，清单预计增 84 个精灵、14 张事件图。四套字体各缺 22 个可见字，全值各缺 28 字，需联动哈希门禁。
7. **测试按数量和行为分开处理。** 76 套静态扫描见第六节。后续先做混池与招募回归，再同步数量，保留旧档单卡恢复路径。

## 一　事件库存与实际曝光

统计单位为 data/events 下 JSON 的 cards 数组元素，按 pool 分组。文件数各行去重。下表的权重、优先级、冷却均为「值×卡数」。

| 池 | 文件 | 卡 | priority | weight | cooldown_days | unique_per_run真 |
| --- | --- | --- | --- | --- | --- | --- |
| day_start | 115 | 118 | 15×118 | 35×108, 2×5, 40×3, 25×1, 22×1 | 4×109, 0×5, 3×3, 2×1 | 16 |
| dispatch_duo | 11 | 80 | 0×80 | 26×80 | 2×80 | 0 |
| gallery_visit | 3 | 11 | 30×5, 25×3, 10×2, 15×1 | 10×11 | 2×11 | 11 |
| milestone | 23 | 24 | 80×19, 100×3, 85×2 | 100×24 | 3×21, 4×2, 0×1 | 3 |
| salvage | 66 | 86 | 0×83, 5×3 | 25×38, 10×13, 5×13, 30×7, 28×4, 16×3, 3×2, 18×2, 40×1, 1×1, 4×1, 2×1 | 3×36, 4×31, 2×15, 0×3, 1×1 | 25 |

| 直属目录（不递归） | 文件 | 卡 |
| --- | --- | --- |
| data/events/day_start | 5 | 8 |
| data/events/day_start/crew_daily | 110 | 110 |
| data/events/dispatch_duo | 11 | 80 |
| data/events/gallery_visit | 3 | 11 |
| data/events/milestone | 2 | 3 |
| data/events/milestone/crew_unlock | 21 | 21 |
| data/events/salvage | 36 | 56 |
| data/events/salvage/crew_encounters | 30 | 30 |

### 行数风险

按 tests/test_baton23_5_ux_polish_selfcheck.gd:286–295 与 tests/test_m3_events_selfcheck.gd:1433–1445 计入末尾换行产生的空项。列出全部 ≥350 行。按同文件现有最短单卡原排版行数估算续写风险，实际以追加后复测为准。新增独立包不要求挪动旧卡。

| 包 | 物理行 | 门禁行 | 余量 | 估计最短卡 | 续写 |
| --- | --- | --- | --- | --- | --- |
| data/events/salvage/weather_bound_v03_new.json | 481 | 482 | 18 | 107 | 先拆或另开 |
| data/events/dispatch_duo/dispatch_duo_night_01.json | 446 | 447 | 53 | 48 | 复测 |
| data/events/dispatch_duo/dispatch_duo_night_04.json | 446 | 447 | 53 | 48 | 复测 |
| data/events/dispatch_duo/dispatch_duo_night_06.json | 446 | 447 | 53 | 48 | 复测 |
| data/events/gallery_visit/exhibition_visitors.json | 431 | 432 | 68 | 65 | 复测 |
| data/events/salvage/special_meme.json | 404 | 405 | 95 | 96 | 先拆或另开 |
| data/events/dispatch_duo/dispatch_duo_night_02.json | 397 | 398 | 102 | 48 | 复测 |
| data/events/dispatch_duo/dispatch_duo_night_03.json | 397 | 398 | 102 | 48 | 复测 |
| data/events/dispatch_duo/dispatch_duo_night_05.json | 397 | 398 | 102 | 48 | 复测 |
| data/events/gallery_visit/vip_visitors_a.json | 383 | 384 | 116 | 125 | 先拆或另开 |
| data/events/salvage/weather_bound_ext_1.json | 361 | 362 | 138 | 115 | 复测 |
| data/events/salvage/special_oddities_2.json | 356 | 357 | 143 | 108 | 复测 |

### 条件白名单及日历

core/event_card_registry.gd:30–94、core/event_system.gd:362–455、768–815 行。条件逐条 AND。左为事件级，右为选项级，参数按 JSON 顺序。施工单中的 once_per_run 未实装，实际是 unique_per_run。

| 条件 | 事件 | 选项 | 参数频次（合计） |
| --- | --- | --- | --- |
| min_day | 59 | 0 | 5×21, 3×16, 2×10, 6×5, 8×2, 4×2, 7×1, 10×1, 9×1 |
| max_day | 0 | 0 | — |
| min_scrap | 0 | 180 | 6×58, 10×29, 4×21, 8×19, 5×17, 12×16, 3×10, 9×4, 15×3, 0×1, 18×1, 14×1 |
| min_spirit_jade | 0 | 32 | 1×24, 2×7, 3×1 |
| min_deck_cells | 19 | 0 | 18×8, 12×3, 20×3, 16×2, 30×1, 26×1, 22×1 |
| forecast_has_chip | 17 | 0 | periodic_power_surge×4, periodic_hazard_burst×4, hazard_target_bias×3, stat_modifier×1, crew_vision_limit×1, cold_deck_slip×1, periodic_pump_impairment, algae×1, tide_draft_pressure×1, exposed_roof_inflow×1 |
| has_crew_trait | 0 | 2 | compartment_pump_aura×1, wading_slip_timer×1 |
| has_free_crew_slot | 0 | 21 | —×21 |
| min_block_count | 1 | 0 | pump_1x1, 1×1 |
| crew_onboard | 242 | 5 | koishi×18, flandre×17, nitori×15, remilia×15, satori×14, murasa×14, cirno×13, marisa×13, seija×12, orin×12, reimu×11, sanae×11, koakuma×10, reisen×10, youmu×10, meiling×10, utsuho×9, patchouli×9, sakuya×9, alice×8, tewi×7 |
| crew_not_onboard | 84 | 0 | flandre×7, koishi×7, remilia×7, satori×7, murasa×5, cirno×4, marisa×4, reimu×4, reisen×4, sanae×4, seija×4, youmu×4, patchouli×3, sakuya×3, nitori×3, orin×3, tewi×3, alice×2, koakuma×2, meiling×2, utsuho×2 |
| flag_is | 0 | 1 | unlocked_seawater_filter, True×1 |
| flag_not_set | 35 | 0 | komeiji_sunset_tea_seen×2, scarlet_nightpatrol_seen×2, koishiseija_upsidedown_tea_seen×2, remiliakoishi_teacake_seen×2, satoriflandre_blocks_seen×2, goodapple_seen×2, easter_scarlet_komeiji_banquet_seen×2, declined_alice×1, declined_cirno×1, declined_flandre×1, declined_koakuma×1, declined_koishi×1, declined_marisa×1, declined_meiling×1, declined_murasa×1, declined_nitori×1, declined_orin×1, declined_patchouli×1, declined_reimu×1, declined_reisen×1, declined_remilia×1, declined_sakuya×1, declined_sanae×1, declined_satori×1, declined_seija×1, declined_tewi×1, declined_utsuho×1, declined_youmu×1 |
| min_mounted_artworks | 2 | 0 | 2×2 |
| min_theme_count | 8 | 0 | 2×2, 3×1, journey, 2×1, human_stage, 2×1, dream, 2×1, bonds, 2×1, moment, 2×1 |
| has_gallery_env | 1 | 0 | upper_gallery×1 |
| has_exhibition_resonance | 1 | 0 | three_arts×1 |

每格为与日段相交的不同卡数，括号内是逐日可过天数门的库存。D10 后无更晚变化时只列 D10。暂不套阵容、天气、资源、冷却及入口，不能当作出场概率。

| 池 | D1–3 | D4–7 | D8–9 | D10+ |
| --- | --- | --- | --- | --- |
| day_start | 118 (110/112/118) | 118 (118/118/118/118) | 118 (118/118) | 118 (118) |
| dispatch_duo | 80 (80/80/80) | 80 (80/80/80/80) | 80 (80/80) | 80 (80) |
| gallery_visit | 0 (0/0/0) | 11 (0/11/11/11) | 11 (11/11) | 11 (11) |
| milestone | 6 (0/1/6) | 20 (6/15/19/20) | 23 (22/23) | 24 (24) |
| salvage | 82 (70/77/82) | 86 (84/85/86/86) | 86 (86/86) | 86 (86) |

标准九日局仅按日期已不可达的卡为 milestone_recruit_tewi 。在船要求至少四人的高门槛卡如下。

| 卡 | 在船数 | 组合 | 另需旗标未置 |
| --- | --- | --- | --- |
| daily_group_inverted_ball | 4 | seija, koishi, flandre, koakuma | — |
| daily_group_komeiji_sunset_tea | 4 | satori, koishi, orin, utsuho | komeiji_sunset_tea_seen |
| daily_group_komeiji_sunset_tea_b | 4 | satori, koishi, orin, utsuho | komeiji_sunset_tea_seen |
| daily_group_leak_rescue | 4 | reimu, marisa, alice, patchouli | — |
| daily_group_mist_wrong_boat | 4 | reisen, tewi, youmu, cirno | — |
| daily_group_raise_sail | 4 | murasa, sanae, nitori, meiling | — |
| daily_group_scarlet_nightpatrol | 6 | remilia, sakuya, meiling, patchouli, koakuma, flandre | scarlet_nightpatrol_seen |
| daily_group_scarlet_nightpatrol_b | 6 | remilia, sakuya, meiling, patchouli, koakuma, flandre | scarlet_nightpatrol_seen |
| easter_quartet_banquet_a | 4 | remilia, flandre, satori, koishi | easter_scarlet_komeiji_banquet_seen |
| easter_quartet_banquet_b | 4 | remilia, flandre, satori, koishi | easter_scarlet_komeiji_banquet_seen |
| special_quartet_sunset_tea | 4 | remilia, flandre, satori, koishi | — |

若 tewi 未任船长且仅靠当前晨间招募，九日内以下在船门卡不可达： daily_group_mist_wrong_boat, daily_pair_koishitewi_nettrap, daily_pair_nitoritewi_gacha, daily_pair_tewireisen_pitfall, daily_solo_tewi_lucky_haul, daily_trio_prank_chaos_trio, daily_trio_slacker_awning 。同卡在船与不在船相撞或日期反转的命中为 — 。六人组合至少需五名同伴，即 32 列。若每次晨间均有里程碑，普通晨间自动曝光全空，仍可能借探查出现，但唯一卡与写旗标卡会被挡。

打捞入口见 scenes/m2_sandbox.gd:1586–1589、1773–1775。最高优先级组为 salvage_insulated_crate, salvage_crest_wreck, salvage_reef_crate 。对应预报命中且仅一张可用时该卡独占抽取，冷却 2 天。常规档高权重卡为 salvage_floating_crates, salvage_abandoned_supply_raft, salvage_whirlpool_drift_tool_barrel, salvage_tideblown_torii_crossbeam, salvage_kelp_wrapped_hand_pump, salvage_broken_bamboo_raft_jar, salvage_foggy_derelict_fishing_boat, salvage_sunkship_waterproof_tarp_roll 。salvage_floating_crates 无条件、权重 40、冷却 1，次日可回，是首要复现对象。晨间的三张权重 40 卡均唯一且要求四人在船，不构成重复刷屏。分母随条件变化。

### 选项与效果白名单

共 880 选项、 2082 原子效果，含探查原稿。派遣会替换原选项，故这里统计的是编写量。

| 效果 | 次数 | 数值范围 | 正/负/零 |
| --- | --- | --- | --- |
| add_scrap | 450 | -18～45 | 271, 179, 0 |
| add_spirit_jade | 88 | -3～3 | 57, 31, 0 |
| modify_hull | 198 | -2～3 | 129, 69, 0 |
| add_temp_modifier | 411 | -12.0～25.0 | 185, 226, 0 |
| set_flag | 72 | — | — |
| recruit_crew | 21 | — | — |
| emit_toast | 832 | — | — |
| record_guest_visit | 10 | — | — |

旗标写入 komeiji_sunset_tea_seen×8, scarlet_nightpatrol_seen×8, goodapple_seen×8, koishiseija_upsidedown_tea_seen×6, remiliakoishi_teacake_seen×6, satoriflandre_blocks_seen×6, easter_scarlet_komeiji_banquet_seen×6, unlocked_seawater_filter×2, declined_alice×1, declined_cirno×1, declined_flandre×1, declined_koakuma×1, declined_koishi×1, declined_marisa×1, declined_meiling×1, declined_murasa×1, declined_nitori×1, declined_orin×1, declined_patchouli×1, declined_reimu×1, declined_reisen×1, declined_remilia×1, declined_sakuya×1, declined_sanae×1, declined_satori×1, declined_seija×1, declined_tewi×1, declined_utsuho×1, declined_youmu×1, unlocked_big_fat_fish_pot×1

| target | stat_key | op | 次数 | value | duration_days |
| --- | --- | --- | --- | --- | --- |
| flood | dawn_drain_ratio | ADD | 1 | 0.15～0.15 | 1×1 |
| flood | leak_inflow_rate | MULT | 97 | -0.3～0.15 | 1×85, 2×10, 3×1, 5×1 |
| flood | power_trip_threshold_pct | ADD | 69 | -12.0～25.0 | 1×53, 2×14, 3×1, 5×1 |
| flood | pump_efficiency | ADD | 114 | -0.12～0.4 | 1×107, 2×5, 3×2 |
| flood | pump_efficiency | MULT | 9 | -0.15～0.35 | 1×7, 2×1, 5×1 |
| hazard | repair_seconds | ADD | 119 | -0.5～0.4 | 1×109, 2×7, 3×2, 5×1 |
| hazard | spawn_rate_multiplier | MULT | 2 | 0.15～0.15 | 1×2 |

| 去提示后收益组合（按方向，前十） | 次数 | 占比 |
| --- | --- | --- |
| 仅提示或空 | 188 | 21.4% |
| add_scrap+ | 157 | 17.8% |
| modify_hull+ | 49 | 5.6% |
| add_scrap+, modify_hull− | 42 | 4.8% |
| add_scrap−, add_temp_modifier− | 31 | 3.5% |
| add_temp_modifier− | 30 | 3.4% |
| add_scrap−, modify_hull+ | 27 | 3.1% |
| add_scrap−, add_temp_modifier+ | 27 | 3.1% |
| add_temp_modifier+, add_temp_modifier− | 23 | 2.6% |
| add_scrap−, add_spirit_jade−, recruit_crew | 21 | 2.4% |

仅提示项含双人卡的两项占位，勿把占位都计作无收益。优先分化高频资源模板，保留可放弃项。

### 新系统接点

以下结论仅针对事件芯片。通用数值可以间接联动。core/event_card_registry.gd:102–109、696–697 限定临时修饰目标 flood、hazard、captain，操作 ADD、MULT、OVERRIDE。新增 stat_key 仍须核对消费端。画廊四种专属条件另见同文件:48–53、428–440，访客效果只允许 emit_toast、add_scrap、add_temp_modifier、record_guest_visit（95–100、443–465）。

core/hull_tier_system.gd:38–94 及 data/hull_tiers.json， 漂流破木筏 t1_raft, 浮世木船 t2_wood, 铁甲蒸汽堡垒 t3_ironclad 。 按代判定、升代效果未实装。min_deck_cells 只看总列数×2，modify_hull 只改耐久。

core/emergency_item_system.gd:33–82 及 data/emergency_items.json， 铜芯保险丝 copper_fuse, 速干堵漏膏 quick_patch_putty, 回暖炭火盆 thaw_brazier, 镇浪御守符 wave_ward_talisman 。 道具持有、制作、发放、消耗芯片未实装。

data/blocks/fortress 设施可用 min_block_count 查已建数量（core/event_system.gd:401–403）。现有事件及选项实际引用 pump_1x1, 1×1 。未实装设施专有状态及直建效果。

| 设施 | ID | 世代 |
| --- | --- | --- |
| 自动断路匣 | fortress_auto_breaker_1x1 | 2 |
| 自动补漏机 | fortress_auto_patcher_1x1 | 3 |
| 重型蒸汽泵 | fortress_heavy_steam_pump_2x1 | 3 |
| 铁甲撞角 | fortress_ironclad_ram_1x1 | 3 |
| 铁甲防浪闸 | fortress_ironclad_shutter_1x1 | 2 |
| 暖桌茶室 | fortress_kotatsu_tearoom_2x2 | 2 |
| 打捞起吊机 | fortress_salvage_crane_1x2 | 2 |
| 探照灯望楼 | fortress_searchlight_tower_1x2 | 2 |
| 蒸汽排烟囱 | fortress_steam_chimney_1x2 | 3 |
| 蒸汽工坊 | fortress_steam_workshop_2x2 | 3 |

天气以 data/weather_cards.json 的 chips 匹配 type 与可选 params.kind。core/event_system.gd:503–533 先读覆盖，再取预报卡或活动卡。core/weather_system.gd:130–133 返回单卡，勿默认逐张扫描复合预报。按单卡计算，跨天气重复计数。

| 海况 | ID | 对应事件数 | 事件 |
| --- | --- | --- | --- |
| 常规暗涌 | calm_swell | 0 | — |
| 巨浪袭舷 | rogue_wave | 4 | salvage_crest_wreck, salvage_wave_wall_shipyard_tool_basket, salvage_tossed_old_porthole_frame, weather_typhoon_chime_eye |
| 雷暴过载 | thunderstorm | 6 | weather_blizzard_ice_bridge, salvage_insulated_crate, salvage_burnt_kappa_lightning_rod, salvage_red_white_taiko_float, weather_scarlet_mist_mirage, weather_thunder_copper_eels |
| 暗礁刮底 | reef_scrape | 4 | weather_blizzard_ice_bridge, salvage_reef_crate, salvage_grounded_merchant_anchor_chain, salvage_reef_sunken_ship_altar_box |
| 浓雾迷航 | dense_fog | 1 | salvage_dense_fog_buoy_lantern |
| 涡流齐袭 | vortex_surge | 4 | salvage_crest_wreck, salvage_wave_wall_shipyard_tool_basket, salvage_tossed_old_porthole_frame, weather_typhoon_chime_eye |
| 寒潮冻舱 | cold_snap | 1 | salvage_cold_snap_icebox_supplies |
| 浮木缠藻 | driftwood_algae | 1 | salvage_driftwood_algae_raft_bundle |
| 鬼火灵潮 | ghost_tide | 1 | salvage_ghost_tide_torii_box |

core/route_system.gd:221、scenes/m2_sandbox.gd:907–915 先更新航线和预报。按模式或航线 ID 判断、改航线均未实装。min_day=10 只在九日标准局对照下可作晚期近似。访客另受 D5、共享冷却 2 天、基础/扩展配额 2/3 限制（core/event_system.gd:14–20、1445–1544）。

### 角色卡面覆盖

取指定子目录中 speaker_card_id、crew_onboard、crew_not_onboard、dispatch_crew_ids 的现役 ID 并集，每人每卡一次。邂逅中的离船来客算出场。此为可追溯的结构引用，未识别正文昵称、动态船长或画面人物。

| 角色 | ID | crew_daily | crew_encounters | dispatch_duo | gallery_visit | 合计 |
| --- | --- | --- | --- | --- | --- | --- |
| 灵乌路空 | utsuho | 9 | 1 | 4 | 0 | 14 |
| 东风谷早苗 | sanae | 10 | 2 | 4 | 0 | 16 |
| 爱丽丝·玛格特罗伊德 | alice | 8 | 1 | 8 | 0 | 17 |
| 小恶魔 | koakuma | 10 | 1 | 8 | 0 | 19 |
| 红美铃 | meiling | 10 | 1 | 8 | 0 | 19 |
| 十六夜咲夜 | sakuya | 9 | 1 | 8 | 1 | 19 |
| 因幡帝 | tewi | 7 | 2 | 10 | 0 | 19 |
| 火焰猫燐 | orin | 12 | 1 | 7 | 0 | 20 |
| 帕秋莉·诺蕾姬 | patchouli | 9 | 1 | 9 | 1 | 20 |
| 铃仙·优昙华院·因幡 | reisen | 10 | 2 | 9 | 0 | 21 |
| 魂魄妖梦 | youmu | 10 | 2 | 9 | 0 | 21 |
| 雾雨魔理沙 | marisa | 12 | 2 | 7 | 1 | 22 |
| 博丽灵梦 | reimu | 11 | 3 | 8 | 0 | 22 |
| 古明地觉 | satori | 11 | 5 | 6 | 0 | 22 |
| 鬼人正邪 | seija | 12 | 2 | 8 | 0 | 22 |
| 琪露诺 | cirno | 13 | 2 | 8 | 0 | 23 |
| 河城荷取 | nitori | 13 | 2 | 8 | 0 | 23 |
| 芙兰朵露·斯卡雷特 | flandre | 14 | 5 | 6 | 0 | 25 |
| 村纱水蜜 | murasa | 13 | 2 | 9 | 1 | 25 |
| 蕾米莉亚·斯卡雷特 | remilia | 12 | 5 | 9 | 0 | 26 |
| 古明地恋 | koishi | 15 | 5 | 7 | 0 | 27 |

优先补位 灵乌路空, 东风谷早苗, 爱丽丝·玛格特罗伊德 ，尤其是零覆盖列。以下另按入口评估。

## 二　晨间招募与扩容

### 判定顺序

1. 主场景由 project.godot 的 run/main_scene 指向 scenes/m2_sandbox.tscn。scenes/m2_sandbox.gd:134、900–917、1552–1581 在根场景开启自动抽取，SUMMARY 转 DAY 先清派遣与事件日状态，再预报、路线、抽卡。D1 开场无此自动抽，显式 trigger_day_start_event 仍受日上限限制。

2. core/event_system.gd:219–249、573–620 检查模态、每日最多一次自动弹窗。先 milestone，空才 day_start，排除已触发唯一卡、冷却未到、条件不合与今日派遣已开卡。最高 priority 内按 max(weight,1) 整数比例抽。单候选直取，多候选使用种子、日、域与抽序。D2、D5、D9 首次满足的三个剧情优先级 100，一旦漏开可顺延。

3. core/crew_system.gd:929–1007、data/voyage_config.json:3、core/m2_deck_ops.gd:1751–1759、scenes/m2_sandbox.gd:752–755。各层有效列求和， [6, 9, 15, 24, 32, 42, 54] 列各开一同伴位，前 3 档阈值与进度同时乘二。船长不占位。

4. 招募卡要求本人不在船且拒绝旗标未置。空位、奉纳玉和废料是选项门，满员照样能刷。core/event_system.gd:269–304、743–754、798–804 开卡就记冷却，D+冷却天数可重抽。选择再验条件、可招与出生格。暂缓走冷却，拒绝置旗标，接受后受在船门排除。

### 实测门槛与概率

现役来自 data/events/milestone/crew_unlock，增量来自暂存区同层。新卡 min_day 为 6×7, 5×3, 7×3, 4×1 ，全部落在 D4–7。每行门槛末两列费用取首选项。

| 来源 | 事件 | D≥ | 格≥ | 设施 | priority | weight | 冷却 | 玉 | 料 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 旧 | milestone_recruit_cirno | 3 | 0 | — | 80 | 100 | 3 | 1 | 4 |
| 旧 | milestone_recruit_marisa | 3 | 12 | — | 80 | 100 | 3 | 1 | 8 |
| 旧 | milestone_recruit_nitori | 3 | 0 | pump_1x1, 1 | 80 | 100 | 3 | 1 | 8 |
| 旧 | milestone_recruit_reisen | 3 | 12 | — | 80 | 100 | 3 | 1 | 9 |
| 旧 | milestone_recruit_youmu | 3 | 12 | — | 80 | 100 | 3 | 1 | 8 |
| 新 | milestone_recruit_rumia | 4 | 16 | — | 80 | 100 | 3 | 1 | 9 |
| 旧 | milestone_recruit_alice | 5 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 旧 | milestone_recruit_koishi | 5 | 18 | — | 80 | 100 | 3 | 1 | 9 |
| 旧 | milestone_recruit_meiling | 5 | 16 | — | 80 | 100 | 3 | 1 | 9 |
| 旧 | milestone_recruit_orin | 5 | 16 | — | 80 | 100 | 3 | 1 | 9 |
| 旧 | milestone_recruit_reimu | 5 | 20 | — | 80 | 100 | 3 | 1 | 10 |
| 旧 | milestone_recruit_sanae | 5 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 旧 | milestone_recruit_satori | 5 | 20 | — | 80 | 100 | 3 | 1 | 10 |
| 旧 | milestone_recruit_seija | 5 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 新 | milestone_recruit_daiyousei | 5 | 16 | — | 80 | 100 | 3 | 1 | 9 |
| 新 | milestone_recruit_lily_white | 5 | 16 | — | 80 | 100 | 3 | 1 | 9 |
| 新 | milestone_recruit_star_sapphire | 5 | 16 | — | 80 | 100 | 3 | 1 | 9 |
| 旧 | milestone_recruit_flandre | 6 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 旧 | milestone_recruit_koakuma | 6 | 18 | — | 80 | 100 | 3 | 1 | 8 |
| 旧 | milestone_recruit_sakuya | 6 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 旧 | milestone_recruit_utsuho | 6 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 新 | milestone_recruit_chen | 6 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 新 | milestone_recruit_eternity_larva | 6 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 新 | milestone_recruit_letty_whiterock | 6 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 新 | milestone_recruit_luna_child | 6 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 新 | milestone_recruit_mystia | 6 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 新 | milestone_recruit_sunny_milk | 6 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 新 | milestone_recruit_wriggle | 6 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 旧 | milestone_recruit_remilia | 7 | 26 | — | 85 | 100 | 4 | 2 | 14 |
| 新 | milestone_recruit_lunasa_prismriver | 7 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 新 | milestone_recruit_lyrica_prismriver | 7 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 新 | milestone_recruit_merlin_prismriver | 7 | 18 | — | 80 | 100 | 3 | 1 | 10 |
| 旧 | milestone_recruit_murasa | 8 | 30 | — | 85 | 100 | 4 | 2 | 12 |
| 旧 | milestone_recruit_patchouli | 8 | 20 | — | 80 | 100 | 3 | 1 | 12 |
| 旧 | milestone_recruit_tewi | 10 | 22 | — | 80 | 100 | 3 | 1 | 10 |

**条件推演，非玩家遥测。** Python 逐分支穷举加权概率（浮点累计，六组末端概率和误差 < 10⁻⁸），无需抽样误差或复刻随机序列。九日标准局假定存活、每天顺利关窗、开局只有船长、无外源旗标、已有 pump_1x1、资源和出生格充足。D1–9 晨间有效总列情景假设为 [6, 6, 6, 9, 10, 12, 15, 15, 15] ，有位必招，无位暂缓。此为隔离卡池差异的受控输入，不代表初始船型、实际经济或玩家扩建均值。

D7 核心配对依据 reimu → marisa, remilia, seija, remilia → flandre, reimu, sakuya, satori → koishi 。逐日过滤未到日期、列数不足、本人已在船、已开唯一卡和冷却卡，按最高档拆分概率，子分支概率=父分支概率×权重/同档权重和，按是否有位更新阵容与冷却，窗口首次命中才累计。D9 确定剧情直接收束。D3、4、6、7、8 各一张登船卡，D4–7 仅三抽。D6 在 12 列仍为两位，D3、D4 已占满，D6 只能暂缓。D7 若非 remilia 任船长，她以 85 优先级独占；D8 的 murasa 同理。

核心按船长参与的 crew_pair 定义，宽口径另计其参与的任意 tag 或配对首档。按 core/crew_system.gd:923–926、core/synergy_system.gd:120–160 统计人数达标，夜间生效另算。没有假设新羁绊。

| 船长 | 规模 | D6核心 | D6宽 | D7核心 | D7宽 |
| --- | --- | --- | --- | --- | --- |
| reimu | 21 | 40.00% | 100.00% | 100.00% | 100.00% |
| reimu | 35 | 36.00% | 100.00% | 100.00% | 100.00% |
| remilia | 21 | 0.00% | 70.00% | 20.00% | 88.00% |
| remilia | 35 | 0.00% | 76.00% | 10.30% | 85.07% |
| satori | 21 | 0.00% | 0.00% | 0.00% | 100.00% |
| satori | 35 | 0.00% | 0.00% | 0.00% | 100.00% |

独立抽样复核主情景，Python Random 种子 821831，各组 10,000 局。跳过固定剧情，均权同档随机选一。下表为抽样值，决策以穷举表为准。

| 船长 | 规模 | marisa窗口 | D7核心 |
| --- | --- | --- | --- |
| reimu | 21 | 24.48% | 100.00% |
| reimu | 35 | 18.21% | 100.00% |
| remilia | 21 | 27.50% | 20.32% |
| remilia | 35 | 20.04% | 9.70% |
| satori | 21 | 24.48% | 0.00% |
| satori | 35 | 18.21% | 0.00% |

敏感性检验，仅将 D6 晨间提前扩到 15 列，其余不变。第三位可在 D6 招，D7 即使刷到也满员。

| 船长 | 规模 | D6核心 | D6宽 | D7核心 | D7宽 |
| --- | --- | --- | --- | --- | --- |
| reimu | 21 | 48.57% | 100.00% | 48.57% | 100.00% |
| reimu | 35 | 41.12% | 100.00% | 41.12% | 100.00% |
| remilia | 21 | 20.00% | 88.00% | 20.00% | 88.00% |
| remilia | 35 | 11.54% | 86.15% | 11.54% | 86.15% |
| satori | 21 | 7.14% | 35.71% | 7.14% | 35.71% |
| satori | 35 | 4.00% | 20.00% | 4.00% | 20.00% |

每个概率格为 D4–7 至少出现一次 / D1–9 至少出现一次，含暂缓，— 表示尚未入池。列头船长顺序 reimu, remilia, satori ，每对先旧后新。

| 目标 | reimu21 | reimu35 | remilia21 | remilia35 | satori21 | satori35 |
| --- | --- | --- | --- | --- | --- | --- |
| alice | 7.14% / 7.14% | 4.00% / 4.00% | 13.33% / 13.33% | 7.28% / 7.28% | 7.14% / 7.14% | 4.00% / 4.00% |
| cirno | 24.29% / 44.29% | 18.56% / 38.56% | 28.00% / 48.00% | 20.66% / 40.66% | 24.29% / 44.29% | 18.56% / 38.56% |
| flandre | 7.14% / 7.14% | 4.00% / 4.00% | 13.33% / 13.33% | 7.28% / 7.28% | 7.14% / 7.14% | 4.00% / 4.00% |
| koakuma | 7.14% / 7.14% | 4.00% / 4.00% | 13.33% / 13.33% | 7.28% / 7.28% | 7.14% / 7.14% | 4.00% / 4.00% |
| koishi | 7.14% / 7.14% | 4.00% / 4.00% | 13.33% / 13.33% | 7.28% / 7.28% | 7.14% / 7.14% | 4.00% / 4.00% |
| marisa | 24.29% / 44.29% | 18.56% / 38.56% | 28.00% / 48.00% | 20.66% / 40.66% | 24.29% / 44.29% | 18.56% / 38.56% |
| meiling | 7.14% / 7.14% | 4.00% / 4.00% | 13.33% / 13.33% | 7.28% / 7.28% | 7.14% / 7.14% | 4.00% / 4.00% |
| murasa | 0.00% / 100.00% | 0.00% / 100.00% | 0.00% / 100.00% | 0.00% / 100.00% | 0.00% / 100.00% | 0.00% / 100.00% |
| nitori | 24.29% / 44.29% | 18.56% / 38.56% | 28.00% / 48.00% | 20.66% / 40.66% | 24.29% / 44.29% | 18.56% / 38.56% |
| orin | 7.14% / 7.14% | 4.00% / 4.00% | 13.33% / 13.33% | 7.28% / 7.28% | 7.14% / 7.14% | 4.00% / 4.00% |
| patchouli | 0.00% / 0.00% | 0.00% / 0.00% | 0.00% / 0.00% | 0.00% / 0.00% | 0.00% / 0.00% | 0.00% / 0.00% |
| reimu | 0.00% / 0.00% | 0.00% / 0.00% | 13.33% / 13.33% | 7.28% / 7.28% | 7.14% / 7.14% | 4.00% / 4.00% |
| reisen | 24.29% / 44.29% | 18.56% / 38.56% | 28.00% / 48.00% | 20.66% / 40.66% | 24.29% / 44.29% | 18.56% / 38.56% |
| remilia | 100.00% / 100.00% | 100.00% / 100.00% | 0.00% / 0.00% | 0.00% / 0.00% | 100.00% / 100.00% | 100.00% / 100.00% |
| sakuya | 7.14% / 7.14% | 4.00% / 4.00% | 13.33% / 13.33% | 7.28% / 7.28% | 7.14% / 7.14% | 4.00% / 4.00% |
| sanae | 7.14% / 7.14% | 4.00% / 4.00% | 13.33% / 13.33% | 7.28% / 7.28% | 7.14% / 7.14% | 4.00% / 4.00% |
| satori | 7.14% / 7.14% | 4.00% / 4.00% | 13.33% / 13.33% | 7.28% / 7.28% | 0.00% / 0.00% | 0.00% / 0.00% |
| seija | 7.14% / 7.14% | 4.00% / 4.00% | 13.33% / 13.33% | 7.28% / 7.28% | 7.14% / 7.14% | 4.00% / 4.00% |
| tewi | 0.00% / 0.00% | 0.00% / 0.00% | 0.00% / 0.00% | 0.00% / 0.00% | 0.00% / 0.00% | 0.00% / 0.00% |
| utsuho | 7.14% / 7.14% | 4.00% / 4.00% | 13.33% / 13.33% | 7.28% / 7.28% | 7.14% / 7.14% | 4.00% / 4.00% |
| youmu | 24.29% / 44.29% | 18.56% / 38.56% | 28.00% / 48.00% | 20.66% / 40.66% | 24.29% / 44.29% | 18.56% / 38.56% |
| chen | — | 4.00% / 4.00% | — | 7.28% / 7.28% | — | 4.00% / 4.00% |
| daiyousei | — | 4.00% / 4.00% | — | 7.28% / 7.28% | — | 4.00% / 4.00% |
| eternity_larva | — | 4.00% / 4.00% | — | 7.28% / 7.28% | — | 4.00% / 4.00% |
| letty_whiterock | — | 4.00% / 4.00% | — | 7.28% / 7.28% | — | 4.00% / 4.00% |
| lily_white | — | 4.00% / 4.00% | — | 7.28% / 7.28% | — | 4.00% / 4.00% |
| luna_child | — | 4.00% / 4.00% | — | 7.28% / 7.28% | — | 4.00% / 4.00% |
| lunasa_prismriver | — | 0.00% / 0.00% | — | 3.57% / 3.57% | — | 0.00% / 0.00% |
| lyrica_prismriver | — | 0.00% / 0.00% | — | 3.57% / 3.57% | — | 0.00% / 0.00% |
| merlin_prismriver | — | 0.00% / 0.00% | — | 3.57% / 3.57% | — | 0.00% / 0.00% |
| mystia | — | 4.00% / 4.00% | — | 7.28% / 7.28% | — | 4.00% / 4.00% |
| rumia | — | 23.20% / 23.20% | — | 25.82% / 25.82% | — | 23.20% / 23.20% |
| star_sapphire | — | 4.00% / 4.00% | — | 7.28% / 7.28% | — | 4.00% / 4.00% |
| sunny_milk | — | 4.00% / 4.00% | — | 7.28% / 7.28% | — | 4.00% / 4.00% |
| wriggle | — | 4.00% / 4.00% | — | 7.28% / 7.28% | — | 4.00% / 4.00% |

D7 新开的三张在高优先级挡路时即使已过 min_day 也没有抽签机会。首要决策是保留剧情日、处理无位曝光，再决定是否打破 85 档垄断。单改同档权重无法跨档。

### 防稀释方案（均未实装）

共同改动点为 core/event_system.gd:234–249、584–620 的招募分支。按 recruit_crew 效果识别，保留剧情优先。core/save_manager.gd:5、31、61 版本 1 严格相等；core/event_system.gd:977–1079 有事件快照。建议新增字段可缺省、旧单卡照常恢复，避免直接升版拒读旧档。

| 提案 | 改动与界面 | 数据契约及旧档 | 取舍 |
| --- | --- | --- | --- |
| ① 至多三选一 | scenes/event_modal.gd:849–902 复用选项按钮先选人，再显示原卡。scenes/m2_sandbox.gd:1244–1256、1307 接续同一模态 | 沿用原 JSON；候选不放回且排序稳定，只对选定卡记开卡。若可中途保存，快照需候选 ID、阶段及抽序，缺省走旧流程 | 同档不足则缩减。满位或全不可付先说明；另留暂缓，禁止反复重抽 |
| ② 亲和加权 | core/crew_system.gd:923–926 取在船 ID，core/synergy_system.gd:92–107 参考标签与显式配对。沿用原弹窗 | 使用既有 tags 和 required_crew_ids，不增事件字段，派生权重不落盘 | 同档保留正底权重并封顶；12 名空标签需先补阵营，防成熟阵营继续滚大 |
| ③ 组合（建议） | ①界面与②候选源。首席亲和，其余普通不放回；先确认是否允许招募内部跨档 | 可不改 core/event_card_registry.gd；若另设招募分组才扩解析与校验。沿用①快照，不保存派生权重 | 测试只有一人、全满、拒绝、候选失效、读档和重复点击。先保留剧情，85 档可保留一席 |

## 三　双人探查的实际门槛

### 从点击到结算

1. scenes/m2_sandbox.gd:371–378、1256–1299 检查运行中、未恢复、白昼、导航未阻塞、没有事件模态。core/crew_dispatch_system.gd:305–340、473–520、652–705 再验在船同伴、当日未派、工位与总额、结算锁。data/dispatch_config.json 的 slot_steps 在 1/3/5 同伴开 1/2/3 名额，船长不能派，每人一次，三个工位各一次。两人同派异闻探查概率为 0。两人分派不同工位最多只有一抽。

2. core/crew_dispatch_system.gd:732–785 抽废料与增益，组装上下文，默认混用 dispatch_duo 和 day_start。**实际池偏好系数为 1**。data/dispatch_config.json:55–70 未给 dispatch_preferred_pools，core/crew_dispatch_system.gd:154、214–227 用 [] 缺省并写回这个键，774–777 的 has 分支取空数组，跳过偏好双人池的后备赋值。配置 source_pools 的 day_start 不能据以认定双人池没接线。没有额外掷骰决定是否讲故事。

3. core/event_system.gd:1329–1340、1096–1143、1194–1242 检查模态与冻结，按 ID 去重，非空 dispatch_crew_ids 必须含派出者。排除唯一卡、任一选项含 set_flag 或 recruit_crew、当天已开、冷却、条件失败或无合法选项。全空回查日常，再空给 fallback。

4. 同文件:1245–1306、1144–1163 仅保留首个非空层，依次为名单命中或本人在船条件、本人发言、其他在船关联、通用。层内再取最高 priority。双人 0 对日常 15，后者只要同层有一张，双人全部淘汰。

5. 同文件:1119–1120、1164–1191、1341–1359 仅幸存卡按 max(原权重,1) × 个人相关系数（通常 2，fit_tier≥3 为 3，无关 1）× 显式偏好池 4（现配置未命中） × 双方均在船 3.5 抽取，不满足后两项各用 1。另一人允许是船长，也可不在船。

6. 同文件:1360–1405、333–358 以单确认覆盖原选项，写两份今日记录和冷却，确认给废料。core/crew_dispatch_system.gd:786–830 成功或回退才施加增益，回退直接给废料，失败退回。

### 组合与折损

80 卡全为两个不同名单成员，条件与选项条件均空，无同工位、天气、日期、crew_onboard 硬门。均非唯一，冷却 2、权重 26。实际不同无序对 80 ，占 210 对的 38.10% ，无孤岛。下表每对只在字典序较前一行列出，度数含反向。

| 同伴 | 度数 | 后续搭档 | 初次必挡的单人卡 |
| --- | --- | --- | --- |
| alice | 8 | cirno, koakuma, murasa, remilia, sakuya, sanae, tewi, utsuho | daily_solo_alice_night_mending |
| cirno | 8 | koakuma, marisa, meiling, orin, reisen, remilia, satori | daily_cirno_ice_seal |
| flandre | 6 | koakuma, murasa, patchouli, reisen, sanae, tewi | daily_flandre_prism_lamp, daily_solo_flandre_prism_lamp |
| koakuma | 8 | murasa, nitori, reimu, seija, tewi | daily_solo_koakuma_inventory |
| koishi | 7 | marisa, meiling, nitori, patchouli, remilia, sakuya, youmu | daily_koishi_hat_stowaway, daily_solo_koishi_fishing |
| marisa | 7 | murasa, reisen, remilia, tewi, utsuho | day_marisa_borrowed_stash |
| meiling | 8 | murasa, nitori, patchouli, reimu, tewi, youmu | daily_solo_meiling_gate_nap |
| murasa | 9 | patchouli, sakuya, satori, tewi | daily_murasa_hull_tap |
| nitori | 8 | orin, patchouli, remilia, sakuya, seija | day_nitori_cucumber_overclock |
| orin | 7 | reimu, reisen, remilia, sakuya, youmu | daily_orin_cat_cart_haul |
| patchouli | 9 | reimu, reisen, seija, tewi | daily_solo_patchouli_damp_tea |
| reimu | 8 | reisen, sakuya, satori, youmu | daily_reimu_coin_box |
| reisen | 9 | sanae, seija, youmu | daily_reisen_eientei_med |
| remilia | 9 | sanae, seija, youmu | daily_remilia_fate_tea |
| sakuya | 8 | satori, tewi | daily_solo_sakuya_rust_knives |
| sanae | 4 | — | daily_sanae_wind_miracle |
| satori | 6 | seija, utsuho | daily_satori_mind_read |
| seija | 8 | tewi, youmu | daily_seija_reverse_mod |
| tewi | 10 | youmu | daily_solo_tewi_lucky_haul |
| utsuho | 4 | youmu | daily_solo_okuu_sun_drying |
| youmu | 9 | — | daily_youmu_wedge_cut |

假设首次探查且此前无日常开卡、无冷却。条件于合法探查，21/21 有双人候选 × 80/80 双人卡安全 × 本人层命中 100% × 最高档幸存 0% = 0%。23 张单人阻挡卡冷却均为 4，且每张至少一个无条件选项。冷却后能否露出取决于仍可用的同层卡。

下表固定船长和一名派出者，无其他人在船，连续每日探查，期间阵容、旗标不变且无额外事件占用。每次一张日常进入 4 日冷却，若同层阻挡数为 1/2/3，首次双人必在第 2/3/4 次；≥4 可循环阻挡。

| 船长 | 首次第2次 | 首次第3次 | 首次第4次 | 循环阻挡 |
| --- | --- | --- | --- | --- |
| reimu | alice, cirno, marisa, murasa, nitori, orin, patchouli, reisen, remilia, sakuya, satori, tewi, utsuho, youmu | flandre, koakuma, koishi, meiling, seija | sanae | — |
| remilia | alice, cirno, koakuma, marisa, meiling, nitori, orin, patchouli, reimu, reisen, sanae, satori, seija, tewi, utsuho, youmu | murasa, sakuya | flandre, koishi | — |
| satori | alice, cirno, koakuma, marisa, meiling, murasa, nitori, patchouli, reimu, reisen, remilia, sakuya, sanae, seija, tewi, youmu | orin, utsuho | flandre, koishi | — |

例如 reimu 带 cirno，首次只有 daily_cirno_ice_seal 拦截，次日合法再探 1×1×1×1=100% 双人，8 对均无在船搭档，单张 12.5%。若每局只探一次且满足首次条件，十局零次是必然；没有玩家工位选择、换人及冷却轨迹，无法推出全体玩家十局发生率。

### 保底提案（未实装）

在 core/event_system.gd:1144 之前从安全集合另取双人子集，有在船搭档则优先该子集，否则保留普通通道。若需保护个人日常，首次未中后下一次合法且有双人候选时强制。在 core/event_system.gd:1392–1404 实际打开普通探查后累计，成功双人后清零，空池不清，失败不计。计数随事件快照可选持久化，旧档默认零。

复用原触发、确认、增益、锁与当天记录，不二次弹窗，不占晨间额度、不调用打捞。保留跨入口去重，避免同日重复结算。若要求真实双人同工位，须另改工位容量、双选界面、两人名额事务和读档，超出本提案。35 人若只增登船卡，覆盖率降到 13.45%，新增 14 人均没有名单卡，保底也无法凭空产生组合。

## 四　羁绊与增量卡带

### 现役羁绊

data/synergies 共 27 张， crew_pair×15, tag×12 。按不同卡和全部档位分列，区间覆盖各卡所有档位的单次值，不累计同一张的多个档位。

| stat_key | op | 卡数 | 档次 | 全范围 | 各卡逐档值 |
| --- | --- | --- | --- | --- | --- |
| crew.repair_speed | MULT | 9 | 12 | 0.02～0.08 | pair_marialice=0.02, pair_reimari=0.02, pair_reimuseija=0.03, pair_remiflan=0.02, pair_remisaku=0.02, pair_sakuyoumu=0.03, pair_youreisen=0.03, tag_playable_cast=0.03/0.05/0.08, tag_scarlet_mist=0.03/0.05 |
| crew.reset_seconds | MULT | 6 | 7 | -0.08～-0.03 | pair_meisaku=-0.03, pair_sakuyoumu=-0.03, pair_youreisen=-0.04, tag_eientei=-0.04, tag_mansion_sisters=-0.05/-0.08, tag_scarlet_library=-0.05 |
| crew.move_speed | MULT | 4 | 7 | 0.01～0.05 | pair_maripatchy=0.02, pair_reimari=0.01, tag_playable_cast=0.02/0.03/0.05, tag_scarlet_mist=0.02/0.03 |
| power_trip_threshold_pct | ADD | 4 | 7 | 1～6 | pair_orinku=2, pair_reiremi=1, tag_chireiden=2/4/6, tag_mansion_sisters=3/5 |
| leak_inflow_rate | MULT | 4 | 4 | -0.05～-0.02 | pair_reiremi=-0.02, pair_reisanae=-0.02, pair_remiflan=-0.04, tag_shrine_miko=-0.05 |
| scrap_daily_bonus | ADD | 3 | 5 | 1～3 | pair_maripatchy=1, pair_reisentei=1, tag_scarlet_mansion=1/2/3 |
| power_trip_delay_seconds | ADD | 3 | 5 | 0.8～3.0 | pair_meisaku=1.0, pair_reisanae=0.8, tag_scarlet_mansion=1.0/2.0/3.0 |
| hull_damage_taken_mult | MULT | 3 | 5 | -0.09～-0.03 | pair_remisaku=-0.03, tag_chireiden=-0.04/-0.06/-0.09, tag_eientei=-0.05 |
| inflow | MULT | 3 | 4 | -0.08～-0.03 | pair_satorikoishi=-0.03, tag_outcast_abyss=-0.05/-0.08, tag_youkai_mountain=-0.04 |
| scrap_gain_mult | MULT | 2 | 3 | 0.03～0.09 | pair_marialice=0.03, tag_three_witches=0.05/0.09 |
| pump_efficiency | MULT | 2 | 3 | 0.03～0.08 | pair_orinku=0.03, tag_water_affinity=0.05/0.08 |
| power_surge_trip_chance | ADD | 2 | 3 | -0.18～-0.1 | pair_patchyalice=-0.1, tag_three_witches=-0.1/-0.18 |
| scrap_cost_mult | MULT | 2 | 2 | -0.05～-0.03 | pair_patchyalice=-0.03, tag_scarlet_library=-0.05 |
| crew.bail_speed | MULT | 2 | 3 | 0.03～0.08 | pair_reimuseija=0.03, tag_water_affinity=0.05/0.08 |
| hull_damage_evade_chance | ADD | 1 | 1 | 0.04～0.04 | pair_reisentei=0.04 |
| dawn_drain_ratio | ADD | 1 | 1 | 0.03～0.03 | tag_shrine_miko=0.03 |

抢修速度档次最多。跳闸阈值与合闸耗时各 7 档，叠加事件、专武后留意边际损失。core/flood_system.gd:53–55、2243–2265 限制 20–80，雷暴上限 60。core/crew_traits.gd:854–859 限有效速度 0.25–3.0、复电至少 0.5 秒。命中上限须结合实际配装，不能凭频次断言。

优先评估只有一档的 dawn_drain_ratio 与 hull_damage_evade_chance。power_auto_reset_per_day、hull_daily_first_damage_mult 在 core/artwork_card_registry.gd:12–33 有用例而现役羁绊空白，仍须验证羁绊写入与消费范围。施工单所提新阵营均属拟议，暂存区本批未提供这些羁绊。

### 暂存区范围与字段差异

只读根 E:\TouhouArk_ArtStaging\wave2_pool 。实际递归 267 JSON、 396 PNG，含历史、备份与其他事件。按 data/crew 文件主名减现役，再以 card_id、required_crew_onboard、speaker_card_id 回连，每类 14 张。禁止将整棵目录作为本批。

| 层 | 新批共同键 | 缺现役共有键 | 新批独有键（现役全体未见） |
| --- | --- | --- | --- |
| 船员 | art_key, id, is_default_captain, name, palette, recruit_rule, role_summary, role_tags, short_tag, stats, tags, title, traits, visual_scale | sprite_default_facing | — |
| stats | bail_rate_mult, breaker_reset_sec, move_speed_mult, repair_rate_mult | — | — |
| 进化 | card_id, signature_evolution | — | — |
| signature_evolution | add_or_replace_traits, evolution_name, evolution_summary, remove_trait_types, required_block_id | — | — |
| 专武 | art_key, blocks_water, build_tab, category, color, cost, description, display_name, id, max_per_ship, name, note, passable, passive_modifiers, required_crew_onboard, required_flag, short_name, size, speed_multiplier, spirit_jade_cost, unlock_quote | — | — |
| 登船 | body, conditions, cooldown_days, id, illustration_key, options, pool, priority, speaker_card_id, title, unique_per_run, weight | — | — |
| 选项 | conditions, effect_hint, effects, hide_if_locked, id, label | — | — |

现役 21 人均有 sprite_default_facing，新 14 全缺，按 core/crew_card_registry.gd:130–147、171–176、277–280 回退 right。五态真实朝向待核实，不能凭默认值认定贴图正确。role_tags 均为 companion，但 playable_captain 缺省 true，仍进入船长选择。需确认是否开放全员。

core/crew_traits.gd:13–21、100–192 与 core/crew_forms.gd:9–35。逐卡对照基础和进化。

| 已实装类型 | 基础次数 | 进化次数 |
| --- | --- | --- |
| compartment_pump_aura | 2 | 2 |
| wading_slip_timer | 0 | 0 |
| compartment_stat_aura | 13 | 15 |
| flood_wade_immunity | 1 | 1 |
| repair_streak_haste | 4 | 4 |
| crisis_surge | 2 | 2 |
| power_guardian | 1 | 1 |
| dry_work_bonus | 4 | 4 |
| water_phobia_slow | 1 | 1 |

末列列出未通过的静态检查，— 为无异常。检查 ID 链、进化引用、费用入口所在首项招募对象、拒绝标志、格数一致、事件池与旧 ID 冲突、条件效果白名单、特性类型与主要参数。

| ID | 船员 | tags | 基础traits | 进化名 | 新增或替换traits | 异常 |
| --- | --- | --- | --- | --- | --- | --- |
| chen | 橙 | [] | water_phobia_slow, dry_work_bonus | 双尾猫步疾风 | water_phobia_slow, dry_work_bonus | — |
| daiyousei | 大妖精 | ['scarlet_mist'] | compartment_pump_aura, compartment_stat_aura | 雾湖荷叶甘露阵 | compartment_pump_aura, compartment_stat_aura | — |
| eternity_larva | 爱塔妮缇·拉尔瓦 | [] | flood_wade_immunity, compartment_stat_aura | 常夜凤蝶封水翼 | flood_wade_immunity, compartment_stat_aura, compartment_stat_aura | — |
| letty_whiterock | 蕾蒂·霍瓦特洛克 | [] | dry_work_bonus, compartment_stat_aura | 凛冬永霜封舱 | dry_work_bonus, compartment_stat_aura | — |
| lily_white | 莉莉白 | [] | compartment_pump_aura, dry_work_bonus | 报春花开万物资生 | compartment_pump_aura, dry_work_bonus | — |
| luna_child | 露娜·切路德 | [] | repair_streak_haste, compartment_stat_aura | 月影无声大静谧 | repair_streak_haste, compartment_stat_aura | — |
| lunasa_prismriver | 露娜萨·普莉兹姆利巴 | [] | compartment_stat_aura, compartment_stat_aura | 寂静弦月安魂曲 | compartment_stat_aura, compartment_stat_aura | — |
| lyrica_prismriver | 莉莉卡·普莉兹姆利巴 | [] | repair_streak_haste, compartment_stat_aura | 疾走键盘即兴曲 | repair_streak_haste, compartment_stat_aura | — |
| merlin_prismriver | 梅露兰·普莉兹姆利巴 | [] | crisis_surge, compartment_stat_aura | 高亢号令破浪进行曲 | crisis_surge, compartment_stat_aura | — |
| mystia | 米斯蒂娅·萝蕾拉 | [] | crisis_surge, compartment_stat_aura | 夜雀镇魂曲 | crisis_surge, compartment_stat_aura | — |
| rumia | 露米娅 | ['scarlet_mist'] | power_guardian, compartment_stat_aura | 宵暗永夜回路 | power_guardian, compartment_stat_aura | — |
| star_sapphire | 斯塔·萨菲亚 | [] | compartment_stat_aura, compartment_stat_aura | 星图引航大探漏阵 | compartment_stat_aura, compartment_stat_aura | — |
| sunny_milk | 桑尼·米尔克 | [] | dry_work_bonus, repair_streak_haste | 三色虹光折射阵 | dry_work_bonus, repair_streak_haste, compartment_stat_aura | — |
| wriggle | 莉格露·奈特巴格 | [] | compartment_stat_aura, repair_streak_haste | 百万虫群补漏夜 | compartment_stat_aura, repair_streak_haste | — |

只有露米娅和大妖精带 scarlet_mist。12 个空标签不能靠现有标签形成羁绊。每人四文件如下，按暂存区相对路径。登船费用及条件见第二节。

| 船员 | 进化 | 专武 | 登船 |
| --- | --- | --- | --- |
| data/crew/chen.json | data/crew_evolutions/chen.json | data/blocks/signature/chen_cat_paw_bell_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_chen.json |
| data/crew/daiyousei.json | data/crew_evolutions/daiyousei.json | data/blocks/signature/daiyousei_lotus_umbrella_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_daiyousei.json |
| data/crew/eternity_larva.json | data/crew_evolutions/eternity_larva.json | data/blocks/signature/eternity_larva_butterfly_lamp_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_eternity_larva.json |
| data/crew/letty_whiterock.json | data/crew_evolutions/letty_whiterock.json | data/blocks/signature/letty_whiterock_frost_lantern_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_letty_whiterock.json |
| data/crew/lily_white.json | data/crew_evolutions/lily_white.json | data/blocks/signature/lily_white_spring_bell_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_lily_white.json |
| data/crew/luna_child.json | data/crew_evolutions/luna_child.json | data/blocks/signature/luna_child_moon_bell_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_luna_child.json |
| data/crew/lunasa_prismriver.json | data/crew_evolutions/lunasa_prismriver.json | data/blocks/signature/lunasa_prismriver_violin_lamp_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_lunasa_prismriver.json |
| data/crew/lyrica_prismriver.json | data/crew_evolutions/lyrica_prismriver.json | data/blocks/signature/lyrica_prismriver_keyboard_lamp_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_lyrica_prismriver.json |
| data/crew/merlin_prismriver.json | data/crew_evolutions/merlin_prismriver.json | data/blocks/signature/merlin_prismriver_trumpet_lamp_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_merlin_prismriver.json |
| data/crew/mystia.json | data/crew_evolutions/mystia.json | data/blocks/signature/mystia_sparrow_bell_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_mystia.json |
| data/crew/rumia.json | data/crew_evolutions/rumia.json | data/blocks/signature/rumia_dark_lantern_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_rumia.json |
| data/crew/star_sapphire.json | data/crew_evolutions/star_sapphire.json | data/blocks/signature/star_sapphire_star_compass_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_star_sapphire.json |
| data/crew/sunny_milk.json | data/crew_evolutions/sunny_milk.json | data/blocks/signature/sunny_milk_prism_lamp_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_sunny_milk.json |
| data/crew/wriggle.json | data/crew_evolutions/wriggle.json | data/blocks/signature/wriggle_firefly_jar_1x1.json | data/events/milestone/crew_unlock/milestone_recruit_wriggle.json |

core/card_loader.gd:6–13 支持单体与包。entities/blocks/block_catalog.gd:27–61、226、279–282 归入 special，required_hull_tier 缺省 1，core/grid_model.gd:398 执行代际门。scenes/hud.gd:711–722 为通用、堡垒、船员三页。现役专武也全部缺代际字段。新卡与现役 1×1 数组规格中的 9 张同价，若策划要限制世代必须另行显式配置。

| 所有者 | 专武 | 尺寸 | build_tab | 世代原值 | 料/玉 | 限量 | passive_modifiers |
| --- | --- | --- | --- | --- | --- | --- | --- |
| chen | 猫爪铃铛灯 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment crew.move_speed MULT 0.1 |
| daiyousei | 雾湖荷叶伞架 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.leak_inflow_rate MULT -0.12 |
| eternity_larva | 常夜蝶翼灯 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.leak_inflow_rate MULT -0.12 |
| letty_whiterock | 寒霜冰晶灯座 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.leak_inflow_rate MULT -0.12 |
| lily_white | 报春花铃灯 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.pump_efficiency MULT 0.12 |
| luna_child | 月牙静音铃灯 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.leak_inflow_rate MULT -0.12 |
| lunasa_prismriver | 月弦提琴灯架 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.leak_inflow_rate MULT -0.12 |
| lyrica_prismriver | 彩键琴灯箱 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.leak_inflow_rate MULT -0.1 |
| merlin_prismriver | 小号喇叭音灯 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.pump_efficiency MULT 0.12 |
| mystia | 夜雀报时音铃灯 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.pump_efficiency MULT 0.12 |
| rumia | 宵暗遮光提灯 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.power_trip_threshold_pct ADD 12 |
| star_sapphire | 星光罗盘探漏灯 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.leak_inflow_rate MULT -0.12 |
| sunny_milk | 三色棱镜折光灯 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.pump_efficiency MULT 0.12 |
| wriggle | 萤火虫笼补漏灯 | [1, 1] | special | 缺省 | 12/1 | 1 | compartment flood.leak_inflow_rate MULT -0.12 |

被动的 target 与 stat_key 组合在现役专武中未见的有 — 。静态通过不保证进化后叠加效果或 UI 排版。

### PNG 与 data/art_manifest.json 拟增映射

按 PNG 签名及 IHDR 大端宽高核对，源为暂存根拼接下表去掉 res:// 的路径，沿用现役 meiling_idle、evt_crew_reimu_arrival 等目录规则。sprites 行是 texture 字段，另需沿用同类对象的 grid_span、scale、anchor、z_index。实测 (128, 128)×84, (800, 450)×14 ，已有文件或键冲突 0 。未导入、未判画面。

| 角色 | 分区 | 键 | 拟目标 | 宽×高 | 冲突 |
| --- | --- | --- | --- | --- | --- |
| chen | sprites | chen_idle | res://assets/sprites/crew/chen/chen_idle.png | 128×128 | 否 |
| chen | sprites | chen_walk | res://assets/sprites/crew/chen/chen_walk.png | 128×128 | 否 |
| chen | sprites | chen_work | res://assets/sprites/crew/chen/chen_work.png | 128×128 | 否 |
| chen | sprites | chen_bail | res://assets/sprites/crew/chen/chen_bail.png | 128×128 | 否 |
| chen | sprites | chen_panic | res://assets/sprites/crew/chen/chen_panic.png | 128×128 | 否 |
| chen | sprites | chen_cat_paw_bell_1x1 | res://assets/sprites/blocks/signature/chen_cat_paw_bell_1x1.png | 128×128 | 否 |
| chen | event_illustrations | evt_crew_chen_arrival | res://assets/sprites/events/evt_crew_chen_arrival.png | 800×450 | 否 |
| daiyousei | sprites | daiyousei_idle | res://assets/sprites/crew/daiyousei/daiyousei_idle.png | 128×128 | 否 |
| daiyousei | sprites | daiyousei_walk | res://assets/sprites/crew/daiyousei/daiyousei_walk.png | 128×128 | 否 |
| daiyousei | sprites | daiyousei_work | res://assets/sprites/crew/daiyousei/daiyousei_work.png | 128×128 | 否 |
| daiyousei | sprites | daiyousei_bail | res://assets/sprites/crew/daiyousei/daiyousei_bail.png | 128×128 | 否 |
| daiyousei | sprites | daiyousei_panic | res://assets/sprites/crew/daiyousei/daiyousei_panic.png | 128×128 | 否 |
| daiyousei | sprites | daiyousei_lotus_umbrella_1x1 | res://assets/sprites/blocks/signature/daiyousei_lotus_umbrella_1x1.png | 128×128 | 否 |
| daiyousei | event_illustrations | evt_crew_daiyousei_arrival | res://assets/sprites/events/evt_crew_daiyousei_arrival.png | 800×450 | 否 |
| eternity_larva | sprites | eternity_larva_idle | res://assets/sprites/crew/eternity_larva/eternity_larva_idle.png | 128×128 | 否 |
| eternity_larva | sprites | eternity_larva_walk | res://assets/sprites/crew/eternity_larva/eternity_larva_walk.png | 128×128 | 否 |
| eternity_larva | sprites | eternity_larva_work | res://assets/sprites/crew/eternity_larva/eternity_larva_work.png | 128×128 | 否 |
| eternity_larva | sprites | eternity_larva_bail | res://assets/sprites/crew/eternity_larva/eternity_larva_bail.png | 128×128 | 否 |
| eternity_larva | sprites | eternity_larva_panic | res://assets/sprites/crew/eternity_larva/eternity_larva_panic.png | 128×128 | 否 |
| eternity_larva | sprites | eternity_larva_butterfly_lamp_1x1 | res://assets/sprites/blocks/signature/eternity_larva_butterfly_lamp_1x1.png | 128×128 | 否 |
| eternity_larva | event_illustrations | evt_crew_eternity_larva_arrival | res://assets/sprites/events/evt_crew_eternity_larva_arrival.png | 800×450 | 否 |
| letty_whiterock | sprites | letty_whiterock_idle | res://assets/sprites/crew/letty_whiterock/letty_whiterock_idle.png | 128×128 | 否 |
| letty_whiterock | sprites | letty_whiterock_walk | res://assets/sprites/crew/letty_whiterock/letty_whiterock_walk.png | 128×128 | 否 |
| letty_whiterock | sprites | letty_whiterock_work | res://assets/sprites/crew/letty_whiterock/letty_whiterock_work.png | 128×128 | 否 |
| letty_whiterock | sprites | letty_whiterock_bail | res://assets/sprites/crew/letty_whiterock/letty_whiterock_bail.png | 128×128 | 否 |
| letty_whiterock | sprites | letty_whiterock_panic | res://assets/sprites/crew/letty_whiterock/letty_whiterock_panic.png | 128×128 | 否 |
| letty_whiterock | sprites | letty_whiterock_frost_lantern_1x1 | res://assets/sprites/blocks/signature/letty_whiterock_frost_lantern_1x1.png | 128×128 | 否 |
| letty_whiterock | event_illustrations | evt_crew_letty_whiterock_arrival | res://assets/sprites/events/evt_crew_letty_whiterock_arrival.png | 800×450 | 否 |
| lily_white | sprites | lily_white_idle | res://assets/sprites/crew/lily_white/lily_white_idle.png | 128×128 | 否 |
| lily_white | sprites | lily_white_walk | res://assets/sprites/crew/lily_white/lily_white_walk.png | 128×128 | 否 |
| lily_white | sprites | lily_white_work | res://assets/sprites/crew/lily_white/lily_white_work.png | 128×128 | 否 |
| lily_white | sprites | lily_white_bail | res://assets/sprites/crew/lily_white/lily_white_bail.png | 128×128 | 否 |
| lily_white | sprites | lily_white_panic | res://assets/sprites/crew/lily_white/lily_white_panic.png | 128×128 | 否 |
| lily_white | sprites | lily_white_spring_bell_1x1 | res://assets/sprites/blocks/signature/lily_white_spring_bell_1x1.png | 128×128 | 否 |
| lily_white | event_illustrations | evt_crew_lily_white_arrival | res://assets/sprites/events/evt_crew_lily_white_arrival.png | 800×450 | 否 |
| luna_child | sprites | luna_child_idle | res://assets/sprites/crew/luna_child/luna_child_idle.png | 128×128 | 否 |
| luna_child | sprites | luna_child_walk | res://assets/sprites/crew/luna_child/luna_child_walk.png | 128×128 | 否 |
| luna_child | sprites | luna_child_work | res://assets/sprites/crew/luna_child/luna_child_work.png | 128×128 | 否 |
| luna_child | sprites | luna_child_bail | res://assets/sprites/crew/luna_child/luna_child_bail.png | 128×128 | 否 |
| luna_child | sprites | luna_child_panic | res://assets/sprites/crew/luna_child/luna_child_panic.png | 128×128 | 否 |
| luna_child | sprites | luna_child_moon_bell_1x1 | res://assets/sprites/blocks/signature/luna_child_moon_bell_1x1.png | 128×128 | 否 |
| luna_child | event_illustrations | evt_crew_luna_child_arrival | res://assets/sprites/events/evt_crew_luna_child_arrival.png | 800×450 | 否 |
| lunasa_prismriver | sprites | lunasa_prismriver_idle | res://assets/sprites/crew/lunasa_prismriver/lunasa_prismriver_idle.png | 128×128 | 否 |
| lunasa_prismriver | sprites | lunasa_prismriver_walk | res://assets/sprites/crew/lunasa_prismriver/lunasa_prismriver_walk.png | 128×128 | 否 |
| lunasa_prismriver | sprites | lunasa_prismriver_work | res://assets/sprites/crew/lunasa_prismriver/lunasa_prismriver_work.png | 128×128 | 否 |
| lunasa_prismriver | sprites | lunasa_prismriver_bail | res://assets/sprites/crew/lunasa_prismriver/lunasa_prismriver_bail.png | 128×128 | 否 |
| lunasa_prismriver | sprites | lunasa_prismriver_panic | res://assets/sprites/crew/lunasa_prismriver/lunasa_prismriver_panic.png | 128×128 | 否 |
| lunasa_prismriver | sprites | lunasa_prismriver_violin_lamp_1x1 | res://assets/sprites/blocks/signature/lunasa_prismriver_violin_lamp_1x1.png | 128×128 | 否 |
| lunasa_prismriver | event_illustrations | evt_crew_lunasa_prismriver_arrival | res://assets/sprites/events/evt_crew_lunasa_prismriver_arrival.png | 800×450 | 否 |
| lyrica_prismriver | sprites | lyrica_prismriver_idle | res://assets/sprites/crew/lyrica_prismriver/lyrica_prismriver_idle.png | 128×128 | 否 |
| lyrica_prismriver | sprites | lyrica_prismriver_walk | res://assets/sprites/crew/lyrica_prismriver/lyrica_prismriver_walk.png | 128×128 | 否 |
| lyrica_prismriver | sprites | lyrica_prismriver_work | res://assets/sprites/crew/lyrica_prismriver/lyrica_prismriver_work.png | 128×128 | 否 |
| lyrica_prismriver | sprites | lyrica_prismriver_bail | res://assets/sprites/crew/lyrica_prismriver/lyrica_prismriver_bail.png | 128×128 | 否 |
| lyrica_prismriver | sprites | lyrica_prismriver_panic | res://assets/sprites/crew/lyrica_prismriver/lyrica_prismriver_panic.png | 128×128 | 否 |
| lyrica_prismriver | sprites | lyrica_prismriver_keyboard_lamp_1x1 | res://assets/sprites/blocks/signature/lyrica_prismriver_keyboard_lamp_1x1.png | 128×128 | 否 |
| lyrica_prismriver | event_illustrations | evt_crew_lyrica_prismriver_arrival | res://assets/sprites/events/evt_crew_lyrica_prismriver_arrival.png | 800×450 | 否 |
| merlin_prismriver | sprites | merlin_prismriver_idle | res://assets/sprites/crew/merlin_prismriver/merlin_prismriver_idle.png | 128×128 | 否 |
| merlin_prismriver | sprites | merlin_prismriver_walk | res://assets/sprites/crew/merlin_prismriver/merlin_prismriver_walk.png | 128×128 | 否 |
| merlin_prismriver | sprites | merlin_prismriver_work | res://assets/sprites/crew/merlin_prismriver/merlin_prismriver_work.png | 128×128 | 否 |
| merlin_prismriver | sprites | merlin_prismriver_bail | res://assets/sprites/crew/merlin_prismriver/merlin_prismriver_bail.png | 128×128 | 否 |
| merlin_prismriver | sprites | merlin_prismriver_panic | res://assets/sprites/crew/merlin_prismriver/merlin_prismriver_panic.png | 128×128 | 否 |
| merlin_prismriver | sprites | merlin_prismriver_trumpet_lamp_1x1 | res://assets/sprites/blocks/signature/merlin_prismriver_trumpet_lamp_1x1.png | 128×128 | 否 |
| merlin_prismriver | event_illustrations | evt_crew_merlin_prismriver_arrival | res://assets/sprites/events/evt_crew_merlin_prismriver_arrival.png | 800×450 | 否 |
| mystia | sprites | mystia_idle | res://assets/sprites/crew/mystia/mystia_idle.png | 128×128 | 否 |
| mystia | sprites | mystia_walk | res://assets/sprites/crew/mystia/mystia_walk.png | 128×128 | 否 |
| mystia | sprites | mystia_work | res://assets/sprites/crew/mystia/mystia_work.png | 128×128 | 否 |
| mystia | sprites | mystia_bail | res://assets/sprites/crew/mystia/mystia_bail.png | 128×128 | 否 |
| mystia | sprites | mystia_panic | res://assets/sprites/crew/mystia/mystia_panic.png | 128×128 | 否 |
| mystia | sprites | mystia_sparrow_bell_1x1 | res://assets/sprites/blocks/signature/mystia_sparrow_bell_1x1.png | 128×128 | 否 |
| mystia | event_illustrations | evt_crew_mystia_arrival | res://assets/sprites/events/evt_crew_mystia_arrival.png | 800×450 | 否 |
| rumia | sprites | rumia_idle | res://assets/sprites/crew/rumia/rumia_idle.png | 128×128 | 否 |
| rumia | sprites | rumia_walk | res://assets/sprites/crew/rumia/rumia_walk.png | 128×128 | 否 |
| rumia | sprites | rumia_work | res://assets/sprites/crew/rumia/rumia_work.png | 128×128 | 否 |
| rumia | sprites | rumia_bail | res://assets/sprites/crew/rumia/rumia_bail.png | 128×128 | 否 |
| rumia | sprites | rumia_panic | res://assets/sprites/crew/rumia/rumia_panic.png | 128×128 | 否 |
| rumia | sprites | rumia_dark_lantern_1x1 | res://assets/sprites/blocks/signature/rumia_dark_lantern_1x1.png | 128×128 | 否 |
| rumia | event_illustrations | evt_crew_rumia_arrival | res://assets/sprites/events/evt_crew_rumia_arrival.png | 800×450 | 否 |
| star_sapphire | sprites | star_sapphire_idle | res://assets/sprites/crew/star_sapphire/star_sapphire_idle.png | 128×128 | 否 |
| star_sapphire | sprites | star_sapphire_walk | res://assets/sprites/crew/star_sapphire/star_sapphire_walk.png | 128×128 | 否 |
| star_sapphire | sprites | star_sapphire_work | res://assets/sprites/crew/star_sapphire/star_sapphire_work.png | 128×128 | 否 |
| star_sapphire | sprites | star_sapphire_bail | res://assets/sprites/crew/star_sapphire/star_sapphire_bail.png | 128×128 | 否 |
| star_sapphire | sprites | star_sapphire_panic | res://assets/sprites/crew/star_sapphire/star_sapphire_panic.png | 128×128 | 否 |
| star_sapphire | sprites | star_sapphire_star_compass_1x1 | res://assets/sprites/blocks/signature/star_sapphire_star_compass_1x1.png | 128×128 | 否 |
| star_sapphire | event_illustrations | evt_crew_star_sapphire_arrival | res://assets/sprites/events/evt_crew_star_sapphire_arrival.png | 800×450 | 否 |
| sunny_milk | sprites | sunny_milk_idle | res://assets/sprites/crew/sunny_milk/sunny_milk_idle.png | 128×128 | 否 |
| sunny_milk | sprites | sunny_milk_walk | res://assets/sprites/crew/sunny_milk/sunny_milk_walk.png | 128×128 | 否 |
| sunny_milk | sprites | sunny_milk_work | res://assets/sprites/crew/sunny_milk/sunny_milk_work.png | 128×128 | 否 |
| sunny_milk | sprites | sunny_milk_bail | res://assets/sprites/crew/sunny_milk/sunny_milk_bail.png | 128×128 | 否 |
| sunny_milk | sprites | sunny_milk_panic | res://assets/sprites/crew/sunny_milk/sunny_milk_panic.png | 128×128 | 否 |
| sunny_milk | sprites | sunny_milk_prism_lamp_1x1 | res://assets/sprites/blocks/signature/sunny_milk_prism_lamp_1x1.png | 128×128 | 否 |
| sunny_milk | event_illustrations | evt_crew_sunny_milk_arrival | res://assets/sprites/events/evt_crew_sunny_milk_arrival.png | 800×450 | 否 |
| wriggle | sprites | wriggle_idle | res://assets/sprites/crew/wriggle/wriggle_idle.png | 128×128 | 否 |
| wriggle | sprites | wriggle_walk | res://assets/sprites/crew/wriggle/wriggle_walk.png | 128×128 | 否 |
| wriggle | sprites | wriggle_work | res://assets/sprites/crew/wriggle/wriggle_work.png | 128×128 | 否 |
| wriggle | sprites | wriggle_bail | res://assets/sprites/crew/wriggle/wriggle_bail.png | 128×128 | 否 |
| wriggle | sprites | wriggle_panic | res://assets/sprites/crew/wriggle/wriggle_panic.png | 128×128 | 否 |
| wriggle | sprites | wriggle_firefly_jar_1x1 | res://assets/sprites/blocks/signature/wriggle_firefly_jar_1x1.png | 128×128 | 否 |
| wriggle | event_illustrations | evt_crew_wriggle_arrival | res://assets/sprites/events/evt_crew_wriggle_arrival.png | 800×450 | 否 |

## 五　字库预扫

用 Python fontTools TTFont.getBestCmap 实读 assets/fonts。扫描上表 56 份 JSON 的字符串值，去除换行、回车、制表，保留空格、大小写、中英文及标点，按 Unicode 码点去重。可见字段为 name, short_tag, title, role_summary, evolution_name, evolution_summary, unlock_quote, display_name, short_name, description, body, label, effect_hint, message 。另扫全部字符串值含 note 和内部标识。

可见 816 种，全值 942 种。每套列出按码点升序的完整差集。

| 文件 | cmap | 可见缺数 | 可见缺字 | 全值缺数 | 全值缺字 |
| --- | --- | --- | --- | --- | --- |
| touhouark_kai_medium.ttf | 2744 | 22 | 亢凛叭咪喇嗅嗓嗡嘘嘹妮梢毯漾甘眨缇舌诉酬骚鳞 | 28 | 乳亢凛叭咪喇嗅嗓嗡嘘嘹妮嫩撇栖梢毯漾甘眨缇舌苞诉酬颈骚鳞 |
| touhouark_serif_bold.otf | 2744 | 22 | 亢凛叭咪喇嗅嗓嗡嘘嘹妮梢毯漾甘眨缇舌诉酬骚鳞 | 28 | 乳亢凛叭咪喇嗅嗓嗡嘘嘹妮嫩撇栖梢毯漾甘眨缇舌苞诉酬颈骚鳞 |
| touhouark_serif_regular.otf | 2744 | 22 | 亢凛叭咪喇嗅嗓嗡嘘嘹妮梢毯漾甘眨缇舌诉酬骚鳞 | 28 | 乳亢凛叭咪喇嗅嗓嗡嘘嘹妮嫩撇栖梢毯漾甘眨缇舌苞诉酬颈骚鳞 |
| touhouark_serif_semibold.otf | 2744 | 22 | 亢凛叭咪喇嗅嗓嗡嘘嘹妮梢毯漾甘眨缇舌诉酬骚鳞 | 28 | 乳亢凛叭咪喇嗅嗓嗡嘘嘹妮嫩撇栖梢毯漾甘眨缇舌苞诉酬颈骚鳞 |

全值额外缺字为 乳嫩撇栖苞颈 。建议按全值补齐，并与合入时生产脚本新文案取并集。

| 字 | 码点 | 来源字段 | 首见文件 |
| --- | --- | --- | --- |
| 乳 | U+4E73 | note | data/blocks/signature/luna_child_moon_bell_1x1.json |
| 亢 | U+4EA2 | evolution_name | data/crew_evolutions/merlin_prismriver.json |
| 凛 | U+51DB | evolution_name, role_summary | data/crew/letty_whiterock.json |
| 叭 | U+53ED | body, display_name, evolution_summary, name, note | data/crew_evolutions/merlin_prismriver.json |
| 咪 | U+54AA | unlock_quote | data/blocks/signature/lyrica_prismriver_keyboard_lamp_1x1.json |
| 喇 | U+5587 | body, display_name, evolution_summary, name, note | data/crew_evolutions/merlin_prismriver.json |
| 嗅 | U+55C5 | message | data/events/milestone/crew_unlock/milestone_recruit_eternity_larva.json |
| 嗓 | U+55D3 | label, message | data/events/milestone/crew_unlock/milestone_recruit_merlin_prismriver.json |
| 嗡 | U+55E1 | message | data/events/milestone/crew_unlock/milestone_recruit_lunasa_prismriver.json |
| 嘘 | U+5618 | unlock_quote | data/blocks/signature/luna_child_moon_bell_1x1.json |
| 嘹 | U+5639 | body, message | data/events/milestone/crew_unlock/milestone_recruit_merlin_prismriver.json |
| 妮 | U+59AE | body, description, effect_hint, name, note | data/crew/eternity_larva.json |
| 嫩 | U+5AE9 | note | data/blocks/signature/lily_white_spring_bell_1x1.json |
| 撇 | U+6487 | note | data/blocks/signature/mystia_sparrow_bell_1x1.json |
| 栖 | U+6816 | note | data/blocks/signature/mystia_sparrow_bell_1x1.json |
| 梢 | U+68A2 | body | data/events/milestone/crew_unlock/milestone_recruit_luna_child.json |
| 毯 | U+6BEF | label, message | data/events/milestone/crew_unlock/milestone_recruit_luna_child.json |
| 漾 | U+6F3E | message | data/events/milestone/crew_unlock/milestone_recruit_lunasa_prismriver.json |
| 甘 | U+7518 | evolution_name, evolution_summary | data/crew_evolutions/daiyousei.json |
| 眨 | U+7728 | body | data/events/milestone/crew_unlock/milestone_recruit_lyrica_prismriver.json |
| 缇 | U+7F07 | body, description, effect_hint, name, note | data/crew/eternity_larva.json |
| 舌 | U+820C | message | data/events/milestone/crew_unlock/milestone_recruit_merlin_prismriver.json |
| 苞 | U+82DE | note | data/blocks/signature/daiyousei_lotus_umbrella_1x1.json |
| 诉 | U+8BC9 | body, unlock_quote | data/blocks/signature/star_sapphire_star_compass_1x1.json |
| 酬 | U+916C | body | data/events/milestone/crew_unlock/milestone_recruit_sunny_milk.json |
| 颈 | U+9888 | note | data/blocks/signature/chen_cat_paw_bell_1x1.json |
| 骚 | U+9A9A | body, title | data/crew/lunasa_prismriver.json |
| 鳞 | U+9CDE | body, label, note, role_summary | data/crew/eternity_larva.json |

## 六　测试断言与施工顺序

扫描 tests 下全部 76 个 test_*.gd。下表按源码行列出相关等号断言，含算式与同一行多个谓词。去除纯说明、坐标、倍率、音量、非池计数等同数异义项。A 表示数量基准可同步，B 表示还应复核集合、行为或固定样本，不直接全局替换。行号均为 8218f31。

| tests/ | 行 | 类 | 断言原行（长行截尾） |
| --- | --- | --- | --- |
| test_baton10b_navigation_acts_selfcheck.gd | 87 | A | `game._crew.get_registry().get_playable_captain_cards().size() == 21` |
| test_baton10b_navigation_acts_selfcheck.gd | 88 | B | `and nav._captain_options.get_child_count() == 21` |
| test_baton10c_rich_ledger_selfcheck.gd | 116 | A | `check(bodies.size() == 319, "found exact 319 event bodies", "actual=%d" % bodies.size())` |
| test_baton10c_rich_ledger_selfcheck.gd | 153 | A | `check(checked_bodies == all_cards.size() and all_cards.size() == 319, "all 319 event bodies untouched by BBCode", "checked=%d total=%d recruit_suffix=%d" % [checked_bodies, all_car…` |
| test_baton10c_rich_ledger_selfcheck.gd | 288 | A | `check(cards.size() == 21, "prep page checks all 21 playable captains", "actual=%d" % cards.size())` |
| test_baton10d_prep_polish_selfcheck.gd | 59 | A | `_check(cards.size() == 21, "exact 21 playable captain cards", "actual=%d" % cards.size())` |
| test_baton10d_prep_polish_selfcheck.gd | 114 | B | `_check(atlas_ok_count == 21, "all 21 cards use trimmed AtlasTexture with valid region", "ok=%d trimmed=%d" % [atlas_ok_count, trimmed_count])` |
| test_baton10d_prep_polish_selfcheck.gd | 116 | B | `_check(face_ok_count == 21, "all 21 cards show captain full name only (Plan A)", "ok=%d" % face_ok_count)` |
| test_baton10d_prep_polish_selfcheck.gd | 117 | B | `_check(syn_ok_count == 21, "all 21 tooltips and preview match SynergySystem", "ok=%d" % syn_ok_count)` |
| test_baton13_release_readiness_selfcheck.gd | 79 | A | `_check(crew_ok and crew_count == 21,` |
| test_baton13_release_readiness_selfcheck.gd | 85 | A | `_check((events_res.get("errors", []) as Array).is_empty() and event_cards.size() == 319,` |
| test_baton13_release_readiness_selfcheck.gd | 90 | A | `_check(syn.load_cards() and syn.cards.size() == 27,` |
| test_baton14_v011_hotfix_selfcheck.gd | 108 | A | `_check(forms.size() == 21, "21 evolution cards loaded")` |
| test_baton14_v011_hotfix_selfcheck.gd | 275 | A | `_check(cards.size() == 21, "21 playable captain cards")` |
| test_baton15_balance_waterpower_selfcheck.gd | 263 | A | `_check(cards.size() == 319, "T4: expected 319 event cards, got %d" % cards.size())` |
| test_baton23_5_ux_polish_selfcheck.gd | 286 | A | `_check(reg.get_loaded_files().size() == 218 and reg.get_card_count() == 319, "V1 事件包 218 / 319 卡")` |
| test_baton23_5_ux_polish_selfcheck.gd | 287 | A | `_check(reg.get_cards_by_pool("gallery_visit").size() == 11, "V1 访客池仍 11 卡")` |
| test_baton23_5_ux_polish_selfcheck.gd | 290 | A | `_check(non_g_files.size() == 218, "V1 磁盘事件 JSON 共 218 个")` |
| test_baton23_5_ux_polish_selfcheck.gd | 1444 | B | `_check(evo_checked == 21 and evo_all_ok, "C 全部 21 名角色进化设施集合与 CrewForms 现役有效口径逐一相等")` |
| test_baton23_5_ux_polish_selfcheck.gd | 1528 | A | `_check(crew_entries.size() == 21, "C12 数据目录共 21 张角色卡")` |
| test_baton23_curation_visitors_selfcheck.gd | 916 | A | `_expect(reg.get_card_count() == 319 and reg.get_loaded_files().size() == 218, "319 卡 / 218 包")` |
| test_baton23_curation_visitors_selfcheck.gd | 917 | A | `_expect(reg.get_cards_by_pool("gallery_visit").size() == 11, "第 4 池 gallery_visit 恰 11 张")` |
| test_baton23_curation_visitors_selfcheck.gd | 1412 | B | `_expect(reg_base.get_card_count() == 308 and reg_full.get_card_count() == 319, "基线 308 与实验 319 注册表就绪")` |
| test_baton23_curation_visitors_selfcheck.gd | 2386 | A | `_expect(ev_jsons.size() == 218 and json_art_hits.is_empty(), "218 个事件 JSON 零具体画作 ID：%s" % str(json_art_hits.slice(0, 3)))` |
| test_baton23_curation_visitors_selfcheck.gd | 2436 | B | `_expect(ev_files.size() == 218 and non_g_files == 215, "事件包文件总数 218，其中原有 215 非访客包目录结构未动")` |
| test_baton23_curation_visitors_selfcheck.gd | 2532 | A | `_expect(ev_ill.size() == 301 and gp.size() == 5 and (manifest.get("sprites", {}) as Dictionary).size() == 163, "manifest event_illustrations=301、guest_portraits=5 且 sprites=163 原样"…` |
| test_baton23_curation_visitors_selfcheck.gd | 2555 | B | `var idx_ok: bool = index.size() == 301 and modal.get_illustration_duplicates().is_empty()` |
| test_baton23_curation_visitors_selfcheck.gd | 2569 | B | `_expect(ref_keys == decl_keys and ref_keys.size() == 301, "get_all_referenced_illustration_keys 与 301 清单键集合完全相等")` |
| test_baton25a_cg_weather_events_selfcheck.gd | 101 | A | `(manifest.get("sprites", {}) as Dictionary).size() == 163` |
| test_baton25a_cg_weather_events_selfcheck.gd | 102 | A | `and (manifest.get("event_illustrations", {}) as Dictionary).size() == 301)` |
| test_baton25b_artworks_easter_egg_selfcheck.gd | 136 | A | `sha_ok and (manifest.get("sprites", {}) as Dictionary).size() == 163)` |
| test_baton25c_duo_dispatch_events_selfcheck.gd | 65 | B | `_check("80 张 dispatch_duo PNG 存在、.import 完整且可加载", art_ok and png_files.size() == 80)` |
| test_baton25c_duo_dispatch_events_selfcheck.gd | 70 | A | `(manifest.get("sprites", {}) as Dictionary).size() == 163` |
| test_baton25c_duo_dispatch_events_selfcheck.gd | 71 | A | `and (manifest.get("event_illustrations", {}) as Dictionary).size() == 301)` |
| test_baton25c_duo_dispatch_events_selfcheck.gd | 81 | B | `var cards_ok := duo_cards.size() == 80 and ev_reg.get_last_load_errors().is_empty()` |
| test_baton26a_hull_tiers_selfcheck.gd | 107 | A | `_check((manifest.get("sprites", {}) as Dictionary).size() == 163, "art_manifest sprites == 163")` |
| test_baton26a_hull_tiers_selfcheck.gd | 108 | A | `_check((manifest.get("event_illustrations", {}) as Dictionary).size() == 301, "art_manifest event_illustrations == 301")` |
| test_baton26b_fortress_workshop_selfcheck.gd | 108 | A | `_check((manifest.get("sprites", {}) as Dictionary).size() == 163, "art_manifest sprites remains 163")` |
| test_baton26b_fortress_workshop_selfcheck.gd | 109 | A | `_check((manifest.get("event_illustrations", {}) as Dictionary).size() == 301, "art_manifest event_illustrations remains 301")` |
| test_baton26c_weather_vfx_selfcheck.gd | 73 | A | `_check((manifest.get("sprites", {}) as Dictionary).size() == 163, "art_manifest sprites remains 163")` |
| test_baton26c_weather_vfx_selfcheck.gd | 74 | A | `_check((manifest.get("event_illustrations", {}) as Dictionary).size() == 301, "art_manifest event_illustrations remains 301")` |
| test_baton6c_synergy_refactor_selfcheck.gd | 100 | B | `_check("27 synergy cards on disk = 12 tag + 15 crew_pair", raw_cards.size() == 27 and tag_count == 12 and pair_count == 15)` |
| test_baton6c_synergy_refactor_selfcheck.gd | 134 | B | `loaded and synergy.cards.size() == 27 and synergy.labels.size() == 12)` |
| test_baton6c_synergy_refactor_selfcheck.gd | 179 | A | `_check("crew registry loads 21 active cards", registry.load_from_file() and registry.get_card_count() == 21)` |
| test_baton6c_synergy_refactor_selfcheck.gd | 253 | B | `ALL_CREW.size() == 21 and ALL_CREW.all(func(id: String) -> bool: return registry.has_card(StringName(id))))` |
| test_baton6c_synergy_refactor_selfcheck.gd | 265 | B | `raw.size() == 27 and unresolved.is_empty() and (raw["pair_reisanae"].required_crew_ids as Array).all(func(id: String) -> bool: return registry.has_card(StringName(id))))` |
| test_baton6c_synergy_refactor_selfcheck.gd | 267 | A | `_check("full synergy table loads for 21-crew activation audit", full.load_cards() and full.cards.size() == 27)` |
| test_baton6c_synergy_refactor_selfcheck.gd | 270 | B | `full.badges.size() == 27 and full.badges.all(func(item: Dictionary) -> bool: return bool(item.get("active", false))))` |
| test_baton6c_synergy_refactor_selfcheck.gd | 416 | A | `_check("full 21-card crew registry loads for live stat probes", registry.load_from_file() and registry.get_card_count() == 21)` |
| test_baton6c_synergy_refactor_selfcheck.gd | 423 | B | `sa.cards.size() == 27 and is_equal_approx(fa.local_stat(Vector2i(7, 8), "power_trip_delay_seconds", 0.0), 0.8)` |
| test_baton7a_crew_sig_merge_selfcheck.gd | 203 | A | `loaded and registry.get_loaded_files().size() == 21 and registry.get_card_count() == 21` |
| test_baton7a_crew_sig_merge_selfcheck.gd | 237 | A | `forms.load_cards("res://data/crew_evolutions") and forms.cards.size() == 21)` |
| test_baton7a_crew_sig_merge_selfcheck.gd | 262 | A | `registry.load_from_file() and registry.get_loaded_files().size() == 218` |
| test_baton7a_crew_sig_merge_selfcheck.gd | 263 | A | `and registry.get_card_count() == 319 and registry.get_last_load_errors().is_empty())` |
| test_baton7a_crew_sig_merge_selfcheck.gd | 269 | A | `_check("illustration index has 301 unique entries", index.size() == 301` |
| test_baton7a_crew_sig_merge_selfcheck.gd | 318 | A | `_check("manifest sprites count 163 (121 + 35 crew + 7 weapons)", manifest.sprites.size() == 163)` |
| test_baton7a_crew_sig_merge_selfcheck.gd | 319 | A | `_check("manifest event_illustrations count 301 (+15 gallery visit variants)", manifest.event_illustrations.size() == 301)` |
| test_baton7a_crew_sig_merge_selfcheck.gd | 323 | A | `loaded == 163 and lib.get_entry_count() == 163 and lib.get_duplicate_warnings().is_empty())` |
| test_baton7a_crew_sig_merge_selfcheck.gd | 359 | A | `_check("signature dir loads 21 cards with zero errors", entries.errors.is_empty() and entries.cards.size() == 21)` |
| test_baton7a_crew_sig_merge_selfcheck.gd | 499 | B | `_check("27 synergy cards load", synergy.load_cards() and synergy.cards.size() == 27 and synergy.labels.size() == 12)` |
| test_baton7a_crew_sig_merge_selfcheck.gd | 506 | B | `synergy.badges.size() == 27 and inactive.is_empty())` |
| test_baton7b_events_merge_selfcheck.gd | 116 | A | `_check(loaded and _registry.get_loaded_files().size() == 218 and _registry.get_card_count() == 319` |
| test_baton7b_events_merge_selfcheck.gd | 117 | A | `and _registry.get_last_load_errors().is_empty() and cards.size() == 319,` |
| test_baton7b_events_merge_selfcheck.gd | 130 | A | `_check(ids.size() == 319 and duplicate_ids.is_empty(),` |
| test_baton7b_events_merge_selfcheck.gd | 135 | A | `_check(index.size() == 301 and modal.get_illustration_duplicates().is_empty(),` |
| test_baton7b_events_merge_selfcheck.gd | 139 | A | `_check(declared.size() == 301 and declared.size() == index.size(),` |
| test_captain_selfcheck.gd | 24 | A | `_check("all twenty-one official cards are playable", registry.get_card_count() == 21 and cards.size() == 21)` |
| test_formal_save_selfcheck.gd | 179 | A | `_check("twenty-one available cards and three recruited companions", crew.get_registry().get_all_cards().size() == 21` |
| test_m2_step3_selfcheck.gd | 1045 | A | `_check("data/crew/ 成功加载 21 张标准角色卡", registry.get_card_count() == 21)` |
| test_m2_step3_selfcheck.gd | 1049 | A | `_check("可招募角色目录包含 21 张标准同伴卡", recruitables.size() == 21)` |
| test_m3_art_selfcheck.gd | 153 | A | `_check("清单含升级专武并撤去三张纸窗", sprites.size() == 163)` |
| test_m3_domain_content_selfcheck.gd | 301 | A | `reg.load_from_file() and reg.get_loaded_files().size() == 21 and reg.get_card_count() == 21 and reg.get_last_load_errors().is_empty())` |
| test_m3_events_selfcheck.gd | 128 | A | `reg.get_loaded_files().size() == 218 and reg.get_card_count() == 319 and reg.get_last_load_errors().is_empty())` |
| test_m3_events_selfcheck.gd | 1465 | A | `index.size() == 301 and all_indexed_art_ok and modal.get_illustration_duplicates().is_empty())` |
| test_m3_events_selfcheck.gd | 1491 | B | `ref_keys.size() == 301 and ref_keys == declared_keys and ref_keys == _sorted_strings(ref_keys))` |
| test_m3_events_selfcheck.gd | 1921 | B | `_check("二十一位访客逐卡实测", tested == 21)` |
| test_m3_signature_selfcheck.gd | 29 | A | `check("twenty-one forms", crew.forms.cards.size() == 21)` |
| test_m4_step3_synergy_roster_selfcheck.gd | 84 | B | `check(data.cards.size() == 27 and data.labels.size() == 12, "27 cards")` |
| test_v011_asset_integrity_selfcheck.gd | 226 | A | `_check(crew_reg.load_from_file() and crew_reg.get_card_count() == 21, "crew registry loads 21 cards")` |
| test_v011_rc1_selfcheck.gd | 89 | A | `_check(registry.load_from_file() and registry.get_card_count() == 21, "21 crew cards loaded")` |
| test_v011_rc1_selfcheck.gd | 219 | B | `_check(picker_names.size() == 21, "picker renders 21 name labels (got %d)" % picker_names.size())` |
| test_v011_rc1_selfcheck.gd | 723 | A | `_check(registry.load_from_file() and registry.get_card_count() == 21, "21 crew cards loaded for text scan")` |
| test_v011_rc1_selfcheck.gd | 748 | A | `_check(synergy_sys.load_cards() and synergy_sys.cards.size() == 27, "27 synergy cards loaded for text scan")` |
| test_v011_rc1_selfcheck.gd | 799 | A | `_check(ev_ok and ev_reg.get_card_count() == 319, "319 event cards loaded for text scan (got %d)" % ev_reg.get_card_count())` |
| test_v012_night_crisis_selfcheck.gd | 93 | A | `_check(syn_cards.size() == 27, "A: 羁绊总数 == 27（实际 %d）" % syn_cards.size())` |
| test_v012_night_crisis_selfcheck.gd | 143 | B | `_check(tag_checked + pair_checked == 27, "A: 27 组羁绊全部覆盖（tag=%d pair=%d）" % [tag_checked, pair_checked])` |
| test_v02_baton20_selfcheck.gd | 382 | A | `_check("C: 21 real crew cards in registry", all_ids.size() == 21)` |
| test_wave2_content_merge_selfcheck.gd | 86 | A | `_check(viewport.size == Vector2(1280, 720) and cards.size() == 21 and crew.forms.cards.size() == 21` |
| test_wave2_content_merge_selfcheck.gd | 87 | B | `and nav._captain_options.get_child_count() == 21, "21 crew, evolutions and captain choices at 1280×720")` |
| test_wave2_content_merge_selfcheck.gd | 152 | B | `and entries.cards.size() == 27 + 65 + 7 + 125 + 11 + 4 + 80 and registry.get_card_count() == entries.cards.size(), "27 baseline + 65 Wave 2 + 7 Baton 7A crew arrival + 125 Baton 7B…` |
| test_wave2_content_merge_selfcheck.gd | 170 | B | `_check(index.size() == 301 and index.keys().all(func(key: String) -> bool: return used.has(key))` |
| test_wave2_content_merge_selfcheck.gd | 228 | A | `_check(synergy.load_cards() and synergy.cards.size() == 27, "27 synergy cards load")` |
| test_wave2_content_merge_selfcheck.gd | 420 | B | `_check(signatures.errors.is_empty() and general.errors.is_empty() and signatures.cards.size() == 21` |

没有发现设施总数 == 39、day_start == 118、salvage == 86、milestone == 24 或码点 == 2744 的直接数量断言。专武 21、通用 7、堡垒 10 要按各自口径核对。data/blocks 下另有 edges 3 文件，目录文件数不能当成 UI 设施总数。tests/test_v012_second_pass_selfcheck.gd:231–271 使用分类集合核对。

### 字库与冻结检查

| tests/ | 行 | 类型 | 证据 |
| --- | --- | --- | --- |
| test_baton10a_theme_synergy_selfcheck.gd | 131 | 局部或哈希 | `_check("data/ strings 0 missing glyphs in body font (touhouark_kai_medium.ttf)",` |
| test_baton10a_theme_synergy_selfcheck.gd | 134 | 局部或哈希 | `_check("data/ strings 0 missing glyphs in title font (touhouark_serif_bold.otf)",` |
| test_baton22_artwork_spatial_selfcheck.gd | 3029 | 全量 | `_expect(all_clean, "U19 四套字体全仓生产字面量与 JSON 缺字集合全部为 []: %s" % JSON.stringify(missing_report))` |
| test_baton23_5_ux_polish_selfcheck.gd | 527 | 全量 | `_check(all_clean, "V6 四字库全仓 JSON + 生产 GD 字面量 missing=[]")` |
| test_baton23_curation_visitors_selfcheck.gd | 2477 | 全量 | `_expect(all_clean, "四套字体全仓 JSON 与生产字面量 missing=[]：%s" % JSON.stringify(report))` |
| test_baton24_8_ukiyoe_ui_investigation_selfcheck.gd | 1061 | 局部或哈希 | `if FileAccess.get_sha256(fp) != str(FONT_SHA[fn]):` |
| test_baton24_8_ukiyoe_ui_investigation_selfcheck.gd | 1101 | 全量 | `_check("A4 四字库 FontFile.has_char 全仓 JSON + 生产 GD 字面量 missing=[]", all_clean, JSON.stringify(missing_report))` |
| test_baton24a_routes_weather_selfcheck.gd | 987 | 全量 | `check("A1 4 套字库全仓 JSON 与生产 GD 字面量 missing=[]", all_clean)` |
| test_baton24b_weather_pack_selfcheck.gd | 1036 | 全量 | `check("A3 四字库 FontFile.has_char 全仓 JSON + 生产 GD 字面量 missing=[]", all_clean)` |
| test_baton25b_artworks_easter_egg_selfcheck.gd | 153 | 局部或哈希 | `_check("4 套子集字库对全部 133 张名作文案 FontFile.has_char 零缺字", font_ok)` |
| test_baton25c_duo_dispatch_events_selfcheck.gd | 141 | 局部或哈希 | `if FileAccess.get_sha256("res://assets/fonts/" + fn) != str(FONT_SHA[fn]):` |
| test_baton25c_duo_dispatch_events_selfcheck.gd | 144 | 局部或哈希 | `_check("10 个核心冻结文件与 4 套字库 SHA256 逐字节零漂移", sha_ok)` |
| test_baton25c_duo_dispatch_events_selfcheck.gd | 169 | 局部或哈希 | `_check("4 套字库（2744 码点）对全部 80 张双人探查文案 FontFile.has_char 零缺字", font_ok)` |
| test_baton26a_hull_tiers_selfcheck.gd | 101 | 局部或哈希 | `_check(actual == str(FONT_SHA[rel]), "font SHA256 unchanged: " + rel)` |
| test_baton26b_fortress_workshop_selfcheck.gd | 76 | 局部或哈希 | `_check(FileAccess.file_exists(p) and FileAccess.get_sha256(p) == str(FONT_SHA[rel]), "font SHA256 unchanged: " + rel)` |
| test_baton26c_weather_vfx_selfcheck.gd | 71 | 局部或哈希 | `_check(FileAccess.file_exists(p) and FileAccess.get_sha256(p) == str(FONT_SHA[rel]), "font SHA256 unchanged: " + rel)` |

2744 在双人测试说明中，真正防线是字符覆盖及字体文件哈希。授权重建后先验全量缺字为零，再复核冻结基准。以下列出事件 JSON 相关的哈希冻结定义，后续需按变更逐条审查。

| tests/ | 行 | 冻结对象 |
| --- | --- | --- |
| test_baton23_5_ux_polish_selfcheck.gd | 1226 | data/events/salvage/touhou_satori.json |
| test_baton24_5_vertical_pressure_selfcheck.gd | 14 | data/events/salvage/touhou_satori.json |
| test_baton24_6a_sanae_hazards_ui_selfcheck.gd | 25 | data/events/salvage/touhou_satori.json |
| test_baton24_7_ladder_hazards_hygiene_selfcheck.gd | 22 | data/events/salvage/touhou_satori.json |
| test_baton24_8_ukiyoe_ui_investigation_selfcheck.gd | 34 | data/events/salvage/touhou_satori.json |
| test_baton24a_routes_weather_selfcheck.gd | 1008 | data/events/salvage/touhou_satori.json |
| test_baton24b_weather_pack_selfcheck.gd | 26 | data/events/salvage/touhou_satori.json |
| test_baton25a_cg_weather_events_selfcheck.gd | 59 | data/events/salvage/touhou_satori.json |
| test_baton25b_artworks_easter_egg_selfcheck.gd | 27 | data/events/salvage/touhou_satori.json |
| test_baton25c_duo_dispatch_events_selfcheck.gd | 15 | data/events/salvage/touhou_satori.json |
| test_baton26a_hull_tiers_selfcheck.gd | 54 | data/events/salvage/touhou_satori.json |
| test_baton26b_fortress_workshop_selfcheck.gd | 44 | data/events/salvage/touhou_satori.json |
| test_baton26c_weather_vfx_selfcheck.gd | 38 | data/events/salvage/touhou_satori.json |

### 后续执行建议（本棒未改动）

1. 若逐人各加一个登船包、不拆旧包，事件文件 218→232，非访客文件 215→229，卡 319→333，去访客 308→322，milestone 24→38。船员、进化与专武各 21→35。sprites 163→247，event_illustrations 301→315。仅合本批不新增羁绊，27 不动。

2. tests/test_baton6c_synergy_refactor_selfcheck.gd:100、134、253–270 要同步固定名单、标签/配对分项及满编激活。tests/test_baton7a_crew_sig_merge_selfcheck.gd:209–217 对名称、标签及 playable_cast 集合另有限制，不要把该标签扩成全船长。tests/test_m3_events_selfcheck.gd:1873–1921 从每文件首张验招募，合包须改逐卡。

3. tests/test_m3_events_selfcheck.gd:154–160 固定五池，优先在原探查入口分流。tests/test_baton25c_duo_dispatch_events_selfcheck.gd:81–108 只传双人池验证权重，漏掉混池压制。补真实双池首次、次日、在船搭档、无匹配、重复确认、失败不扣、回档与晨间互斥。tests/test_v02_baton20_selfcheck.gd:601 要确保新人的无专卡回退。

4. 新船长逐人查五态、名字宽度、进化前后还原和 35 人选择页。tests/test_v011_asset_integrity_selfcheck.gd:197、239、272 还查导入伴随文件与素材可用性，须在后续许可导入的棒次跑。

本次只做静态读取、字体 cmap、图片头检查及离线概率计算。没有运行 Godot、导入、存读档或测试套件。源码行定位采用从 1 开始的物理行。
