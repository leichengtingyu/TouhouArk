# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第 7B 棒完成并封板：白名单合入 125 张纯新增事件卡 + 125 张插图（事件卡 203 JSON / 224 卡 / 插图 202 张，`art_manifest.event_illustrations` 202 键）；6 组 50/50 互斥差分对成对入库；5 项高危文件 SHA-256 校验完好。

## 本棒核心文件
- 新增：`tests/test_baton7b_events_merge_selfcheck.gd`（+`.tscn`，20 条断言）；`data/events/` 下 125 个卡 JSON；`assets/sprites/events/` 下 125 张 800×450 PNG。
- 修改：`data/art_manifest.json`；`data/events/milestone/crew_unlock/{tewi,meiling}.json`（仅叙事文案，条件/效果未动）；`scenes/{artwork_modal,artwork_gallery_view,artwork_detail_view,hud,navigation_overlay,m2_sandbox}.gd`（展示文案统一为「名作」「美术巨作」，内部键名与存档协议不变）；`tests/{test_baton5_artwork,test_wave2_content_merge,test_m3_events,test_baton7a_crew_sig_merge}_selfcheck.gd` 断言同步。
- 经济纠偏（用户裁决）：新增卡 23 处「零代价奉纳玉」按 1 玉≈3 废料折算移除，`test_m3_events` 防通胀守卫与 `test_voyage` 九日样例（9/10、11/13）保持原值。

## 已知事项 / 待人工验证
- F5 实机确认：tewi/meiling 登船插图与重写文案的贴合度；名作/美术巨作文案在 HUD、图鉴、奇观弹窗、装饰框面板的实际观感。
- `test_baton6a_channels_selfcheck` 退出期 2 条引擎 RID/资源泄漏 `ERROR:` 属既有噪声，断言 90 passed / 0 failed。

## 下一步
- 第 7B 棒封板完成，可进入第 8 棒；后续扩卡沿用「白名单逐项合流 + `art_manifest` 同步 + 仅 1 次 import + 全量回归」流程。