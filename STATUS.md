# STATUS.md · TouhouArk 交接

## 当前里程碑
- 第 9B 棒施工完成（待总导演审核封板）：合流 2× 高清船首/船尾外挂与底龙骨；外挂绘制高度统一为 140 + KEEL_HEIGHT（164），底缘与龙骨底缘 Y = 600 对齐，消除船尾 12px / 船头 4px 台阶。全量 35 项无头回归 0 failed / 0 SCRIPT ERROR / 0 leaks；本棒仅执行 1 次 `--import`，未执行 git commit。

## 本棒核心文件
- 贴图（`assets/sprites/hull/`）：覆盖 `hull_stern_ornament.png`（478×328）、`hull_bow_ornament.png`（514×328）；新增 `hull_keel_hd.png`（114×48，2 个 665px 周期的横向无缝平铺段）及其 `.import`。`assets/sprites/batch1~3/`、`core/grid_view.gd`、`core/flood_system.gd` 未触碰。
- 代码：`scenes/ship_hull_ornament.gd`（`ORNAMENT_HEIGHT = 140 + CabinEdgesView.KEEL_HEIGHT`；绘制宽度按贴图自然宽高比等比换算、接缝侧边缘固定；吃水刻度间距 10 → 5.5 以适配新船壳）；`core/cabin_edges_view.gd`（龙骨改读 `hull_ornaments.hull_keel_hd`，整张贴图按 KEEL_HEIGHT 绘制，移除 38×14.25 局部裁切）；`data/art_manifest.json`（登记 `hull_keel_hd`，旧 `sprites.hull_keel` 登记保留）。
- 测试：`tests/test_baton3_selfcheck.gd`（旧龙骨裁切断言同步为 HD 契约；UV 断言改按实际贴图；新增接缝底缘 ↔ 龙骨底缘 ≤ 2px 等 17 项，597 → 622）；`tests/test_cabin_edges_selfcheck.gd`（+1 龙骨 HD 断言，64 → 65）。
- 暂存区：`E:\TouhouArk_ArtStaging\baton9b_hull\`（三张原稿副本、三张成品、`QA_REPORT.md` 含可复现构建参数）。

## 实测与封板
- 引擎内实测（`test_baton3` 日志 `[9B seam]`）：船尾 478×328 接缝列 x=470、船头 514×328 接缝列 x=0，y_bottom(alpha>0.10) 均为 327，映射回世界坐标 Y=600.00，龙骨底缘 Y=600.00，误差 0.00px；外挂绘制矩形 239×164 / 257×164（自然宽高比，无压扁）。
- 龙骨 114×48：底缘满实（114/114 列），环绕接缝差 0.0515 < 相邻列自然差 0.0998。
- `test_baton3` 622 / `test_baton4` 1203 / `test_cabin_edges` 65 / `test_final_hull_art` 73，均 0 failed；`tests/` 全部 35 项合计 7947 passed / 0 failed / 0 SCRIPT ERROR / 0 leaks。
- `--import` 恰好重导入 3 个贴图，0 错误；副产物：为 `tests/test_baton8_artworks_48_selfcheck.gd` 补生成了此前缺失的 `.uid`，建议随本棒一并提交。

## 已知事项 / 待决
- **外挂出屏风险（待总导演定夺）**：新外挂比旧图宽，船尾向左外伸 171px、船头向右外伸 193px（1× 逻辑像素），超出总览取景留白 `REACH = 88`。为不破坏 `test_m2_step3` 的「单层总览默认缩放 100%」保证，取景留白保持 88 未放大。后果：1280 逻辑宽度下 13 列以内完整；14 列船头右端出屏 1px；15 / 16 列时木舵左侧出屏 11 / 43px、船首右端出屏 33 / 65px。两个选项：接受宽船体出屏；或授权把留白改为随外挂实际外伸量（193），后者需同步放宽 `test_m2_step3` 的 100% 断言（非白名单，未动）。
- 前景漂浮物仍以龙骨跨度为界（`sea_props.gd` / `ukiyoe_sea_backdrop.gd`，非白名单未动），外挂变宽后木舵与船首外伸段被前景漂浮物遮挡的面积变大。
- 龙骨按执行单整条缩放到 48px 高，木板细节比外挂细约 2.7 倍；如需与外挂同尺度可改出「单周期重木铁箍带 128×48」版本。
- 成品宽度 478 / 514 超出执行单预估的 416~448：原稿实际宽高比 1.456 / 1.596，在「高度固定 328 + 等比不压扁 + 不裁木舵/船首弯弧」下只能如此，未为凑预估区间压扁或裁切。船头左缘切直裁掉原稿左侧 42 像素（圆角与毛刺），船首弯弧完整。
- 原稿归档到 `E:\TouhouArk_ArtStaging\_archive\raw_originals\` 的时机留待总导演决定。
- F5 实机确认：外挂与龙骨底缘齐平的观感、吃水刻度落在舷缘下方木板上的位置、HD 龙骨平铺效果；9A 遗留的前浪立柱收口观感与高吃水舱内防穿透若尚未确认请一并看。

## 上一棒封板摘要
- 第 9A 棒（`cb243f2`）：前浪沿外墙立柱分层收口、退役平涂红鸟居、清零 6A 孤立 UI 节点泄漏、吃水刻度 UV 归一化；全量 35 项回归 0 failed / 0 SCRIPT ERROR。
- 第 8 棒：48 幅名作全量入卡（46 基础 + 2 隐藏差分），全量 35 项回归 0 failed / 0 SCRIPT ERROR。
