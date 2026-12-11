# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3 Step 3a 完成：13 张事件卡带全量实装（6 个主题子包 `data/events/{salvage,day_start,milestone}/`，每包均 `<=500` 行）+ 三层事件插图同步（`assets/sprites/events/{generic,weather,special}/` 共 13 张 `800x450` PNG）+ 根目录/平铺残留清理 + `HazardManager` 接入 `spawn_rate_multiplier` 修饰器（`[0.5, 2.5]`）+ `EventModal` 说话人头像通用回退解析，严格 `core/grid_view.gd` 与 `assets/sprites/batch1~3` 0 改动
## 2. 本轮创建/修改的核心文件
- 清理：`event_salvaged_seawater_filter*`、旧平铺 `assets/sprites/events/*`；同步：`assets/sprites/events/{generic,weather,special}/`（13 张 PNG）
- 新增：`data/events/salvage/touhou_encounters.json`
- 修改：`data/events/salvage/{common,weather_bound,special_meme}.json`、`data/events/day_start/daily_life.json`、`data/events/milestone/voyage_acts.json`、`entities/hazards/hazard_manager.gd`、`scenes/event_modal.gd`、`tests/test_m3_events_selfcheck.gd`、`STATUS.md`
## 3. 已知问题 / 待手动验证
- 全量回归（10 套 `.tscn`）：核心 61/0、建造 38/0、夜间 44/0、M1 148/0、M2 Step1 991/0、M2 Step2 436/0、M2 Step3 346/0、M3 美术 275/0、M3 天气 60/0、M3 事件 130/0，合计 2529 项 0 失败
- 建议编辑器 F5 实机复核：事件弹窗三层插图渲染、灵梦说话人头像角标、大肥鱼/红澡盆联动彩蛋与《文文。新闻》刷怪倍率变化
## 4. 下一步
- 推进 M3 Step 3b（全船局内存档/读档整合或后续波次/商店扩展，按 `AGENT.md` 规范持续推进）
