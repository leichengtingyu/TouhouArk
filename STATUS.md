# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第 9A 棒施工完成（待总导演审核封板）：纯代码视觉缝合 + 6A 泄漏清零 + 外挂 UV 归一化；退役旧版程序化平涂红鸟居远景；全量 35 项无头回归 0 failed / 0 SCRIPT ERROR，本棒未执行任何 `--import`。

## 本棒核心文件
- 修改：`data/sea_visual_config.json`（`ecology.landmarks.shapes` 置空，保留水墨 PNG 远景/漂流物/水下生态/天气）；`scenes/night_feedback.gd`、`scenes/dawn_report.gd`、`scenes/crew_barks.gd`（UI 节点延迟到 setup()/_ready() 实例化并加空值保护，清零退出期孤立节点泄漏）；`scenes/ship_hull_ornament.gd`（吃水刻度采样改为归一化 UV × texture.get_size()，统一纳入船尾 4px 内收偏移）；`scenes/ukiyoe_sea.gdshader`（前浪保留舱内 discard 与龙骨不遮罩，基于 fract(cell) 做外墙立柱/舱底收口：水主体纵向压低、仅泡沫/飞沫沿立柱 7px smoothstep 延伸）；`tests/test_baton3_selfcheck.gd`（新增 1×/2× 贴图 UV 一致与防越界断言）；`tests/test_ux4_furniture_atmosphere_selfcheck.gd`（同步 landmarks 退役断言）。

## 实测与封板
- `test_baton6a_channels_selfcheck --verbose`：90 passed / 0 failed，退出段 0 RID/资源/孤立节点泄漏告警。
- `test_baton3_selfcheck` 597 passed / 0 failed；`test_baton4_selfcheck` 1203 passed / 0 failed；`test_cabin_edges_selfcheck` 64 passed / 0 failed。
- `tests/` 全部 35 项无头回归：0 failed / 0 SCRIPT ERROR / 0 leaks。
- 红线：未触碰 `core/grid_view.gd`、`core/flood_system.gd`、`assets/sprites/` 与 `E:TouhouArk_ArtStaging`；未执行 git commit。

## 已知事项 / 待人工验证
- F5 实机确认：前浪在船体左右外墙立柱处的纵向压低收口与泡沫 7px 延伸观感；高吃水 51.2px 下沉时舱内家具/船员/积水无外海穿透。
- 第 9B 双倍图接入前，吃水刻度采样已按实际贴图尺寸归一化 UV 工作。

## 上一棒封板摘要
- 第 8 棒：48 幅名作全量入卡（46 基础 + 2 隐藏差分），全量 35 项回归 0 failed / 0 SCRIPT ERROR。
