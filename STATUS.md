# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3 Step 3b 完成：域级贴图递归索引（`CrewArtLibrary` 保留 51 条基线并新增 `blocks/` 6 张 + `crew/` 15 张自动索引）+ `BlockVisual` 动态 `art_key` 与 `2x1` 等比贴底渲染 + 建造栏「常规 / 特殊」双页签（`scenes/hud.gd` 零顶栏膨胀、真图图标、14px Tooltip、暖金解锁点与上限禁用）+ 6 件特殊家具被动闭环（`data/blocks_data.json` + `FloodSystem`）+ `data/crew/` 一角一卡拆仓、4 枚通用词条芯片与 3 名新同伴（村纱/琪露诺/蕾米莉亚）招募，严格 `core/grid_view.gd`、`batch1~3`、`events/` 与 `art_manifest.json` 0 改动
## 2. 本轮创建/修改的核心文件
- 同步：`assets/sprites/blocks/{milestone,utility}/`（6 PNG）、`assets/sprites/crew/{murasa,cirno,remilia}/`（15 PNG）
- 新增：`data/crew/{reimu,nitori,marisa,murasa,cirno,remilia}.json`（移除旧 `data/crew_cards.json`）、`tests/test_m3_domain_content_selfcheck.{tscn,gd}`
- 修改：`entities/crew/crew_art_library.gd`、`entities/blocks/{block_definition,block_catalog,block_visual}.gd`、`entities/crew/companion_actor.gd`、`core/{flood_system,crew_card_registry,crew_traits,crew_system}.gd`、`data/blocks_data.json`、`scenes/{hud,m2_sandbox}.gd`、`tests/{test_m2_step3_selfcheck,test_m3_events_selfcheck}.gd`、`STATUS.md`
## 3. 已知问题 / 待手动验证
- 全量回归（11 套 `.tscn`）：核心 61/0、建造 38/0、夜间 44/0、M1 148/0、M2 Step1 991/0、M2 Step2 436/0、M2 Step3 346/0、M3 美术 275/0、M3 天气 60/0、M3 事件 130/0、M3 域级内容 33/0，合计 2562 项 0 失败
- 建议编辑器 F5 实机复核：建造栏「常规/特殊」页签切换、镇流锚 2x1 与 5 件特殊家具真图渲染、5 名同伴左下角头像条及村纱/琪露诺/蕾米莉亚夜间 AI 表现
## 4. 下一步
- 推进 M3 Step 3c（全船局内存档/读档整合或后续波次/商店扩展，按 `AGENT.md` 规范持续推进）
