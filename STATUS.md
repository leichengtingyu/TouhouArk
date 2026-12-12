# STATUS.md — TouhouArk 进度交接
## 1. 里程碑与子步骤
- M3-3e，基线 d6cc032（m3-step3d-clean）。8 名船员、8 件专属家具、8 张进化卡、19 包 27 事件、25 张事件图，清单 66 项。
## 2. 本轮文件
- 早苗船员、登船、打捞、祈雨龛与神风佑航共 5 份 JSON；7 张 PNG 及导入索引。打捞卡按确认保留 salvage_sanae_moriya_flyer。
- 觉的 v2 书桌原路径替换，v1 与家具卡不变。更新 art_manifest 和 5 套内容断言，core、entities、scenes 零改动。
## 3. 验收与待实机验证
- Godot 4.7.2 无头导入与 12 套场景退出码均为 0。2872 passed，0 failed，0 SCRIPT ERROR，0 ERROR。
- 8 张图片导入缓存哈希一致。已覆盖早苗五态、登船结算、专武归属和门控；早苗进化具体数值及觉的新旧外观待 F5 复核。
## 4. 下一步
- F5 验证祈雨龛建拆与形态切换、觉书桌 v2/v1 对照，人工复核后锁档。
