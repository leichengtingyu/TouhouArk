# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3 Step 0.5b「美术贴图与表现层打磨（压暗夜海背景 / 舱内障子背板 / 梯子与甲板无缝化）」：已完成，7 套全量自检 1501 项 0 失败，实机截图已复核
## 2. 本轮创建/修改的核心文件
- assets/sprites/batch1/backdrop_ukiyoe.png（重绘为低对比雾夜海面 + 淡和纸云纹，把视觉焦点还给船舱与危机）
- assets/sprites/batch1/ladder_{top,mid,bottom}.png & deck_roof.png（纵向竹梯三段拉满格边无缝衔接；顶檐修平并置顶）
- assets/sprites/batch1/{hull_wall,deck_floor,hull_keel,porthole_window,atrium_wall}.png & batch2/porthole_window_broken.png（裁净切图白边、横向无缝拼接；hull_keel 改为上段木地板护墙 + 底部重木铁箍龙骨）
- core/grid_view.gd & data/art_manifest.json（顶层封边背后补 Z=0 障子内壁遮盖深蓝内框线、deck_roof 改 top_center、视口底边留 16px 海面、水位标签微移防压窗边；零逻辑改动）
- art_preview_{art,ladder,states,whitebox}.png（更新为实机 Vulkan 渲染验证截图）
## 3. 已知问题 / 待手动验证
- 全量回归：核心 61/0、建造 38/0、夜间 44/0、M1 端到端 148/0、M2 Step1 900/0、M2 Step2 228/0、M3 美术 82/0，合计 1501 项 0 失败
- 建议在 Godot 编辑器内实际运行扩建多层与积水场景，确认多层加盖与水位渐变在实机下的观感
## 4. 下一步
- 确认当前画面调性后，继续推进 M2 Step 3（东方多角色切换与轻量协同 AI）或 M3 Step 1（其余角色与动态特效）
