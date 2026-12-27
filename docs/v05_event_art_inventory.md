# TouhouArk · v0.5 第四棒前置美术总账

## 总策划速览摘要

**建议换图 11 张，回收 11 张，外部净新增 332 张。** 按一图一卡，回收也独立建卡，合计新增 343 张卡和 343 个插图键。终态 676 卡、658 键。换图沿用原键，不再计一次。

|来源|磁盘图片|排除|处理|
|---|---|---|---|
|A 新登船|9|全部与主仓相同|另有 ZIP 内 9 个重复成员，勿导入|
|B 老登船|11|0|原位覆盖前先保留 11 份旧图|
|C 新事件|335|3 张已返修|125 海遇、104 日常、103 探查|

三处散图合计 355 张，尺寸异常、非 16∶9、带 Alpha 均为 0。C 净新增 PNG 共 245.05 MiB，Q92 WebP 推算 51.12 MiB，源码工作树约省 **193.93 MiB**。PCK 纹理负载模拟约省 12.14 MiB，需独立实测，不能把源文件节省量记为包体收益。

优先处理觉的旧图指纹、探查目录仅扫 PNG、全局与非访客数量断言、按历史批次求和的断言。运行时已支持递归 WebP。第 4 节列出源码行号。

基线为 v0.5-crew-and-events / 77be661。实读 data/crew 共 35 人、data/synergies 共 47 个 JSON、data/events 共 232 包 333 卡。data/art_manifest.json 中 sprites 247，event_illustrations 315，后者路径集合与磁盘递归 PNG 集合相等。本次仅静态检查。路径、键与计数凡标“拟”均为后续提案。

## 1 · 新登船图

A 为 `E:\TouhouArk_ArtStaging\新增角色差分\TouhouArk_arrival_illustrations`。递归未见说明文本。ZIP 只在内存读取。按 28B 测试 EXPECTED_NEW_SIG 提取名单，再按角色全名或标准文件名对应。① 同字节 9 张散图及 9 个包内成员，② 像素不同 0，③ 额外角色 0。

|来源|文件|ID|同名|格式|像素|模式|字节|SHA256|结论|
|---|---|---|---|---|---|---|---|---|---|
|散图|evt_crew_lunasa_prismriver_arrival.png|lunasa_prismriver|是|PNG|800×450|RGB 无α|776266|b1b0365e41bc480c45caf9aa452b0c919af70af548ca1aa72d41fd0d0d88bf26|①|
|散图|evt_crew_lyrica_prismriver_arrival.png|lyrica_prismriver|是|PNG|800×450|RGB 无α|819139|3d7b8e4d9ab26eaddb5565f0e3909c55aba8d0a435aabd9c3b035987f31ffed3|①|
|散图|evt_crew_merlin_prismriver_arrival.png|merlin_prismriver|是|PNG|800×450|RGB 无α|809638|ab66df7ccef7d5dc546a1213d80262a941eb110ff9cee6b4268487b19edd124e|①|
|散图|斯塔·萨菲亚登船.png|star_sapphire|否|PNG|800×450|RGB 无α|692744|73682716992f2ecc2921d3a7182b33abcdc875e03ece0280545c2129172ee788|①|
|散图|橙登船.png|chen|否|PNG|800×450|RGB 无α|695667|bee64837c06c4e2d1d5f2461066433cb0cdf7d30a46d00bf7dd7618b88101ec5|①|
|散图|爱塔妮缇·拉尔瓦登船.png|eternity_larva|否|PNG|800×450|RGB 无α|703046|de81f7774dbc1fa84333aca6af32b41db575a7b764ca63587dc33c2212bc41b6|①|
|散图|莉莉白登船.png|lily_white|否|PNG|800×450|RGB 无α|655944|9e87aa8b23543b522d31fa8eaa99c9699b1e4ede05cdb91258b6650e3a7c9d32|①|
|散图|蕾蒂·霍瓦特洛克登船图 .png|letty_whiterock|否|PNG|800×450|RGB 无α|790899|6e0538b40e46a588ff4fdc22ab3ae8b8a3eec72c69bee45da1fa873a3e3c31e6|①|
|散图|露娜·切路德登船图 .png|luna_child|否|PNG|800×450|RGB 无α|626884|c26c6595573fd3825d98af83052d8b08b48cb57d91b90c14ecccc5ea51cda5ab|①|
|ZIP|evt_crew_chen_arrival.png|chen|是|PNG|800×450|RGB 无α|695667|bee64837c06c4e2d1d5f2461066433cb0cdf7d30a46d00bf7dd7618b88101ec5|①|
|ZIP|evt_crew_eternity_larva_arrival.png|eternity_larva|是|PNG|800×450|RGB 无α|703046|de81f7774dbc1fa84333aca6af32b41db575a7b764ca63587dc33c2212bc41b6|①|
|ZIP|evt_crew_letty_whiterock_arrival.png|letty_whiterock|是|PNG|800×450|RGB 无α|790899|6e0538b40e46a588ff4fdc22ab3ae8b8a3eec72c69bee45da1fa873a3e3c31e6|①|
|ZIP|evt_crew_lily_white_arrival.png|lily_white|是|PNG|800×450|RGB 无α|655944|9e87aa8b23543b522d31fa8eaa99c9699b1e4ede05cdb91258b6650e3a7c9d32|①|
|ZIP|evt_crew_luna_child_arrival.png|luna_child|是|PNG|800×450|RGB 无α|626884|c26c6595573fd3825d98af83052d8b08b48cb57d91b90c14ecccc5ea51cda5ab|①|
|ZIP|evt_crew_lunasa_prismriver_arrival.png|lunasa_prismriver|是|PNG|800×450|RGB 无α|776266|b1b0365e41bc480c45caf9aa452b0c919af70af548ca1aa72d41fd0d0d88bf26|①|
|ZIP|evt_crew_lyrica_prismriver_arrival.png|lyrica_prismriver|是|PNG|800×450|RGB 无α|819139|3d7b8e4d9ab26eaddb5565f0e3909c55aba8d0a435aabd9c3b035987f31ffed3|①|
|ZIP|evt_crew_merlin_prismriver_arrival.png|merlin_prismriver|是|PNG|800×450|RGB 无α|809638|ab66df7ccef7d5dc546a1213d80262a941eb110ff9cee6b4268487b19edd124e|①|
|ZIP|evt_crew_star_sapphire_arrival.png|star_sapphire|是|PNG|800×450|RGB 无α|692744|73682716992f2ecc2921d3a7182b33abcdc875e03ece0280545c2129172ee788|①|

压缩包名为 TouhouArk_arrival_illustrations.zip。

### 主仓 14 张反查

缺件表示 A 未提供，主仓已有。

|ID|现役路径|主仓 SHA256|A 覆盖|
|---|---|---|---|
|chen|assets/sprites/events/evt_crew_chen_arrival.png|bee64837c06c4e2d1d5f2461066433cb0cdf7d30a46d00bf7dd7618b88101ec5|散图及 ZIP|
|daiyousei|assets/sprites/events/evt_crew_daiyousei_arrival.png|8edf6a10fb067ddedf952cda09e88c13b184caee56b1866e41404d8dea40e2a6|缺件|
|eternity_larva|assets/sprites/events/evt_crew_eternity_larva_arrival.png|de81f7774dbc1fa84333aca6af32b41db575a7b764ca63587dc33c2212bc41b6|散图及 ZIP|
|letty_whiterock|assets/sprites/events/evt_crew_letty_whiterock_arrival.png|6e0538b40e46a588ff4fdc22ab3ae8b8a3eec72c69bee45da1fa873a3e3c31e6|散图及 ZIP|
|lily_white|assets/sprites/events/evt_crew_lily_white_arrival.png|9e87aa8b23543b522d31fa8eaa99c9699b1e4ede05cdb91258b6650e3a7c9d32|散图及 ZIP|
|luna_child|assets/sprites/events/evt_crew_luna_child_arrival.png|c26c6595573fd3825d98af83052d8b08b48cb57d91b90c14ecccc5ea51cda5ab|散图及 ZIP|
|lunasa_prismriver|assets/sprites/events/evt_crew_lunasa_prismriver_arrival.png|b1b0365e41bc480c45caf9aa452b0c919af70af548ca1aa72d41fd0d0d88bf26|散图及 ZIP|
|lyrica_prismriver|assets/sprites/events/evt_crew_lyrica_prismriver_arrival.png|3d7b8e4d9ab26eaddb5565f0e3909c55aba8d0a435aabd9c3b035987f31ffed3|散图及 ZIP|
|merlin_prismriver|assets/sprites/events/evt_crew_merlin_prismriver_arrival.png|ab66df7ccef7d5dc546a1213d80262a941eb110ff9cee6b4268487b19edd124e|散图及 ZIP|
|mystia|assets/sprites/events/evt_crew_mystia_arrival.png|42a0c307dd7b53061fef67457610c60a36819e79477c8a3fd4f27bbc8c6810f0|缺件|
|rumia|assets/sprites/events/evt_crew_rumia_arrival.png|48314ad87ac10c05c7ba02ae2cbdaf789eff8e2ef5c11ef1ebcbccb97543c2cf|缺件|
|star_sapphire|assets/sprites/events/evt_crew_star_sapphire_arrival.png|73682716992f2ecc2921d3a7182b33abcdc875e03ece0280545c2129172ee788|散图及 ZIP|
|sunny_milk|assets/sprites/events/evt_crew_sunny_milk_arrival.png|e4f9e6af1b176bb183eeee4e38bdc9e77adf8cd9a458f9357e424766379840de|缺件|
|wriggle|assets/sprites/events/evt_crew_wriggle_arrival.png|f85a17df1940b88bd751bbb8ab0430494fccf5e6f11265d02052f2d6e7e537f5|缺件|

## 2 · 老登船图与回收

B 为 `E:\TouhouArk_ArtStaging\新增角色差分\TouhouArk替换老角色登船图\final`。按序号后的 ID 反查清单，全部命中 special 子目录，未匹配 0。全部不同于现役字节。

|文件|格式|尺寸|模式|字节|新 SHA256|比例|现役键|现役路径|
|---|---|---|---|---|---|---|---|---|
|01_marisa_boarding.png|PNG|800×450|RGB 无α|899132|1ca3c7859e2b63d493e76cc1685a0ce19f50dcbfe432ca0441066d144d77d620|16∶9|evt_crew_marisa_arrival|res://assets/sprites/events/special/evt_crew_marisa_arrival.png|
|02_reisen_boarding.png|PNG|800×450|RGB 无α|855994|ba747cacaec295ea815d314af3c6c169649d7b226c77d2b75e8ee5adfb2e2583|16∶9|evt_crew_reisen_arrival|res://assets/sprites/events/special/evt_crew_reisen_arrival.png|
|03_youmu_boarding.png|PNG|800×450|RGB 无α|782502|0489a0c1611ac839c8f4c14e532f866fb90ec0e59352ad1e14e66132c873cfb7|16∶9|evt_crew_youmu_arrival|res://assets/sprites/events/special/evt_crew_youmu_arrival.png|
|04_satori_boarding.png|PNG|800×450|RGB 无α|800743|0dfaed24c27806617cfa6dc63a37d3336e9d646dfd0991ec5596ea234904aa8e|16∶9|evt_crew_satori_arrival|res://assets/sprites/events/special/evt_crew_satori_arrival.png|
|05_koishi_boarding.png|PNG|800×450|RGB 无α|864251|cc824d6f1e7cb40593e334544bf7a816592c3d4d39fbc48659c02144cf59f818|16∶9|evt_crew_koishi_arrival|res://assets/sprites/events/special/evt_crew_koishi_arrival.png|
|06_remilia_boarding.png|PNG|800×450|RGB 无α|827900|229f4260b3bb37012309d69f045a4f3f61c900798b1899bddfedb47de83e3862|16∶9|evt_crew_remilia_arrival|res://assets/sprites/events/special/evt_crew_remilia_arrival.png|
|07_flandre_boarding.png|PNG|800×450|RGB 无α|844654|7f1c9dd654a00b77f671807bfc2931841bf926135aa33eb86e8c6c35219eb9cf|16∶9|evt_crew_flandre_arrival|res://assets/sprites/events/special/evt_crew_flandre_arrival.png|
|08_orin_boarding.png|PNG|800×450|RGB 无α|843365|b81ef62af889153ae50371258c106678b166b38637ac6c0b68420a617f5eebfc|16∶9|evt_crew_orin_arrival|res://assets/sprites/events/special/evt_crew_orin_arrival.png|
|09_sanae_boarding.png|PNG|800×450|RGB 无α|867920|b0421d5aad1d64f67d1727e1fc056245371520671d0fb2d404ea64f408d3465b|16∶9|evt_crew_sanae_arrival|res://assets/sprites/events/special/evt_crew_sanae_arrival.png|
|10_murasa_boarding.png|PNG|800×450|RGB 无α|897466|c800616a97abac72619a124ad1d84cb73328895ac812f512bd970138523eac27|16∶9|evt_crew_murasa_arrival|res://assets/sprites/events/special/evt_crew_murasa_arrival.png|
|11_nitori_boarding.png|PNG|800×450|RGB 无α|915598|c4c1e521e8d6a450f536a942b43b3e17ef959755fca4d69e6118db6739a6c4c0|16∶9|evt_crew_nitori_arrival|res://assets/sprites/events/special/evt_crew_nitori_arrival.png|

### 被替换老登船图回收转卡清单

出场按卡去重，计 speaker_card_id、dispatch_crew_ids 和顶层 crew_onboard / crew_not_onboard 的 card_id 并集。包含被条件指向的人，不计正文提及或动态船长。船/海为 day_start 各门控命中数。先补较少的一桶，持平按画面。旧图均有海景，船上版本需把小艇写作离舰短途作业。拟保留 PNG 原字节供指纹核验。

|姓名与 ID|换下文件|旧 SHA256|出场|船|海|拟桶|拟键|拟路径|
|---|---|---|---|---|---|---|---|---|
|雾雨魔理沙 marisa|evt_crew_marisa_arrival.png|c40f0cbbcaa914966b4b2ec83c7ae3044786aa8cf452044524e5277d8b88949f|23|12|0|海|evt_recycled_marisa_arrival|res://assets/sprites/events/recycled/evt_recycled_marisa_arrival.png|
|铃仙·优昙华院·因幡 reisen|evt_crew_reisen_arrival.png|0b73b8cc08e16bc7d6184bea234238b46ab8c39a40e0e4f9852bec42948e8e84|23|10|0|海|evt_recycled_reisen_arrival|res://assets/sprites/events/recycled/evt_recycled_reisen_arrival.png|
|魂魄妖梦 youmu|evt_crew_youmu_arrival.png|3a76db1a07f7b76dc47274bbd5c3befb95f2ee310d8f5e543f38f43194bc5ce9|23|10|0|海|evt_recycled_youmu_arrival|res://assets/sprites/events/recycled/evt_recycled_youmu_arrival.png|
|古明地觉 satori|evt_crew_satori_arrival.png|bf2eefb053480a2e38690cb01bdebfa27c7df885db1d415af0857251cfa54517|27|14|0|海|evt_recycled_satori_arrival|res://assets/sprites/events/recycled/evt_recycled_satori_arrival.png|
|古明地恋 koishi|evt_crew_koishi_arrival.png|a5022bbb560cdae9d8e891775b7d0eb193a913816d24289f825e74ca65f7b81a|32|18|0|海|evt_recycled_koishi_arrival|res://assets/sprites/events/recycled/evt_recycled_koishi_arrival.png|
|蕾米莉亚·斯卡雷特 remilia|evt_crew_remilia_arrival.png|16dd52542f20f3333ba26acb9c148662da4c7df636209c2c34be61bff440d110|31|15|0|海|evt_recycled_remilia_arrival|res://assets/sprites/events/recycled/evt_recycled_remilia_arrival.png|
|芙兰朵露·斯卡雷特 flandre|evt_crew_flandre_arrival.png|8087e78d0df9a844023ee4ddac06c00ccfbfded7256ab04f82738bf2ba7fcba1|30|17|0|海|evt_recycled_flandre_arrival|res://assets/sprites/events/recycled/evt_recycled_flandre_arrival.png|
|火焰猫燐 orin|evt_crew_orin_arrival.png|41abab6ffdc899cdcb29833bd014c6d8ab6b1515e964fa12680c9a166dab21a0|22|12|0|海|evt_recycled_orin_arrival|res://assets/sprites/events/recycled/evt_recycled_orin_arrival.png|
|东风谷早苗 sanae|evt_crew_sanae_arrival.png|7152469d164afcec602e0fbd019ec6867d50547d4cc3470f49d8ed056394aaab|18|10|0|海|evt_recycled_sanae_arrival|res://assets/sprites/events/recycled/evt_recycled_sanae_arrival.png|
|村纱水蜜 murasa|evt_crew_murasa_arrival.png|00f8b714ee5f6eb3821177f8be8f2e1f7cfb2b6571f9752babaf443a5c436c8f|27|13|0|海|evt_recycled_murasa_arrival|res://assets/sprites/events/recycled/evt_recycled_murasa_arrival.png|
|河城荷取 nitori|evt_crew_nitori_arrival.png|bde730296f9035b56617d1e7233474b229d36cd652fb5a8cb71e5f66b27dcef3|24|13|0|海|evt_recycled_nitori_arrival|res://assets/sprites/events/recycled/evt_recycled_nitori_arrival.png|

回收建议为海遇 11 张、船上 0 张。11 人在现有 day_start 均无未上船条件卡，海面构图也适合相遇场景。先核旧 SHA256 并复制到拟路径，核对后再覆盖现役路径。仅保留一份旧图引用，原登船卡继续指向原键。

## 3 · 新事件逐图总账

C 为 `E:\TouhouArk_ArtStaging\新增事件插图\v0.5.0`。目录编号与文件名拼成唯一相对路径。

根目录直存 0 张。父目录含子树，合计只加直存列。唯一说明 MANIFEST.txt 自述 TouhouArk_new14_solo_and_sea_42pcs.zip、800×450、24-bit RGB PNG、§7 Verified。分海遇 14 和单人船上 28，42 条文件名与磁盘一致。其余无说明文本。

|号|相对目录|直存|含子树|净增含子树|说明|
|---|---|---|---|---|---|
|D01|只有老角色13张事件插图返修_20261226|9|13|10|—|
|D02|只有老角色13张事件插图返修_20261226/TouhouArk_早苗御币四张最终返修|4|4|4|—|
|D03|多人海上偶遇|0|63|63|—|
|D04|多人海上偶遇/TouhouArk_sea_encounter_aesthetic_8pcs|8|8|8|—|
|D05|多人海上偶遇/TouhouArk_sea_encounter_aesthetic_batch2_8pcs|8|8|8|—|
|D06|多人海上偶遇/TouhouArk_sea_encounter_groups_8pcs|8|8|8|—|
|D07|多人海上偶遇/TouhouArk_sea_encounter_groups_batch2_10pcs|10|10|10|—|
|D08|多人海上偶遇/TouhouArk_sea_encounter_groups_batch3_8pcs|8|8|8|—|
|D09|多人海上偶遇/TouhouArk_sea_encounter_vet_solo_batch1_10pcs|10|10|10|—|
|D10|多人海上偶遇/TouhouArk_sea_encounter_vet_solo_batch2_11pcs|11|11|11|—|
|D11|多人船上日常事件|0|76|76|—|
|D12|多人船上日常事件/TouhouArk_ship_daily_newchar_8pcs|8|8|8|—|
|D13|多人船上日常事件/TouhouArk_ship_daily_newchar_batch2_8pcs|8|8|8|—|
|D14|多人船上日常事件/TouhouArk_ship_daily_newchar_mega_60pcs|60|60|60|—|
|D15|新角色双人船上事件图|0|93|93|—|
|D16|新角色双人船上事件图/TouhouArk_duo_all_13pcs|13|13|13|—|
|D17|新角色双人船上事件图/TouhouArk_duo_batch10_10pcs|10|10|10|—|
|D18|新角色双人船上事件图/TouhouArk_duo_batch3_10pcs|10|10|10|—|
|D19|新角色双人船上事件图/TouhouArk_duo_batch4_10pcs|10|10|10|—|
|D20|新角色双人船上事件图/TouhouArk_duo_batch5_10pcs|10|10|10|—|
|D21|新角色双人船上事件图/TouhouArk_duo_batch6_10pcs|10|10|10|—|
|D22|新角色双人船上事件图/TouhouArk_duo_batch7_10pcs|10|10|10|—|
|D23|新角色双人船上事件图/TouhouArk_duo_batch8_10pcs|10|10|10|—|
|D24|新角色双人船上事件图/TouhouArk_duo_batch9_10pcs|10|10|10|—|
|D25|新角色海上偶遇图+单人船上事件|0|42|42|MANIFEST.txt|
|D26|新角色海上偶遇图+单人船上事件/01_sea_encounter_new14|14|14|14|—|
|D27|新角色海上偶遇图+单人船上事件/02_solo_ship_events_new14|28|28|28|—|
|D28|海上偶遇|0|48|48|—|
|D29|海上偶遇/TouhouArk_sea_encounters_chibi_48pcs|48|48|48|—|

### 返修包隔离

下列 3 张主仓同名同 SHA256，禁止再入。

|目录|主仓路径|共用 SHA256|
|---|---|---|
|D01|assets/sprites/events/dispatch_duo/evt_duo_sakuya_satori_time_mind.png|2a8ed4a0584ec6176abf656d6527fdd1f3c93f63de35ae3f0360223d1da41037|
|D01|assets/sprites/events/dispatch_duo/evt_duo_satori_utsuho_forgotten_instruction.png|1276620dff277ca9c0048ad6fbf2fb300625831dc95dfb8dca9ebff1ac5538cc|
|D01|assets/sprites/events/dispatch_duo/evt_duo_utsuho_youmu_glowing_radish.png|81373b6c89961f9b248f1e0f3a70b2fd293d1580e6473a0d9da0b110874d186b|

|目录|返修包剩余 10 张，已计入净增|拟归属|
|---|---|---|
|D01|evt_duo_alice_flandre_crystal_sewing.png|探|
|D01|evt_duo_flandre_sakuya_tea_splash.png|探|
|D01|evt_duo_marisa_satori_secret_collection.png|探|
|D01|evt_duo_reimu_utsuho_sun_offering.png|探|
|D01|evt_duo_rin_utsuho_ghost_lantern.png|探|
|D01|evt_duo_seija_utsuho_gravity_sun.png|探|
|D02|evt_duo_koishi_sanae_unseen_miracle.png|探|
|D02|evt_duo_sanae_satori_faith_detector.png|探|
|D02|evt_duo_sanae_seija_reverse_miracle.png|探|
|D02|evt_duo_sanae_tewi_miracle_lottery.png|探|

### 门控和海况图例

海 = day_start 海上偶遇，每名可上船者各挂 crew_not_onboard。船 = day_start 船上日常，每人各挂 crew_onboard。探 = dispatch_duo，名单写入 dispatch_crew_ids。本批双人图按原返修图先例拟作探查，写卡时需给甲板画面补足探查叙事。多人船上日常按目录保留，无明确 3+ 探查或纯物件 salvage 候选。

ID 列仅用 data/crew 现有 ID。按文件名短名匹配，† 为群名、组合或别名推定，待核实。26 张 group 图另看缩略图。okuu 暂映射 utsuho，rin 暂映射 orin。未确认任何纯海上 NPC，NPC 栏 — 表示无明确证据，后续确认的名单外人物不挂船员条件。

天气列为主题候选。实际条件用 forecast_has_chip.params.chip_type，以下取自 data/weather_cards.json。共享芯片会跨天气命中，勿硬锁。冰饮、乐器、魔法等道具联想仅供选题。

|天气 ID|建议芯片|同芯片其他天气|现有顶层条件次数|
|---|---|---|---|
|rogue_wave|periodic_hazard_burst|vortex_surge|4|
|thunderstorm|periodic_power_surge|—|4|
|reef_scrape|hazard_target_bias|—|3|
|dense_fog|crew_vision_limit|—|1|
|vortex_surge|periodic_hazard_burst|rogue_wave|4|
|cold_snap|cold_deck_slip|—|1|
|driftwood_algae|periodic_pump_impairment|cold_snap|1|
|ghost_tide|tide_draft_pressure|—|1|

### 净新增 332 张

逐张对照主仓文件名、忽略大小写的无扩展名键、清单键和文件 SHA256。碰撞列依次为主仓同名、主仓同哈希。C 内部另查同名和哈希，净增均为 0。所有行无需裁切或缩放。

#### D01 · 只有老角色13张事件插图返修_20261226

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_duo_alice_flandre_crystal_sewing.png|PNG|800×450|RGB 无α|825353|76d74a8e2e8d7b526e8677a11d45452069f1d091f93991ab677055e828431cf0|0/0|探|alice, flandre|—|—|
|evt_duo_flandre_sakuya_tea_splash.png|PNG|800×450|RGB 无α|856878|92b24be5a8c1a0c4143c651beabab8135bdb2217de5e51a21e9d0b519947b15f|0/0|探|flandre, sakuya|—|—|
|evt_duo_marisa_satori_secret_collection.png|PNG|800×450|RGB 无α|840294|77738e4dc4e5d70cd86bb5ec297e91f3125454069fea9dd166b30cd6d2f0fe23|0/0|探|marisa, satori|—|—|
|evt_duo_reimu_utsuho_sun_offering.png|PNG|800×450|RGB 无α|869481|6f6fab8d8bb8a2ee6b0f4d93b2fd64649b2192a441665979ecfb15c3a1e572b4|0/0|探|reimu, utsuho|—|—|
|evt_duo_rin_utsuho_ghost_lantern.png|PNG|800×450|RGB 无α|870372|30dcd35ee40cdc6ec2d37c213d10bf5dbbe4b17fd975d5f3b2df93e60b47b165|0/0|探|orin, utsuho †|—|ghost_tide|
|evt_duo_seija_utsuho_gravity_sun.png|PNG|800×450|RGB 无α|852971|e70522f8279a12c781e33142bfda079ca983e0aa0e192dbb6cf473dc5f097fc2|0/0|探|seija, utsuho|—|—|

#### D02 · TouhouArk_早苗御币四张最终返修

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_duo_koishi_sanae_unseen_miracle.png|PNG|800×450|RGB 无α|822768|017a35a1d5f0b6b50ff4a6db16f1c76e6f500c2345556328dbba3a7ddbb33f48|0/0|探|koishi, sanae|—|—|
|evt_duo_sanae_satori_faith_detector.png|PNG|800×450|RGB 无α|875223|a20c5bef74839874944020402db8fa0541998b2c9edb7784137a544863522288|0/0|探|sanae, satori|—|—|
|evt_duo_sanae_seija_reverse_miracle.png|PNG|800×450|RGB 无α|862003|5586c4cb29df95e25a89b03bc4e3a32ff0d533dddb0913f5067617c9a9b44951|0/0|探|sanae, seija|—|—|
|evt_duo_sanae_tewi_miracle_lottery.png|PNG|800×450|RGB 无α|843156|2e91035aa75d3ef25df137dde45d30bd091f5af23fd19a7457bd37128a6184d5|0/0|探|sanae, tewi|—|—|

#### D04 · TouhouArk_sea_encounter_aesthetic_8pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_sea_aesthetic_letty_lily_star_seasons.png|PNG|800×450|RGB 无α|688334|caadb0dd0aa61153896840d05f51fd7d0360d35d8a98039ae650364536f4befc|0/0|海|letty_whiterock, lily_white, star_sapphire|—|—|
|evt_sea_aesthetic_marisa_alice_starlight_voyage.png|PNG|800×450|RGB 无α|682415|d71bc49b50a6799513fff303c90e8caeafe8ba2e4f71512aba8680495a5ebf15|0/0|海|marisa, alice|—|—|
|evt_sea_aesthetic_patchouli_koakuma_candle_barge.png|PNG|800×450|RGB 无α|688422|1bc5364eb34bf039c2c5cc8eb6be34ce8665f8a30186e91da1deeddf4167f50c|0/0|海|patchouli, koakuma|—|—|
|evt_sea_aesthetic_reimu_sanae_dawn_shrine.png|PNG|800×450|RGB 无α|723735|8c3c5e012141b8c81f1a919cbdef1a12a100b28b2bba9e19f8e9578b25246e05|0/0|海|reimu, sanae|—|—|
|evt_sea_aesthetic_reisen_tewi_silver_moon.png|PNG|800×450|RGB 无α|681052|294ce6ffccf6967da443e6ada887299897d4df3e98f28e72e4745ee0ed6d5ecd|0/0|海|reisen, tewi|—|—|
|evt_sea_aesthetic_remilia_sakuya_crimson_tide.png|PNG|800×450|RGB 无α|703500|3032283cb464a4b61f5ad48c1f5367c569bee015e393dacc47b57f0472695b45|0/0|海|remilia, sakuya|—|—|
|evt_sea_aesthetic_satori_koishi_mirror_dusk.png|PNG|800×450|RGB 无α|658898|09d0624fdc4d3c18cfdcfd8cfa8f75dcd08056987b0e757a6d10c027e69cc233|0/0|海|satori, koishi|—|—|
|evt_sea_aesthetic_youmu_lunasa_sakura_ferry.png|PNG|800×450|RGB 无α|637125|71ea42f075e6a40b9b5a22aac4167ff2b954e5a27acf3cebf0b3af2ed0d46416|0/0|海|youmu, lunasa_prismriver|—|—|

#### D05 · TouhouArk_sea_encounter_aesthetic_batch2_8pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_sea_aesthetic_daiyousei_cirno_larva_ice_blossom.png|PNG|800×450|RGB 无α|722357|52c43c56db19967bfad1236fe0fceb4096cbaf7c8635fbb366e87be70d0e28f3|0/0|海|daiyousei, cirno, eternity_larva|—|cold_snap|
|evt_sea_aesthetic_luna_sunny_merlin_twilight_concert.png|PNG|800×450|RGB 无α|687168|f298fbdaa4867450ae936e616d560093c0af428e6cb2038d5859e5d1e6845b02|0/0|海|luna_child, sunny_milk, merlin_prismriver|—|—|
|evt_sea_aesthetic_lyrica_koishi_flandre_starlight_trio.png|PNG|800×450|RGB 无α|707083|7fdea1762406f63d522c9d824dc1f4ca697015bd29ef80766d0af4fe57f8d758|0/0|海|lyrica_prismriver, koishi, flandre|—|—|
|evt_sea_aesthetic_meiling_youmu_dawn_mist.png|PNG|800×450|RGB 无α|650967|7a716ce961220b53aeceaa15da10ff6a06a0e69028e09af38a8fe094cd05ed58|0/0|海|meiling, youmu|—|dense_fog|
|evt_sea_aesthetic_murasa_okuu_nitori_aurora_voyage.png|PNG|800×450|RGB 无α|698600|1bf1497a19e0d0131291506ba75fd008879e37042ef6cae2320bffc52bed72b6|0/0|海|murasa, utsuho, nitori †|—|—|
|evt_sea_aesthetic_orin_sakuya_satori_remilia_crimson_barge.png|PNG|800×450|RGB 无α|655073|c250c08b5c589d1c4d8d71b210e19b961438bde05632736ab4a3f9c57f207560|0/0|海|orin, sakuya, satori, remilia|—|—|
|evt_sea_aesthetic_reisen_lunasa_silver_violin.png|PNG|800×450|RGB 无α|614391|7db84aa3bd677d97209b9196e55e408057d19bb788c9ef6b6adb400036037705|0/0|海|reisen, lunasa_prismriver|—|—|
|evt_sea_aesthetic_seija_rumia_mystia_firefly_night.png|PNG|800×450|RGB 无α|640721|cb00e43c17c925e40430eb113feb9a1106c2a0bf515406521337c5f4bba7ff96|0/0|海|seija, rumia, mystia|—|—|

#### D06 · TouhouArk_sea_encounter_groups_8pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_sea_group_baka_squad_iceberg.png|PNG|800×450|RGB 无α|767873|d729ab46ba0450e75796dea36210ce4a94e312a57ab2781c7b78864cad48512e|0/0|海|rumia, cirno, daiyousei, wriggle, mystia †|—|cold_snap|
|evt_sea_group_chireiden_lava_raft.png|PNG|800×450|RGB 无α|733801|97eca7b7df8b9e7d5d87a313a18aae34ea74e0d776bd4c357e9037fbcdc28cfb|0/0|海|orin, satori, koishi, utsuho †|—|—|
|evt_sea_group_eientei_rabbits_boat.png|PNG|800×450|RGB 无α|772750|e2e9dce8043b0f4e0e1aecd7ee6c6e5250191784e5cdeb348314800252c526b0|0/0|海|reisen, tewi †|—|—|
|evt_sea_group_fairy_wars_sea_skirmish.png|PNG|800×450|RGB 无α|771716|ffc7873fabae3bf2ee0a643d79257be60f51b1af31fdb002718bea1721f49d5a|0/0|海|cirno, sunny_milk, star_sapphire, luna_child †|—|—|
|evt_sea_group_prismriver_ghost_concert.png|PNG|800×450|RGB 无α|735297|0d114699e2670f9fdccb5db537d63d4c98330bd407e7a0c99ac5a66a829c36ff|0/0|海|lunasa_prismriver, merlin_prismriver, lyrica_prismriver †|—|ghost_tide|
|evt_sea_group_sdm_crimson_gondola.png|PNG|800×450|RGB 无α|716297|bdbc5a5136fdcc2bdc08f3d8f108fd1d1ba5eeeb37d654bc0a71499b8c00e6a6|0/0|海|remilia, sakuya, flandre, patchouli, meiling †|—|—|
|evt_sea_group_seasonal_fairies_tide.png|PNG|800×450|RGB 无α|740407|94452b7f1afa32ad2bb4ee029cf8f07f3ca5ed0fd7c0cb7038b7287dc1d65c1d|0/0|海|letty_whiterock, lily_white, eternity_larva, daiyousei †|—|—|
|evt_sea_group_three_fairies_mirage_raft.png|PNG|800×450|RGB 无α|760307|9e582974992eef0300d53c38487b94394c89b4613365f7a00bea4277eec82615|0/0|海|sunny_milk, star_sapphire, luna_child †|—|—|

#### D07 · TouhouArk_sea_encounter_groups_batch2_10pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_sea_group_aquatic_salvage_crew.png|PNG|800×450|RGB 无α|800990|4315f419f8b061dc9bb5332545aa23fa2ee567ad68b454d649a549ed92d94d1c|0/0|海|murasa, nitori, sanae †|—|—|
|evt_sea_group_blade_guards_sparring.png|PNG|800×450|RGB 无α|769319|2b1bc072006d5e81c109b31a75a9526a8abbb1481d1bf7a78fe412528ca4e19e|0/0|海|youmu, sakuya, meiling †|—|—|
|evt_sea_group_chaos_pranksters_flip.png|PNG|800×450|RGB 无α|742394|6bc79ce0e2fa9eee8d33f9c62d5f64f31a9c4929bfc63a72e9c94819eccd06e3|0/0|海|seija, tewi, koishi †|—|—|
|evt_sea_group_incident_resolvers_patrol.png|PNG|800×450|RGB 无α|774389|83d97cb7c82ce1f36e95c178dc48e2659de61ad256bd740ea883d0c1b346dc6a|0/0|海|reimu, marisa, sanae †|—|—|
|evt_sea_group_magicians_floating_library.png|PNG|800×450|RGB 无α|770429|0186d27fa0546c4f3c86f9d277c024896e26dffa56fed5e1fa995b2e07b6a6b0|0/0|海|patchouli, alice, koakuma, marisa †|—|—|
|evt_sea_group_moon_trio_lunar_serenade.png|PNG|800×450|RGB 无α|668217|691cd5adde2e4f61fa5a9125f9d100324bbd3f959caccc81117e014b88467292|0/0|海|lunasa_prismriver, reisen, luna_child †|—|—|
|evt_sea_group_nocturnal_yokai_drift.png|PNG|800×450|RGB 无α|656863|7a152d04e34edfeb4c66185437c36a771c2dac8ed4162f58b3e202cc38b3ea5b|0/0|海|rumia, mystia, wriggle †|—|—|
|evt_sea_group_star_trio_starlight_jam.png|PNG|800×450|RGB 无α|744785|8fedcf1a0528bd0f9290a6da62585d6f248ff2bf5b30f285bc1af79214637dc2|0/0|海|marisa, lyrica_prismriver, star_sapphire †|—|—|
|evt_sea_group_sun_moon_star_sextet.png|PNG|800×450|RGB 无α|735885|9a21b8b3ba46260379f3f91c616e99d930614847c965238ae4285f2bb1e7eadc|0/0|海|lunasa_prismriver, luna_child, merlin_prismriver, sunny_milk, lyrica_prismriver, star_sapphire †|—|—|
|evt_sea_group_sun_trio_solar_fanfare.png|PNG|800×450|RGB 无α|791347|f3c27a261987b4fcd2af9c3e7715f0c22c5d27b044d32d91eacef70df4346f6c|0/0|海|sunny_milk, merlin_prismriver, utsuho †|—|—|

#### D08 · TouhouArk_sea_encounter_groups_batch3_8pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_sea_group_cat_duo_fishing_frenzy.png|PNG|800×450|RGB 无α|780538|4d08982a1cb6aedd7405629ce6ddb79b66d8278b9c5f69525a023c31992da340|0/0|海|cirno, daiyousei, chen, orin †|—|—|
|evt_sea_group_chireiden_eientei_tea.png|PNG|800×450|RGB 无α|734727|10938b2621c58fc176ef21cbe0fd0e8bef0cfdd3270b60e83bc59939f554ffba|0/0|海|satori, koishi, tewi, reisen †|—|—|
|evt_sea_group_ghost_captain_convoy.png|PNG|800×450|RGB 无α|758543|f489dc9d5a2447ef092dc3b3d53073f3f668906515c5d2ecbb6bb3e8cd763ff4|0/0|海|murasa, merlin_prismriver, lyrica_prismriver, mystia †|—|ghost_tide|
|evt_sea_group_kappa_paddlewheel_test.png|PNG|800×450|RGB 无α|787126|45a38e683a4cf56d3729fdf923537f95a04536ffc9af8ab7b68bcd0b4095adca|0/0|海|wriggle, marisa, sunny_milk, nitori †|—|—|
|evt_sea_group_library_sea_relocation.png|PNG|800×450|RGB 无α|793827|d4a9a8c35e36efab645d1a713c6f5c95ec18c240d4e67c8e9eeadc0a224cc159|0/0|海|patchouli, seija, koakuma, alice †|—|—|
|evt_sea_group_scarlet_nether_moonview.png|PNG|800×450|RGB 无α|769718|756cc6d5484ac838b5b8b9849eebaa5af5ecb3ff22abb2293ddfb60f4312426d|0/0|海|lunasa_prismriver, youmu, remilia, flandre †|—|—|
|evt_sea_group_six_heroines_radial_raft.png|PNG|800×450|RGB 无α|785145|862ff8d5d281fb1e5180bdf2d64d3d68f1cbc1d3e8f4e4dfc7cfdd8231a3ed5f|0/0|海|sakuya, youmu, sanae, marisa, reimu, reisen †|—|—|
|evt_sea_group_winter_spring_tug.png|PNG|800×450|RGB 无α|728206|2efc88b21f806197aa17480105deea8e57091fb1ae7ff9f8a64b1505e56b61c3|0/0|海|letty_whiterock, cirno, lily_white, eternity_larva †|—|cold_snap|

#### D09 · TouhouArk_sea_encounter_vet_solo_batch1_10pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_sea_solo_flandre_prism_sea.png|PNG|800×450|RGB 无α|751735|0f1da638c7fdb469334679475a9ab44f099a587a3d5d5aca330ed4a1a1a97fdd|0/0|海|flandre|—|—|
|evt_sea_solo_marisa_comet_skim.png|PNG|800×450|RGB 无α|751686|189cb3771c52dd98b078f5da5a9664ee280c05d06dd4c92fcfadbe27311a36cf|0/0|海|marisa|—|—|
|evt_sea_solo_patchouli_grimoire_raft.png|PNG|800×450|RGB 无α|693272|4e4565c468da3c364d048c0b3b281b50c814aa0182ff52262b6e1a5fb862f7a0|0/0|海|patchouli|—|—|
|evt_sea_solo_reimu_drifting_torii.png|PNG|800×450|RGB 无α|654518|a62a835ee7925e8f63901c99353a9c9e49440c0fa9c988e06bed1957d244b2a7|0/0|海|reimu|—|—|
|evt_sea_solo_reisen_lunar_mirage.png|PNG|800×450|RGB 无α|646888|2c5daf52a5db5b9912162b49666def4230b3575577fb30851ddb2cf633d88a7e|0/0|海|reisen|—|—|
|evt_sea_solo_remilia_crimson_parasol.png|PNG|800×450|RGB 无α|760464|c1e7790feee168af0ef72398b2019480d511dbe5a16d5b50cd3c4a29437664c7|0/0|海|remilia|—|—|
|evt_sea_solo_sakuya_frozen_wave.png|PNG|800×450|RGB 无α|597265|3de64079adc76b17892c1d2592694d060be07fbd74623700f1c6992928606875|0/0|海|sakuya|—|cold_snap|
|evt_sea_solo_sanae_parting_sea.png|PNG|800×450|RGB 无α|804481|7c5a065c80f75d54b8513b0a0ba8786872f2869d0c1bc14b22acd5bbe0f6bb43|0/0|海|sanae|—|—|
|evt_sea_solo_tewi_lucky_barrel.png|PNG|800×450|RGB 无α|724081|261b26ffdce0dd29075c8470051f14252c1b50d5e112253cffc253cf0490db17|0/0|海|tewi|—|—|
|evt_sea_solo_youmu_mist_blade.png|PNG|800×450|RGB 无α|710245|6b159eb42d45317af75b9103fc18522232101e7177c36261ed8bc8039a3dc936|0/0|海|youmu|—|dense_fog|

#### D10 · TouhouArk_sea_encounter_vet_solo_batch2_11pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_sea_solo_alice_doll_armada.png|PNG|800×450|RGB 无α|679187|5e487ee656d329f834fbc093acc63f0b11488dad297566ba9b23acebca357b93|0/0|海|alice|—|—|
|evt_sea_solo_cirno_ice_fortress.png|PNG|800×450|RGB 无α|714684|dedd4c77e9a5f07cf758048596707760512df36ab56df3962dd212365006aab1|0/0|海|cirno|—|cold_snap|
|evt_sea_solo_koakuma_drift_books.png|PNG|800×450|RGB 无α|790564|30b14e26edebcc0e30b26b63f9801288c16286db0ec303bf097605bc645bd4ce|0/0|海|koakuma|—|—|
|evt_sea_solo_koishi_sea_jellyfish.png|PNG|800×450|RGB 无α|642710|f68ff82cb94c5164ff033372cfedd6f12ed16cce734f26cfb24788ada0954bd2|0/0|海|koishi|—|—|
|evt_sea_solo_meiling_dawn_taiji.png|PNG|800×450|RGB 无α|670632|5264cd55b5a8a1d80308d13ef4fb8ed12fe858ab799a362a825e5d70b09db3c1|0/0|海|meiling|—|—|
|evt_sea_solo_murasa_phantom_anchor.png|PNG|800×450|RGB 无α|758325|525c5c607e229f27eca80e8b3f5a1a2a65a99e7fe5a7fb375cd4b8c288715c8e|0/0|海|murasa|—|ghost_tide|
|evt_sea_solo_nitori_kappa_sub.png|PNG|800×450|RGB 无α|753999|e32f833fef387ee4db86234a1effed424b1d53f71ca0325ec45719a3a1f58b5c|0/0|海|nitori|—|—|
|evt_sea_solo_okuu_solar_beacon.png|PNG|800×450|RGB 无α|711507|07cb8984f7205e9b810c4853bd5656f706b0704ed2c4f9a54e44a1d0e299c3e4|0/0|海|utsuho †|—|—|
|evt_sea_solo_orin_drift_cart.png|PNG|800×450|RGB 无α|736641|19b0555c2809ddf6fa67f39f9a485000c3dedacc7d5dc9f7361388f801c2bb84|0/0|海|orin|—|—|
|evt_sea_solo_satori_mirror_sea.png|PNG|800×450|RGB 无α|635236|bf07da3c81ed85901297f156b9777eedaf978585d1e0d3d0adecf9b57bf658ae|0/0|海|satori|—|—|
|evt_sea_solo_seija_inverted_horizon.png|PNG|800×450|RGB 无α|789869|976ed03f23366935c2c89c87f8ff97a88b05039f6f4c2e350c918830bcd31b78|0/0|海|seija|—|—|

#### D12 · TouhouArk_ship_daily_newchar_8pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_ship_chen_orin_patchouli_yarn_chaos.png|PNG|800×450|RGB 无α|783707|0094e4f21ae0479882da6447778c2b222abbf24553e983076c5cbef923354707|0/0|船|chen, orin, patchouli|—|—|
|evt_ship_daiyousei_cirno_letty_icebox_supply.png|PNG|800×450|RGB 无α|800480|7085225ae57aa46f514173b2e34af827229d40c4694aaae362e7ac8950b9f793|0/0|船|daiyousei, cirno, letty_whiterock|—|—|
|evt_ship_lily_larva_reimu_spring_deck.png|PNG|800×450|RGB 无α|836006|626bbcc6cf1fbce45644a1a0904b8797a46980cf67819b421590e24331459db5|0/0|船|lily_white, eternity_larva, reimu|—|—|
|evt_ship_merlin_meiling_wake_up_trumpet.png|PNG|800×450|RGB 无α|822272|1831f757f3183d6371bd8f74ff103c76abea78d0b6a2880f1809ac7fe6c7aa2a|0/0|船|merlin_prismriver, meiling|—|—|
|evt_ship_mystia_rumia_youmu_galley_skewer.png|PNG|800×450|RGB 无α|811011|91ff17e576a4adffcf70b14367b8e8304eea7e9ce23676bc6e73ac5ef0271859|0/0|船|mystia, rumia, youmu|—|—|
|evt_ship_prismriver_marisa_deck_jam.png|PNG|800×450|RGB 无α|791079|77ca865429399ed333ad33616f6972c0ef787ba2b4ecafac332e54ed1c8451e4|0/0|船|lunasa_prismriver, merlin_prismriver, lyrica_prismriver, marisa †|—|—|
|evt_ship_three_fairies_sakuya_cookie_heist.png|PNG|800×450|RGB 无α|803559|dbf99d91bcec572f483499e3e25979b01e1657a2bf59e12fede9ae0654839055|0/0|船|sunny_milk, luna_child, star_sapphire, sakuya †|—|—|
|evt_ship_wriggle_nitori_firefly_lantern.png|PNG|800×450|RGB 无α|796501|70eb448854659e50f378ccbfa967d899aab36058dbe201031ba71847ba357716|0/0|船|wriggle, nitori|—|—|

#### D13 · TouhouArk_ship_daily_newchar_batch2_8pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_ship_daiyousei_alice_koakuma_sail_mending.png|PNG|800×450|RGB 无α|763694|1cbb2a9a505906a16532a1d90559d21e5dccef79c5bf091444cdb56463ff6736|0/0|船|daiyousei, alice, koakuma|—|—|
|evt_ship_larva_wriggle_sanae_deck_garden.png|PNG|800×450|RGB 无α|808987|42b27287f7e5cfda2c57fd2a93bb07d9c383974bdb5a408a905f38f0216ba296|0/0|船|eternity_larva, wriggle, sanae|—|—|
|evt_ship_lunasa_satori_remilia_rainy_tea.png|PNG|800×450|RGB 无α|780325|15d2f809617d49388fb9b21ab5cbd8a86c2b93bd66afec2a465f120c3374c07a|0/0|船|lunasa_prismriver, satori, remilia|—|—|
|evt_ship_lyrica_koishi_flandre_hammock_jam.png|PNG|800×450|RGB 无α|781772|782dc1222ac34a199d5846496911811455a22d87057bed0e14c11811b09e2e99|0/0|船|lyrica_prismriver, koishi, flandre|—|—|
|evt_ship_mystia_lily_luna_morning_chorus.png|PNG|800×450|RGB 无α|778939|ec3473ad528c1472e2773f4233dc9c7b445a18b3e1635cba6283ebf66f101aa9|0/0|船|mystia, lily_white, luna_child|—|—|
|evt_ship_rumia_seija_chen_upside_down_mess.png|PNG|800×450|RGB 无α|770965|5f094c1dee59eb655a7fce26fb29828d45c1293e6a408d3e9a665e70d5be3ac6|0/0|船|rumia, seija, chen|—|—|
|evt_ship_star_reisen_tewi_radar_prank.png|PNG|800×450|RGB 无α|781270|2181c5e2b792a0a6154e3adce12f79d914a0ac7545432ef614555816cd903e13|0/0|船|star_sapphire, reisen, tewi|—|—|
|evt_ship_sunny_okuu_murasa_boiler_laundry.png|PNG|800×450|RGB 无α|814895|ba89c9275f2f5a4d0f243c60c9b412067d06157a13e3ab73ed5e2dbdc52702f0|0/0|船|sunny_milk, utsuho, murasa †|—|—|

#### D14 · TouhouArk_ship_daily_newchar_mega_60pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_ship_chen_cirno_fish_ice.png|PNG|800×450|RGB 无α|809749|f8c3494e26adb7b5af5d557c38607c5a68c9f07a91c9884547acb48c07a04b03|0/0|船|chen, cirno|—|cold_snap|
|evt_ship_chen_okuu_murasa_helm_lesson.png|PNG|800×450|RGB 无α|822741|ea293c929521c3192e4c5bf2e7adbcf30752c8cea6e77526db4c802b12ed2deb|0/0|船|chen, utsuho, murasa †|—|—|
|evt_ship_chen_orin_rumia_fish_feast.png|PNG|800×450|RGB 无α|798041|689983f364373ad4e4bb37c4b9344db774eceaca9e767068e19f98f3d56c8f37|0/0|船|chen, orin, rumia|—|—|
|evt_ship_chen_reimu_catnip_shrine.png|PNG|800×450|RGB 无α|791000|4aeffbe71c0e9c83f8129ab810a923d5cb1236397624ef6f4a3bcdda4fe3be30|0/0|船|chen, reimu|—|—|
|evt_ship_chen_sakuya_fish_market.png|PNG|800×450|RGB 无α|826429|e37c4c12e535c8b3d7b22de88d19598b18eeaf538ad54c1119e3873b646ffd7f|0/0|船|chen, sakuya|—|—|
|evt_ship_daiyousei_lily_larva_rainbow_deck.png|PNG|800×450|RGB 无α|757723|d65687137cefc2a7005dc371d8d285aa121b93712306b39cbdf32578af2311e3|0/0|船|daiyousei, lily_white, eternity_larva|—|—|
|evt_ship_daiyousei_orin_deck_lanterns.png|PNG|800×450|RGB 无α|757450|12036753a7ddbd6a0fb134256399ded0bdcc6f2405bd113fc10dfb478dcae4d4|0/0|船|daiyousei, orin|—|—|
|evt_ship_daiyousei_reimu_broom_help.png|PNG|800×450|RGB 无α|801761|d03b14c1ab82349f7d470450509450a8936f26faeeb8dd05d70590f7bfe69514|0/0|船|daiyousei, reimu|—|—|
|evt_ship_daiyousei_rumia_hair_ribbon.png|PNG|800×450|RGB 无α|766560|7b5e9844bc88d166d246b2a7b0443db332f9b837944cc4c634d13e46523b8dcc|0/0|船|daiyousei, rumia|—|—|
|evt_ship_daiyousei_sanae_tea_harvest.png|PNG|800×450|RGB 无α|818063|c647c6ea4242b89c87e72a61cd99567cf5848974f195f22514472fe6508f8716|0/0|船|daiyousei, sanae|—|—|
|evt_ship_larva_alice_wing_embroidery.png|PNG|800×450|RGB 无α|801480|21d534898ae87cf9151bc8657e542d2cbff57b23e1bf7bda477f35635b02fe6e|0/0|船|eternity_larva, alice|—|—|
|evt_ship_larva_flandre_stained_glass.png|PNG|800×450|RGB 无α|773629|8e9ddb6ba462b1fe23ac8bfd1532a8c182de17eb447d409599c2cd8111f2ce1b|0/0|船|eternity_larva, flandre|—|—|
|evt_ship_larva_patchouli_pressed_flower.png|PNG|800×450|RGB 无α|812989|60e0963738a72c16e27150c6d193959409fd3c54949616975466a61b7bddcfdd|0/0|船|eternity_larva, patchouli|—|—|
|evt_ship_larva_youmu_butterfly_sword.png|PNG|800×450|RGB 无α|797264|7a796ca090d8c6103c2c300ea9565ed94c1076e057a25a5a704acf45eb1fc432|0/0|船|eternity_larva, youmu|—|—|
|evt_ship_letty_koakuma_book_drying.png|PNG|800×450|RGB 无α|801961|739d1cf7387e70e3356ef72a828b8d1f9878bc4dc085a5e6eb87bbf56dde8192|0/0|船|letty_whiterock, koakuma|—|—|
|evt_ship_letty_murasa_iceberg_lookout.png|PNG|800×450|RGB 无α|722984|6d6bde44cf8ba087d76da4f65e1200cc75c0e9bbdabddeca91846ca7704aac39|0/0|船|letty_whiterock, murasa|—|cold_snap|
|evt_ship_letty_patchouli_alice_winter_knitting.png|PNG|800×450|RGB 无α|776016|7bb37e8e46b1480abad1c9f6a8a824692644ba307b68efbacda8d5d20c040051|0/0|船|letty_whiterock, patchouli, alice|—|cold_snap|
|evt_ship_letty_remilia_iced_wine.png|PNG|800×450|RGB 无α|767227|3d7c78d4db23c42efc9f42ba4a157d43e4ce2c42ca7ea4a5ca83f135e228ac29|0/0|船|letty_whiterock, remilia|—|cold_snap|
|evt_ship_letty_sanae_snow_frog.png|PNG|800×450|RGB 无α|788934|e31808a666c3f8a30dad261ebf8cb5a259983dc520efa96916df8fa41ef826ce|0/0|船|letty_whiterock, sanae|—|cold_snap|
|evt_ship_lily_alice_flower_crown.png|PNG|800×450|RGB 无α|805184|e496703b6f477a34a6ff09f6aaa47657f364bcb17c69044cfdd7b9e498996c8a|0/0|船|lily_white, alice|—|—|
|evt_ship_lily_cirno_youmu_snow_vs_sakura.png|PNG|800×450|RGB 无α|789094|16863d3a3bd4387cbf287fedbc1d5bcacdb43d300b96c3f9f0cc34ac6b8ad886|0/0|船|lily_white, cirno, youmu|—|cold_snap|
|evt_ship_lily_meiling_spring_stretch.png|PNG|800×450|RGB 无α|803110|312d631f87b21353abe2bdc4eff5756b98432c82d75d508d77956aeaec376ab6|0/0|船|lily_white, meiling|—|—|
|evt_ship_lily_reisen_petal_sneeze.png|PNG|800×450|RGB 无α|805410|fe8b2274e55b2d39201880b80b3c3053e21f66a2f9f361f503a2acc586553d68|0/0|船|lily_white, reisen|—|—|
|evt_ship_lily_satori_tea_petals.png|PNG|800×450|RGB 无α|774392|fa09e63e3cbbe463adc29b97109ff1d76e08e202a3cc40da863022a7714365a3|0/0|船|lily_white, satori|—|—|
|evt_ship_luna_meiling_quiet_nap.png|PNG|800×450|RGB 无α|794786|8ca369fa5352a46abc9163c5a22841cc6539786d7f17de689cc70aabee2708b8|0/0|船|luna_child, meiling|—|—|
|evt_ship_luna_reisen_tea_leaves.png|PNG|800×450|RGB 无α|798511|e583de02096497b91db202cd9f7b67385a067708607f386636b60383eb9ec37c|0/0|船|luna_child, reisen|—|—|
|evt_ship_luna_satori_quiet_coffee.png|PNG|800×450|RGB 无α|775096|dcca9f18457853ee6d14463e148d8adc65dd4ae05b36230c7d00f84e75613bf1|0/0|船|luna_child, satori|—|—|
|evt_ship_luna_star_marisa_stargazing_deck.png|PNG|800×450|RGB 无α|798954|d9ee4c0edb21f40357ddfc211d05f4d68dd2d62b216f597f10f6015580153579|0/0|船|luna_child, star_sapphire, marisa|—|—|
|evt_ship_lunasa_merlin_lyrica_teatime.png|PNG|800×450|RGB 无α|779556|9e826bdbbfd51cf1f4a520c00871538e41b8122f2708bb2c1cdff4b5badd833d|0/0|船|lunasa_prismriver, merlin_prismriver, lyrica_prismriver|—|—|
|evt_ship_lunasa_murasa_anchor_shanty.png|PNG|800×450|RGB 无α|773120|03ea182705b262b7c2246c090adb3d6bde1044fb4dc3bd25229352204147d338|0/0|船|lunasa_prismriver, murasa|—|—|
|evt_ship_lunasa_patchouli_lullaby.png|PNG|800×450|RGB 无α|801248|c445c74144ce17640c7accfc1be078a4a3b20dedc2aabed80ac210fdabd0dee1|0/0|船|lunasa_prismriver, patchouli|—|—|
|evt_ship_lunasa_youmu_blade_tuning.png|PNG|800×450|RGB 无α|778928|afffee8d06c45f1460948e604c1a1f93df2e948cc171782db7950a462af6d398|0/0|船|lunasa_prismriver, youmu|—|—|
|evt_ship_lyrica_nitori_synth_gears.png|PNG|800×450|RGB 无α|809209|be9738ece258a9770addc67eb27e81325ac71380dfce0686c049541bf3f3c4a9|0/0|船|lyrica_prismriver, nitori|—|—|
|evt_ship_lyrica_seija_upside_down_keys.png|PNG|800×450|RGB 无α|775765|c3f6ff3c0bbce0f763f4396c03aae7c95d8ab07b06820ff6310d380ff49cb371|0/0|船|lyrica_prismriver, seija|—|—|
|evt_ship_lyrica_tewi_lucky_jingle.png|PNG|800×450|RGB 无α|796219|767658b478f9ec8877c9b1972fc82ade999498d39a78729d62a5231ae413edc7|0/0|船|lyrica_prismriver, tewi|—|—|
|evt_ship_merlin_cirno_snow_fanfare.png|PNG|800×450|RGB 无α|818172|6742e14e8d827eb0508f97cc7f61e1a92edbe6406eb4d726c1038609a3a37f88|0/0|船|merlin_prismriver, cirno|—|cold_snap|
|evt_ship_merlin_okuu_loud_alarm.png|PNG|800×450|RGB 无α|778141|593f40a0f3f99e794e41e3627a177a02099c96f622ea0ca7d96493f85574032f|0/0|船|merlin_prismriver, utsuho †|—|—|
|evt_ship_merlin_tewi_festival_march.png|PNG|800×450|RGB 无α|780429|f5dfe973bfbe7cb249e8e6ccb115603e9202ebcd856d9bd2201f4e663fd73a78|0/0|船|merlin_prismriver, tewi|—|—|
|evt_ship_mystia_chen_grilled_mackerel.png|PNG|800×450|RGB 无α|781586|250eeebe6f2831dd54f647fdf7e49103ee940a1de06b3c4259c4ea1d071d3a3c|0/0|船|mystia, chen|—|—|
|evt_ship_mystia_koakuma_snack_delivery.png|PNG|800×450|RGB 无α|775820|4b5c26d015be7d317067aab25458771fbcb1ebb8714248a5e443b7fc13225b8e|0/0|船|mystia, koakuma|—|—|
|evt_ship_mystia_marisa_campfire_song.png|PNG|800×450|RGB 无α|786246|c242326ce7de9102128e5902513f60de36359dd35eacecca880d42c6df8b7cf6|0/0|船|mystia, marisa|—|—|
|evt_ship_mystia_reisen_earplug_concert.png|PNG|800×450|RGB 无α|783048|9589f02b468d4a316d5d87142d6e4a7a135dc72984a8d3333fae1de6dd0cb5cd|0/0|船|mystia, reisen|—|—|
|evt_ship_mystia_wriggle_letty_lantern_night.png|PNG|800×450|RGB 无α|817322|473fcf1cb8b4979f3eb72c9885daf44cf72e3655f509db37942ca59ee8f9024e|0/0|船|mystia, wriggle, letty_whiterock|—|—|
|evt_ship_prismriver_mystia_deck_band.png|PNG|800×450|RGB 无α|797037|09017a7b771e69c710b2934ee66c4ad5726e2c523d992f596c9bf77a76d62075|0/0|船|lunasa_prismriver, merlin_prismriver, lyrica_prismriver, mystia †|—|—|
|evt_ship_rumia_flandre_sakuya_midnight_snack.png|PNG|800×450|RGB 无α|749794|bf4f5e10faedc14087cbeb2f68b233b8a196972c5f756bbaa004f1f435f9e13d|0/0|船|rumia, flandre, sakuya|—|—|
|evt_ship_rumia_flandre_shadow_puppets.png|PNG|800×450|RGB 无α|780829|e39264a4fc769c407679d431d91ec55ca33b30d3f63a70beb8d49d68e4bc78ab|0/0|船|rumia, flandre|—|—|
|evt_ship_rumia_reimu_lantern_hide.png|PNG|800×450|RGB 无α|754317|21260f3f8b4e93b143fc1397041cb49743c0088bcff4d073561e801287d1b906|0/0|船|rumia, reimu|—|—|
|evt_ship_rumia_wriggle_midnight_watch.png|PNG|800×450|RGB 无α|768465|6d65ac829ab7bfa354766a24351f126e5ec449e9f73a5799face96ddb909b2ab|0/0|船|rumia, wriggle|—|—|
|evt_ship_star_koishi_hide_and_seek.png|PNG|800×450|RGB 无α|791390|0588752d468f1350b16996edbbb8dd3b988e9f00eaec9672f6ff0852b57aaafe|0/0|船|star_sapphire, koishi|—|—|
|evt_ship_star_nitori_compass_tinker.png|PNG|800×450|RGB 无α|787730|2f060281d687e88f2349452e9eba09ddd6de9797359e7dee1fb8dca7905fd514|0/0|船|star_sapphire, nitori|—|—|
|evt_ship_star_sakuya_silver_polish.png|PNG|800×450|RGB 无α|780239|ebf056d9058aced82dc6f223c8643739db2686f034de4d05dbbd4b187f690e70|0/0|船|star_sapphire, sakuya|—|—|
|evt_ship_sunny_koishi_sunbeam_nap.png|PNG|800×450|RGB 无α|799650|43dca6e729beed9bc7a674b6e77ec6f5135febe3170aa4200ffadb00c67f2398|0/0|船|sunny_milk, koishi|—|—|
|evt_ship_sunny_luna_star_chart_picnic.png|PNG|800×450|RGB 无α|781202|8bd9451c862360938369950d375338d79ae08cda844473dc7b0e422100187793|0/0|船|sunny_milk, luna_child, star_sapphire|—|—|
|evt_ship_sunny_marisa_mirror_beam.png|PNG|800×450|RGB 无α|801388|5098e45e72929fe99b6ba6e1f65169e0e8dc23edffec5384af4573297bcf6c29|0/0|船|sunny_milk, marisa|—|—|
|evt_ship_sunny_remilia_parasol_duel.png|PNG|800×450|RGB 无α|776544|17d6a90baab24946bb4ae130c6a58c41eb95bfae2c6e1072d05abaa323111ff2|0/0|船|sunny_milk, remilia|—|—|
|evt_ship_sunny_tewi_seija_prank_blueprint.png|PNG|800×450|RGB 无α|753501|25528ff5210be7f56ccd93576b034182b28510db9a375068c110f80df5ce6bac|0/0|船|sunny_milk, tewi, seija|—|—|
|evt_ship_wriggle_larva_koishi_butterfly_lanterns.png|PNG|800×450|RGB 无α|769105|2fb5b77a8a4bbe0ae33885acf899bcf8597eb4ccf48a0011f3a78664956a6156|0/0|船|wriggle, eternity_larva, koishi|—|—|
|evt_ship_wriggle_marisa_bug_jar.png|PNG|800×450|RGB 无α|793218|cf5e5c9e36c10afb817a19e7ea83afccef3bf9a0fd1bdc75512b388b3c143254|0/0|船|wriggle, marisa|—|—|
|evt_ship_wriggle_orin_beetle_race.png|PNG|800×450|RGB 无α|752850|089d10d6fd99160672743469dd7842cc303710e7b4b0acc9d42a6176d9261e85|0/0|船|wriggle, orin|—|—|
|evt_ship_wriggle_sanae_firefly_wish.png|PNG|800×450|RGB 无α|783792|659518d94841a8f8db4a88a67b6738d249ad49d9931238d57deb99301dcf1a35|0/0|船|wriggle, sanae|—|—|

#### D16 · TouhouArk_duo_all_13pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_duo_chen_orin_dry_barrel_fish.png|PNG|800×450|RGB 无α|811786|95df4110096fea7c341f5e90aead77ced010b81989d145e97272a3ae2a585ddd|0/0|探|chen, orin|—|—|
|evt_duo_daiyousei_cirno_frozen_bucket.png|PNG|800×450|RGB 无α|796757|669be22e638f9d5b5d03499ab4cda1a0ee307ec5ed90281400ffceeb580ba034|0/0|探|daiyousei, cirno|—|cold_snap|
|evt_duo_larva_koishi_butterfly_chase.png|PNG|800×450|RGB 无α|813192|d3e2aaa6c30a6fa38ba8fb9f649d903ab25e0a2cc15258fa41eac4761870666d|0/0|探|eternity_larva, koishi|—|—|
|evt_duo_letty_okuu_snow_sun.png|PNG|800×450|RGB 无α|772170|9e2a5795a5164a116c917add02c4f208154ec6b6c1db7b976904cf5ff176d1c1|0/0|探|letty_whiterock, utsuho †|—|cold_snap|
|evt_duo_lily_sanae_spring_blessing.png|PNG|800×450|RGB 无α|803139|5667566fcccff58b698385668f368e5a89f8c9c444944e509d025709f85a4304|0/0|探|lily_white, sanae|—|—|
|evt_duo_luna_sakuya_coffee_heist.png|PNG|800×450|RGB 无α|783624|4eae4d052770cd7062f95ee30e0dd7a2f043c0560dcaae63d92b88f8467be302|0/0|探|luna_child, sakuya|—|—|
|evt_duo_lunasa_youmu_melancholy_slice.png|PNG|800×450|RGB 无α|810168|6c88bcc71439cc14b62c9ad69816cd5388785d83792103f4f22c10fb5168dfe8|0/0|探|lunasa_prismriver, youmu|—|—|
|evt_duo_lyrica_seija_upside_down_duet.png|PNG|800×450|RGB 无α|772987|2f49a370a316b0142a544a87b465b6fa77bd9630152f8d7ecf4dca94e6b37c6f|0/0|探|lyrica_prismriver, seija|—|—|
|evt_duo_merlin_flandre_manic_jam.png|PNG|800×450|RGB 无α|821655|0c7ccbd7800832851985656fd3c7169faacbe9be8e845692f9071fab0a448816|0/0|探|merlin_prismriver, flandre|—|—|
|evt_duo_rumia_mystia_midnight_grill.png|PNG|800×450|RGB 无α|781850|b93c1cdfb6e14eb365927524c96f6c7832c6ba3cc1f3eeae34ec73c6b094b0a4|0/0|探|rumia, mystia|—|—|
|evt_duo_star_nitori_sonar_radar.png|PNG|800×450|RGB 无α|810697|8560f4b624d8949edd92b81f73718666e149a3d29e7c794cf423a55892683004|0/0|探|star_sapphire, nitori|—|—|
|evt_duo_sunny_marisa_prism_laser.png|PNG|800×450|RGB 无α|802862|3089cf95495e0ecb8c5581faa1eca2b398f3b516286a5a51820dadcd9aeab500|0/0|探|sunny_milk, marisa|—|—|
|evt_duo_wriggle_alice_firefly_stage.png|PNG|800×450|RGB 无α|774148|44b6ebf7710920cd6eebade7273294178fd1c6181a8d12a9bcbfd10c20d6fddf|0/0|探|wriggle, alice|—|—|

#### D17 · TouhouArk_duo_batch10_10pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_duo_chen_koakuma_yarn_archive.png|PNG|800×450|RGB 无α|781660|9f40a611de4949e3c37123d31216f44cda8ab6d5080783c8fc6c2103ff042113|0/0|探|chen, koakuma|—|—|
|evt_duo_daiyousei_sakuya_herb_tea_service.png|PNG|800×450|RGB 无α|784624|5357823dc2ff3409d274cea7566598ae3aadd842955efdb1361260239a3e3d62|0/0|探|daiyousei, sakuya|—|—|
|evt_duo_larva_tewi_nectar_trap.png|PNG|800×450|RGB 无α|810194|ad0ed1c8afa9e080dd4c53ac721014393906b79e866749b033cb60c180a04618|0/0|探|eternity_larva, tewi|—|—|
|evt_duo_letty_meiling_ice_sculpt_kungfu.png|PNG|800×450|RGB 无α|779905|e1b6861abc5d3565126106bf0258247d7b4fbf2effcc3376e340c896f6e8afe3|0/0|探|letty_whiterock, meiling|—|cold_snap|
|evt_duo_lily_nitori_spring_sprinkler.png|PNG|800×450|RGB 无α|801858|9ad0136c4d5a454c799af52bfa9636794049b99f9d5c7380bb7f2010e1e80ad5|0/0|探|lily_white, nitori|—|—|
|evt_duo_lunasa_patchouli_quiet_violin.png|PNG|800×450|RGB 无α|766725|8b2e5e275426674560e6168a5ae92d0008653ab0f53a6eb43d2ec4b13507ca09|0/0|探|lunasa_prismriver, patchouli|—|—|
|evt_duo_lyrica_marisa_spark_synth.png|PNG|800×450|RGB 无α|796981|98cf80941ad0ee5992f5e7499c634d429d6818b710270475cfeb2d1a45018193|0/0|探|lyrica_prismriver, marisa|—|—|
|evt_duo_merlin_okuu_furnace_fanfare.png|PNG|800×450|RGB 无α|807118|3893154de4c2b77b9d37dab5f02743e4c5bd4e139447e0054cc39ca81258937b|0/0|探|merlin_prismriver, utsuho †|—|—|
|evt_duo_rumia_murasa_anchor_fog.png|PNG|800×450|RGB 无α|792989|c74dc714327e0bb710e84c3ed3dc1f9b2ffa78e5c916c66912212c8f7cf799b5|0/0|探|rumia, murasa|—|dense_fog|
|evt_duo_star_youmu_starlight_pruning.png|PNG|800×450|RGB 无α|757121|3461a153f20135aefa47d3c8bc1374a2bbdf23fcc403877f44c84ec74e90a8d7|0/0|探|star_sapphire, youmu|—|—|

#### D18 · TouhouArk_duo_batch3_10pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_duo_chen_meiling_kungfu_lesson.png|PNG|800×450|RGB 无α|806698|bde0f419d57353d274d6908621abe87076e3f5c106dcc1226f23f67e1eaaf4da|0/0|探|chen, meiling|—|—|
|evt_duo_daiyousei_murasa_anchor_polish.png|PNG|800×450|RGB 无α|820778|87feaf74c79e22d6beba69aa7fee7d763a7b65a39c3fbad707f0e8caa22a7719|0/0|探|daiyousei, murasa|—|—|
|evt_duo_letty_lily_winter_vs_spring.png|PNG|800×450|RGB 无α|821486|e9fb41a8ca8edbcf7a65b4948b0cd7f180b4c0031d5a6d590842e953e76ff20d|0/0|探|letty_whiterock, lily_white|—|cold_snap|
|evt_duo_luna_patchouli_quiet_reading.png|PNG|800×450|RGB 无α|813972|2e5bd9bd45f1a8236beb8a0c433eed37928ae2a56428e8ee990577a8cfa660c7|0/0|探|luna_child, patchouli|—|—|
|evt_duo_lunasa_merlin_tempo_clash.png|PNG|800×450|RGB 无α|831570|c4cdddb3755898c1be34442ad548c05480c72d0aa168b1105c2902f8bce10b67|0/0|探|lunasa_prismriver, merlin_prismriver|—|—|
|evt_duo_lyrica_koakuma_sheet_music.png|PNG|800×450|RGB 无α|829096|568fb9dbc886ff6b7f02538a4edeba527b70e759664f60e67d878579cd6d003c|0/0|探|lyrica_prismriver, koakuma|—|—|
|evt_duo_mystia_reisen_earplug_concert.png|PNG|800×450|RGB 无α|810103|cf1d24f561c419ed3a5e317d59cdac92937e0c677b88492a27ca85610d4f14f7|0/0|探|mystia, reisen|—|—|
|evt_duo_rumia_remilia_parasol_shade.png|PNG|800×450|RGB 无α|782790|0d150b9bbaf6f493811be2134e8f66abd9ca9b3c1bf6a63e6c197378167c6673|0/0|探|rumia, remilia|—|—|
|evt_duo_sunny_star_prank_blueprint.png|PNG|800×450|RGB 无α|797786|2d4700642d84db2e6e89d6cc3d97053676c261169f8d258f85f4b509656a3545|0/0|探|sunny_milk, star_sapphire|—|—|
|evt_duo_wriggle_larva_bug_parade.png|PNG|800×450|RGB 无α|820301|72829cac7ea8ce29ae20c360624d22d686dfb97eca65418376e7ba80a631f6c1|0/0|探|wriggle, eternity_larva|—|—|

#### D19 · TouhouArk_duo_batch4_10pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_duo_chen_nitori_fish_drone.png|PNG|800×450|RGB 无α|840761|c4edcc45db1e8c7ec54cc9774f66208ad68e2403e6c18e07d28932223ea3e799|0/0|探|chen, nitori|—|—|
|evt_duo_larva_marisa_scale_jar.png|PNG|800×450|RGB 无α|820503|ca19ad8b19505165dd706c121bc0e942521b5e7fc268d3819810cfe3297a8b07|0/0|探|eternity_larva, marisa|—|—|
|evt_duo_letty_patchouli_cool_tea.png|PNG|800×450|RGB 无α|826599|2a247120e46980d938c5d895ddb939dafed83c25d1b5bc3955e6241a566b517c|0/0|探|letty_whiterock, patchouli|—|—|
|evt_duo_lily_flandre_flower_crown.png|PNG|800×450|RGB 无α|809383|67654b00da3cad43cdf1dab1bfd4dd412238c2346e5cb2910182d4a479b1b981|0/0|探|lily_white, flandre|—|—|
|evt_duo_luna_tewi_pitfall_trip.png|PNG|800×450|RGB 无α|762192|9ee5de2ea51f3b28b3a4e9300aac31d6aa9d17c0b37351f974fc6262f29f28d6|0/0|探|luna_child, tewi|—|—|
|evt_duo_lunasa_lyrica_secret_duet.png|PNG|800×450|RGB 无α|810419|de70dce99be141c91766fe9993270e3c3fe76abe319550c68c26eab4605c0c8a|0/0|探|lunasa_prismriver, lyrica_prismriver|—|—|
|evt_duo_mystia_youmu_sashimi_showdown.png|PNG|800×450|RGB 无α|821015|e0082e8568ff31ee3c290643ba6728b905a1e43efca677d7d6b4d225580b8ef0|0/0|探|mystia, youmu|—|—|
|evt_duo_rumia_cirno_brain_freeze.png|PNG|800×450|RGB 无α|810810|38589475498b1a5443378d54ba949520fa8aed7d283949b0a685cbf30d14d51f|0/0|探|rumia, cirno|—|—|
|evt_duo_star_satori_mind_vs_radar.png|PNG|800×450|RGB 无α|806522|b947f517aa521202296a02953aefb75ef10bf85133b471045280653da46f3dea|0/0|探|star_sapphire, satori|—|—|
|evt_duo_sunny_reimu_coin_mirage.png|PNG|800×450|RGB 无α|814454|7173b2bd9e5ef3ab9df3399831b15d2899dba8d00efacff643c87355ba654b3f|0/0|探|sunny_milk, reimu|—|—|

#### D20 · TouhouArk_duo_batch5_10pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_duo_daiyousei_reisen_herb_tea.png|PNG|800×450|RGB 无α|846273|0d514ca9f2f375bfdcdc11f58c84fae860f7fc5dd61019d0aceda299bd0cc1f4|0/0|探|daiyousei, reisen|—|—|
|evt_duo_larva_youmu_garden_trim.png|PNG|800×450|RGB 无α|823615|80f546e5206ec7b5f15903f79cbd5453b9e86b9cc437e77901b08b9c897589dd|0/0|探|eternity_larva, youmu|—|—|
|evt_duo_luna_koishi_invisible_bump.png|PNG|800×450|RGB 无α|817619|8f984948d3d64f396e45d6e4ce162a8a87c0da495b9f89ac1c58048b81f2d716|0/0|探|luna_child, koishi|—|—|
|evt_duo_lyrica_okuu_nuclear_beat.png|PNG|800×450|RGB 无α|801054|2228d1aa44982e884c3e70dbba5359d19a256376d2e972458b42556258b976b0|0/0|探|lyrica_prismriver, utsuho †|—|—|
|evt_duo_merlin_reimu_loud_wake.png|PNG|800×450|RGB 无α|821421|254e038e57419588684a0b1b5e5148317f478e9c4d55c34a58d074824b169a7e|0/0|探|merlin_prismriver, reimu|—|—|
|evt_duo_mystia_murasa_sea_shanty.png|PNG|800×450|RGB 无α|814516|32564a1b35fde213b6ee109a8f66d6df147cbb88dccce278353c8df1aee89d1e|0/0|探|mystia, murasa|—|—|
|evt_duo_rumia_meiling_nap_stack.png|PNG|800×450|RGB 无α|816776|cc3c423923ed41963e060068c9e8681b37c02ae4ef264c5f15eb42abcdc0db6b|0/0|探|rumia, meiling|—|—|
|evt_duo_star_marisa_telescope_race.png|PNG|800×450|RGB 无α|766991|e3b8ae75e02bb23f690f23593484a3eb4ccf01961461d8ad9121321719490e38|0/0|探|star_sapphire, marisa|—|—|
|evt_duo_sunny_sakuya_cookie_heist.png|PNG|800×450|RGB 无α|819437|c43beae4e8317cf6f1d0beb134c9346fe53cea953ae82cf4fd75d8cd8e7b7bab|0/0|探|sunny_milk, sakuya|—|—|
|evt_duo_wriggle_sanae_bug_shrine.png|PNG|800×450|RGB 无α|811633|a41e1e33449f1d52bee8a6910f1a0b811ac760d5ea643d1347fcb9c1529b9fda|0/0|探|wriggle, sanae|—|—|

#### D21 · TouhouArk_duo_batch6_10pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_duo_chen_remilia_red_yarn.png|PNG|800×450|RGB 无α|789879|70f6901db1f9da3d57e10cc4b7e1519859bbf21ecbc41fc92fa9cb288e7ff87f|0/0|探|chen, remilia|—|—|
|evt_duo_daiyousei_alice_doll_tea.png|PNG|800×450|RGB 无α|854410|4904eff12c39cf6570a9165a2918370ad01fa5739880d3eb25835aeb5b123345|0/0|探|daiyousei, alice|—|—|
|evt_duo_letty_sakuya_ice_sculpture.png|PNG|800×450|RGB 无α|803565|f9b3566c415082b09ed568ed9709ca075872bcc753898574a6a55262fecb6c0e|0/0|探|letty_whiterock, sakuya|—|cold_snap|
|evt_duo_lily_satori_spring_report.png|PNG|800×450|RGB 无α|832982|dce9dcc38110c256ff31c69ac4c7ea6d748094f6197f54ce7c80cdb49818eebb|0/0|探|lily_white, satori|—|—|
|evt_duo_luna_murasa_anchor_nap.png|PNG|800×450|RGB 无α|809905|9a8beed46a8ee33e27929f967433255fbfba15ce5ad008f1781316bdfe2ae327|0/0|探|luna_child, murasa|—|—|
|evt_duo_lunasa_koishi_silent_violin.png|PNG|800×450|RGB 无α|794846|e52f2ef025b63741e749c44f3a385161e19eeb6fc0264dd700eba330cf58bf7d|0/0|探|lunasa_prismriver, koishi|—|—|
|evt_duo_lyrica_reimu_busking_box.png|PNG|800×450|RGB 无α|818476|77573827b8a6255da4f47a41fa67e456aa5d1f8ddc5f7eccb84e30955803662c|0/0|探|lyrica_prismriver, reimu|—|—|
|evt_duo_merlin_orin_scrap_jazz.png|PNG|800×450|RGB 无α|811104|0c2bbeef433567a3e9197a4399db0c21753ed185c59ff3a7937d6b5e5e1a78e2|0/0|探|merlin_prismriver, orin|—|—|
|evt_duo_sunny_seija_upside_mirror.png|PNG|800×450|RGB 无α|830815|1031fabfb0123fe76b3b4b3075a3e9aa8a31d7159e1290ab3f8c35ecec29788e|0/0|探|sunny_milk, seija|—|—|
|evt_duo_wriggle_tewi_pitfall_beetles.png|PNG|800×450|RGB 无α|818276|efc22f73679d165bfbdee9c3f90f1168c507b7ac82a05f559263f0006a8773e1|0/0|探|wriggle, tewi|—|—|

#### D22 · TouhouArk_duo_batch7_10pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_duo_chen_sakuya_fish_prep.png|PNG|800×450|RGB 无α|834398|b7fa01469fc9fa374b8de6c7875a7d0a0ec9b85a9fe471d0394be4f50b5a9829|0/0|探|chen, sakuya|—|—|
|evt_duo_larva_sanae_pollen_miracle.png|PNG|800×450|RGB 无α|853091|edfa07bf7e58316e34d52b453c8b279e3c53f9bb022288c75a10141f83f1b625|0/0|探|eternity_larva, sanae|—|—|
|evt_duo_letty_orin_ice_sled.png|PNG|800×450|RGB 无α|806466|a8ead98541df764dee9acfb1546fb2fca7b83a5f1e4843e9bd50e675c030bcbd|0/0|探|letty_whiterock, orin|—|cold_snap|
|evt_duo_lily_cirno_snowball_petals.png|PNG|800×450|RGB 无α|817737|eb12235aa483e60cdf06452bd04ccdd201179cde06d49a0a1b093edc7008efd5|0/0|探|lily_white, cirno|—|cold_snap|
|evt_duo_lunasa_reimu_calm_tea.png|PNG|800×450|RGB 无α|818924|e82d5000ec07c7cd93cd54fb8129d89dfd231f97bd52e8d07430675ac2fc3988|0/0|探|lunasa_prismriver, reimu|—|—|
|evt_duo_merlin_satori_too_loud_mind.png|PNG|800×450|RGB 无α|798313|d94c8b3303683da6f3fc4ea4b79d15962d45b572e5633bba15afbc343fc94e88|0/0|探|merlin_prismriver, satori|—|—|
|evt_duo_mystia_marisa_mushroom_grill.png|PNG|800×450|RGB 无α|819143|d666fed08088b06b61dfc2fe8ddd135c71afb5645a287cd430a159bef814f239|0/0|探|mystia, marisa|—|—|
|evt_duo_rumia_koakuma_midnight_snack.png|PNG|800×450|RGB 无α|835243|19c9fc914b4f92762d653175ccea3e200fb55dcbb3102c4275f8cf964c27f1d4|0/0|探|rumia, koakuma|—|—|
|evt_duo_star_flandre_crystal_prism.png|PNG|800×450|RGB 无α|812590|1f71fcf3f95381169aa8ebd373cdf4912e0251e959171ddc772dec4c155fca24|0/0|探|star_sapphire, flandre|—|—|
|evt_duo_wriggle_nitori_beetle_mech.png|PNG|800×450|RGB 无α|830293|333e391b56b5061ab978851a85e4beffc17f4a546b06584d34e40921507d348e|0/0|探|wriggle, nitori|—|—|

#### D23 · TouhouArk_duo_batch8_10pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_duo_daiyousei_patchouli_herb_bookmark.png|PNG|800×450|RGB 无α|864237|1450bc0e4034fc1c6d20f01826fee4abe76b71850e420102b618346da19cb22c|0/0|探|daiyousei, patchouli|—|—|
|evt_duo_larva_okuu_sun_butterfly.png|PNG|800×450|RGB 无α|776057|1cab663dfca4849829245bc9c76eaeff8626d0172c32ceb815041ce3103933cb|0/0|探|eternity_larva, utsuho †|—|—|
|evt_duo_lily_meiling_spring_stretch.png|PNG|800×450|RGB 无α|828344|93ad19bcf01bdef51ae745efdbc3800da6c795a3aa17b7b0c164f96e933d5a9e|0/0|探|lily_white, meiling|—|—|
|evt_duo_luna_alice_quiet_sewing.png|PNG|800×450|RGB 无α|840534|055f478272db628686e33e52c1fc6998ec95af2ccd497978e769dfedce7b67cc|0/0|探|luna_child, alice|—|—|
|evt_duo_lunasa_murasa_foghorn_duet.png|PNG|800×450|RGB 无α|807030|b74f52ef43901b7364241861d51272a04f6c87402c050cb1f9520f7d9eea5ec4|0/0|探|lunasa_prismriver, murasa|—|—|
|evt_duo_lyrica_orin_scrap_percussion.png|PNG|800×450|RGB 无α|790722|41b7b493c8ecb601f11ddb68d2a88555562a07db7e4e6a0e0d854f887cf807ed|0/0|探|lyrica_prismriver, orin|—|—|
|evt_duo_mystia_flandre_midnight_song.png|PNG|800×450|RGB 无α|789133|7c01305543aae62eeab7dbdead1db87d7129961bac7952836e2b2a1ed7fb57f1|0/0|探|mystia, flandre|—|—|
|evt_duo_star_reisen_ear_radar.png|PNG|800×450|RGB 无α|808306|c99b0309831862d3ff549b71d5234224a1cf6d3a10e9d1f6a4c91ebccb6d881f|0/0|探|star_sapphire, reisen|—|—|
|evt_duo_sunny_cirno_melting_snowman.png|PNG|800×450|RGB 无α|784526|6eab2a8a298c77694a9730e9a1957bc95f1995bcc7f6db2c318cff5a7110d7cf|0/0|探|sunny_milk, cirno|—|cold_snap|
|evt_duo_wriggle_koakuma_bookworm_rescue.png|PNG|800×450|RGB 无α|807249|6f529ba54df104f947d384382f2837644c5b42a0de783a0639771b3ef54006ec|0/0|探|wriggle, koakuma|—|—|

#### D24 · TouhouArk_duo_batch9_10pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_duo_chen_reimu_catnip_shrine.png|PNG|800×450|RGB 无α|818325|8872bf12b6abb81f179991e81d568593148f7f4099e612c64f417f156f514493|0/0|探|chen, reimu|—|—|
|evt_duo_daiyousei_youmu_flower_sword.png|PNG|800×450|RGB 无α|831572|18ab9f0f8a814425b121956003146b1fdc12ac4798b53fe7a49ac859a4f68497|0/0|探|daiyousei, youmu|—|—|
|evt_duo_letty_remilia_winter_tea.png|PNG|800×450|RGB 无α|785350|9a5f9a46813389b92e99939de672ef3e384550ee71311c1906e2dd6afdebe659|0/0|探|letty_whiterock, remilia|—|cold_snap|
|evt_duo_luna_seija_upside_coffee.png|PNG|800×450|RGB 无α|804282|a36871b7bf1c9b5a04413e42763d368048aae00f625a5dfe145c6db553b4e188|0/0|探|luna_child, seija|—|—|
|evt_duo_merlin_nitori_brass_megaphone.png|PNG|800×450|RGB 无α|806150|47876646b261e4fdfde8757658559df87deb6df4cc6221e00f751d03581b1bf7|0/0|探|merlin_prismriver, nitori|—|—|
|evt_duo_mystia_satori_soothing_ballad.png|PNG|800×450|RGB 无α|763121|4e63279df9ecd33db8456500fc6055e85defff2f77d22c44fff3bd5a10d7dc06|0/0|探|mystia, satori|—|—|
|evt_duo_rumia_sanae_shadow_puppets.png|PNG|800×450|RGB 无α|801068|e67fda7601dda127598df141e4b204e3f46a5c8ede875d89d44a0f38959ee062|0/0|探|rumia, sanae|—|—|
|evt_duo_star_alice_starlight_dolls.png|PNG|800×450|RGB 无α|809017|30613db06151fd8cac7aac1369f7d77caa01b10a0886bf6d824938a8ec4c38a0|0/0|探|star_sapphire, alice|—|—|
|evt_duo_sunny_tewi_pitfall_refraction.png|PNG|800×450|RGB 无α|783751|0b1b50d0006922569f4fb91d8a4fdcb27fc63aedd0ff091f40b4b2103b4470d1|0/0|探|sunny_milk, tewi|—|—|
|evt_duo_wriggle_orin_night_lantern_patrol.png|PNG|800×450|RGB 无α|765211|fc9b536c75325d1ad1e28e125291774a6e07e88e58aa6e0e9f503e4295d4a781|0/0|探|wriggle, orin|—|—|

#### D26 · 01_sea_encounter_new14

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_sea_chen_water_phobia_buoy.png|PNG|800×450|RGB 无α|792037|b89c418247f4e5d22ea25b5b361665f7b4da6ea1cddcf513d1a6f8b679427347|0/0|海|chen|—|—|
|evt_sea_daiyousei_sunbeam_driftwood.png|PNG|800×450|RGB 无α|761198|77fa5c09de90c3fb79d6bb75091b27018430870d059d7ec8ed00e732f0e08b0f|0/0|海|daiyousei|—|driftwood_algae|
|evt_sea_larva_midsummer_bloom_island.png|PNG|800×450|RGB 无α|724322|0041b55f4d1e5467c598fa7e1c132b60540002ddca97c4be55090cbf476868df|0/0|海|eternity_larva|—|—|
|evt_sea_letty_drift_ice_floe.png|PNG|800×450|RGB 无α|620535|6bb240eb1ee9894941b4fa13a62c9cab53e886dfdd53a6c0563e914e7e400c66|0/0|海|letty_whiterock|—|cold_snap|
|evt_sea_lily_spring_squall_horizon.png|PNG|800×450|RGB 无α|728995|0fa51de44964eb050eb2444b5566376fa19cc5c4d262f0926fe33911cda1e256|0/0|海|lily_white|—|thunderstorm|
|evt_sea_luna_silent_umbrella_raft.png|PNG|800×450|RGB 无α|759481|0f9c49b9da7ddc10f78310981dd9c30d87b9b47c65988681d6c772d8b271b58b|0/0|海|luna_child|—|—|
|evt_sea_lunasa_ghost_wreck_violin.png|PNG|800×450|RGB 无α|674432|f0259eb84f1a8f4b5abf43e71b6515f6037d727c8fe40fe615e016c62d465f63|0/0|海|lunasa_prismriver|—|ghost_tide|
|evt_sea_lyrica_floating_synth_buoy.png|PNG|800×450|RGB 无α|729495|9618990b33d19fe1dee7d80bc2bf42a38ec914312fe6d335c7ec528f0bfb927d|0/0|海|lyrica_prismriver|—|—|
|evt_sea_merlin_golden_wave_trumpet.png|PNG|800×450|RGB 无α|756246|9234ebb28cbdaa9dd7ecf7fdcb29d87b202b19a851f7dd1ad783b4573f14b44a|0/0|海|merlin_prismriver|—|rogue_wave|
|evt_sea_mystia_foggy_boat_song.png|PNG|800×450|RGB 无α|668108|b103e88082626b366192eb89e5dd52be1a224092ba5a6b733b38176751e8dd61|0/0|海|mystia|—|dense_fog|
|evt_sea_rumia_dark_sphere_drift.png|PNG|800×450|RGB 无α|645401|55e4b04f8211f8cad56b8494bd924e1dbf67a17f369c226d26ee03f7cc383b74|0/0|海|rumia|—|—|
|evt_sea_star_starlight_radar.png|PNG|800×450|RGB 无α|688862|76618db130f4a309bafa75db03cfca5d19dc292607153640ccf13b5654b22495|0/0|海|star_sapphire|—|—|
|evt_sea_sunny_mirage_glare.png|PNG|800×450|RGB 无α|740599|9d1cae664ef2f9621db28e4cb251a106c870bc348ebf086532f71b257b66ab6e|0/0|海|sunny_milk|—|—|
|evt_sea_wriggle_firefly_beacon.png|PNG|800×450|RGB 无α|745378|0b3709d3ada15c39df7dd3cad8e104e7bfbfabb7dc70238708908384f0a738e8|0/0|海|wriggle|—|—|

#### D27 · 02_solo_ship_events_new14

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_solo_chen_fish_bucket_heist.png|PNG|800×450|RGB 无α|829295|120a9cc0516a4de7225b3580e921a79c3be96cfb32820994249e5c04b9b82e42|0/0|船|chen|—|—|
|evt_solo_chen_helm_wheel_spin.png|PNG|800×450|RGB 无α|811002|e822c12128c0aaac46a8b2574dc4c2facfce5ad56a2bbf7ad7a2c8eb45a25cbc|0/0|船|chen|—|—|
|evt_solo_daiyousei_deck_garden.png|PNG|800×450|RGB 无α|809121|2a4d6b4ac64c7a619dc7951a24f94985621beb7d1c9c27faedbdecb76d4f8380|0/0|船|daiyousei|—|—|
|evt_solo_daiyousei_laundry_breeze.png|PNG|800×450|RGB 无α|801643|0fcb3c6babca9e6e42ec77708598c6107de926fe528824735ce8148c6bb3ccaf|0/0|船|daiyousei|—|—|
|evt_solo_larva_honey_barrel_feast.png|PNG|800×450|RGB 无α|755029|f61843f6f61ebc108806dfbca6955427f5e35ca9c1800d27e4fa6f2402cd23fb|0/0|船|eternity_larva|—|—|
|evt_solo_larva_rigging_sunbath.png|PNG|800×450|RGB 无α|838483|18cd33bfd6fe84721fc901186a9dad0177c267d80fcd40179c85247859f0a018|0/0|船|eternity_larva|—|—|
|evt_solo_letty_frost_window_art.png|PNG|800×450|RGB 无α|768009|c80cd17464150afa41a5e56902de525c84550f9d31655f76f64fff0c24a1227d|0/0|船|letty_whiterock|—|cold_snap|
|evt_solo_letty_icebox_cellar.png|PNG|800×450|RGB 无α|780854|dae083d63f4f5dea85502801761d4067e1f13d834fa5722d3aa9ada35bbb47fb|0/0|船|letty_whiterock|—|—|
|evt_solo_lily_figurehead_spring.png|PNG|800×450|RGB 无α|774122|d9ac024a157fc5c79117c3ee28f6dfea6083ef2962646c4bc2252db18f863844|0/0|船|lily_white|—|—|
|evt_solo_lily_sakura_tea_deck.png|PNG|800×450|RGB 无α|783131|ebac3a276e73a2e1825f4a698d28521a223e15b95c1a92ac4d3abc1870b3b82a|0/0|船|lily_white|—|—|
|evt_solo_luna_midnight_coffee.png|PNG|800×450|RGB 无α|762389|9b5ab6b397abba796e11ee8a69dfb74820737781b79dc361c0789c0eb8cc58a5|0/0|船|luna_child|—|—|
|evt_solo_luna_storm_reading_nook.png|PNG|800×450|RGB 无α|786884|f0358fd674098dd812525f1d5ca74df5ae829921e98f0227cb5375a0066dcab9|0/0|船|luna_child|—|thunderstorm|
|evt_solo_lunasa_moonlit_bow.png|PNG|800×450|RGB 无α|707794|04ec54609ec52f1a8be4d832ac7a31ef5ccf8609062d4394561439791459f72f|0/0|船|lunasa_prismriver|—|—|
|evt_solo_lunasa_violin_tuning_cabin.png|PNG|800×450|RGB 无α|757452|7b346586e40e1656748902a5925ce9bde8abc62005e85e90bdf3f2b0a2752de6|0/0|船|lunasa_prismriver|—|—|
|evt_solo_lyrica_crow_nest_dj.png|PNG|800×450|RGB 无α|777765|73d7188e75f2a037f81e8120e0a8fc84de067ba70e6d4c5c66f700295aab7bde|0/0|船|lyrica_prismriver|—|—|
|evt_solo_lyrica_storm_synth.png|PNG|800×450|RGB 无α|772294|78d658b5c2d444ae23cdbaadcc14e39c160c181358efe8f512873e6bbfa635d8|0/0|船|lyrica_prismriver|—|thunderstorm|
|evt_solo_merlin_morning_reveille.png|PNG|800×450|RGB 无α|797627|b480610f39a6bc25213a6535bb42fcaa4a8849b3b426879ef9045b50da9624a0|0/0|船|merlin_prismriver|—|—|
|evt_solo_merlin_whale_duet.png|PNG|800×450|RGB 无α|789089|814bf2a6b0eae69aff9e6ee74d208fdf9edfc056d9f22907b62687cefe8692d4|0/0|船|merlin_prismriver|—|—|
|evt_solo_mystia_crow_nest_concert.png|PNG|800×450|RGB 无α|784268|39628d089338b53f84224b31873514d00c6154c6de0225cbad4742fdb5089d70|0/0|船|mystia|—|—|
|evt_solo_mystia_galley_yakitori.png|PNG|800×450|RGB 无α|732756|3b51a3c2f665d08667f50e44bbbc8e36c385b099e67f47f7432b86f50dc9068d|0/0|船|mystia|—|—|
|evt_solo_rumia_blind_mast_bump.png|PNG|800×450|RGB 无α|767865|e5662051e2c707ab048a10655865d9a0cf1da4531e3cdc56463f004afd389bd8|0/0|船|rumia|—|—|
|evt_solo_rumia_lantern_nap.png|PNG|800×450|RGB 无α|767945|9c19074e5eccf4599a600e50fe5a6d5654bf2da06cccd86a95d91cf2fd269c95|0/0|船|rumia|—|—|
|evt_solo_star_glass_bottle_stars.png|PNG|800×450|RGB 无α|792181|b7400180339e6bae6b8a866522389dc456a761f6d42d9c23be6ddcdc028cb7ab|0/0|船|star_sapphire|—|—|
|evt_solo_star_navigation_chart.png|PNG|800×450|RGB 无α|764687|6f3c0ac73a45bd8ccdebb8d78d5dcf39cb332adb03c321f94a6d93e65be23ad8|0/0|船|star_sapphire|—|—|
|evt_solo_sunny_sail_shadow_puppet.png|PNG|800×450|RGB 无α|747964|595585a071c830d308963f24522495427e91e48239c8c33825181d5a93c49366|0/0|船|sunny_milk|—|—|
|evt_solo_sunny_sunbeam_lookout.png|PNG|800×450|RGB 无α|803522|6c68dac9d9c3b87da1e34459c393ab7073dbd9c380464541cf852664d8757c49|0/0|船|sunny_milk|—|—|
|evt_solo_wriggle_firefly_compass.png|PNG|800×450|RGB 无α|763872|05f1688f1ece751faf2de4d5bfa27535cabf1493709cca2ca76547d06837712f|0/0|船|wriggle|—|—|
|evt_solo_wriggle_timber_beetle_inspection.png|PNG|800×450|RGB 无α|751939|5af95a8c3e1fdf80ae4b01e279617dff0d7e1cad40ffbf73bc9d26bfe8d1ee41|0/0|船|wriggle|—|—|

#### D29 · TouhouArk_sea_encounters_chibi_48pcs

|文件|格式|尺寸|色彩|字节|SHA256|碰撞|桶|船员 ID|NPC|天气|
|---|---|---|---|---|---|---|---|---|---|---|
|evt_enc_alice_koakuma_doll_lighthouse.png|PNG|800×450|RGB 无α|752322|0a11ea60c6d759972925f02fe9a70a17e63d71c2d8c91bfaa53fe118e3d4b4a5|0/0|海|alice, koakuma|—|—|
|evt_enc_chen_driftwood_fish.png|PNG|800×450|RGB 无α|748657|44498af9fb251ae6be6dab9aea8cbf54d136f66e847ed2558e05d677ea6274ce|0/0|海|chen|—|driftwood_algae|
|evt_enc_chen_orin_fishing_junk.png|PNG|800×450|RGB 无α|759502|cef1d0c666cb1178b7571d952e4866979e4491654fdd8d380cb72fdd7b21c1c7|0/0|海|chen, orin|—|—|
|evt_enc_cirno_iceberg_throne.png|PNG|800×450|RGB 无α|765172|f313509cc6cf1f1ef74964ea615d883eaaa2bc99e1568a63c6709742654e66c3|0/0|海|cirno|—|cold_snap|
|evt_enc_daiyousei_cirno_letty_frost_arch.png|PNG|800×450|RGB 无α|764637|3269f990512cd1d731ac7f421cb4549526c8f211c9489e76a2221b850bb6ac58|0/0|海|daiyousei, cirno, letty_whiterock|—|cold_snap|
|evt_enc_daiyousei_lotus_raft.png|PNG|800×450|RGB 无α|767044|d26435f5c5100fbf62ab74b909a8607000d371dba5b71aff3fd20a425dc806b2|0/0|海|daiyousei|—|—|
|evt_enc_flandre_koakuma_crystal_grotto.png|PNG|800×450|RGB 无α|784347|3a897f147a2e917c2b660805ac3178a4c1573ee4e9099ec1a8d42abf8cdeb9c9|0/0|海|flandre, koakuma|—|—|
|evt_enc_koishi_invisible_rowboat.png|PNG|800×450|RGB 无α|747666|f7940ce52a452c4c5811b5e9d256edcff2c8f402549098365ae960dce8cf8ea9|0/0|海|koishi|—|—|
|evt_enc_larva_sunbeam_wave.png|PNG|800×450|RGB 无α|767856|9399101810a4757a7891b818cf559941fe3036ba2d1f1e2acdd6b55a70200b7e|0/0|海|eternity_larva|—|rogue_wave|
|evt_enc_letty_ice_floe.png|PNG|800×450|RGB 无α|709149|69d9f4e23ca15d1791dbc884c54b16ea596084cf3bda2dbed72d011e8fa82be3|0/0|海|letty_whiterock|—|cold_snap|
|evt_enc_lily_larva_petal_island.png|PNG|800×450|RGB 无α|780304|fba2da882ea3666a6069ed67e71aeaa65d456e83befe96c3b0050341db478438|0/0|海|lily_white, eternity_larva|—|—|
|evt_enc_lily_sakura_squall.png|PNG|800×450|RGB 无α|736563|7046f8d9f700389bcca87bccc138f0d65b1dfeb62a5cf0e680c9150976350969|0/0|海|lily_white|—|thunderstorm|
|evt_enc_luna_crescent_skiff.png|PNG|800×450|RGB 无α|659316|33447dbc4511ed845e0e976a98568f5bf546762f707ed77f8671c5742179a8f4|0/0|海|luna_child|—|—|
|evt_enc_lunasa_mist_violin.png|PNG|800×450|RGB 无α|754860|4736ca1f66940df99e70e59609e8c1cef7090f7bfd37f876b0d571315f990c8c|0/0|海|lunasa_prismriver|—|dense_fog|
|evt_enc_lunasa_reisen_moonlit_buoy.png|PNG|800×450|RGB 无α|750827|f206ce1379abf4e7d99a6335f743eaa51dd1a4ae0b0a4bb89aa040e2f11db4d7|0/0|海|lunasa_prismriver, reisen|—|—|
|evt_enc_lyrica_koishi_drifting_piano.png|PNG|800×450|RGB 无α|727667|aaea86366310af133dfdf4c985f57dab350430df89653e42d442f25e0f2e8c06|0/0|海|lyrica_prismriver, koishi|—|—|
|evt_enc_lyrica_wave_keys.png|PNG|800×450|RGB 无α|761728|b1d15dea28e970ae13f9b692ce35741f877b2ef76ea8003cdd7e8e176c8249a9|0/0|海|lyrica_prismriver|—|rogue_wave|
|evt_enc_marisa_comet_broom.png|PNG|800×450|RGB 无α|770843|0b11596b12875c93b71b8d048bdf6481479186f2e9b2bec9599aea03b49c3460|0/0|海|marisa|—|—|
|evt_enc_meiling_patchouli_tea_pavilion_raft.png|PNG|800×450|RGB 无α|783646|8bb26df352bc61447d584901879a7cf2d0e7a6e141c0df467b289bba2b3b83ab|0/0|海|meiling, patchouli|—|—|
|evt_enc_merlin_cloud_trumpet.png|PNG|800×450|RGB 无α|780813|ceb03904ecb312f0cb2fd2b5f5872de8e5dae4f785b72d250f2f0eb71cad1b72|0/0|海|merlin_prismriver|—|—|
|evt_enc_merlin_flandre_starburst_wave.png|PNG|800×450|RGB 无α|764669|a9e7a44235d693895f21044d29db423ed59fac7ca1499af4a91d946e0c17520c|0/0|海|merlin_prismriver, flandre|—|rogue_wave|
|evt_enc_murasa_ghost_anchor.png|PNG|800×450|RGB 无α|752608|6847e4e4aa68dfd7924a945d9404d1a73482eda18978fc4f63d483b39554a700|0/0|海|murasa|—|ghost_tide|
|evt_enc_murasa_nitori_salvage_crane.png|PNG|800×450|RGB 无α|757437|d8d87ccc7d56d26ed7cead81f10d3880aa0670afb9cf6dcc4100cfaefdecabfd|0/0|海|murasa, nitori|—|—|
|evt_enc_mystia_lantern_skiff.png|PNG|800×450|RGB 无α|723014|e27bda6dfc0841bf151ec1cc9785435520b9045fb50a34cf4fa372f33cd86eb7|0/0|海|mystia|—|—|
|evt_enc_mystia_marisa_nitori_night_market_boat.png|PNG|800×450|RGB 无α|758506|601ce90f9a3d62ef250d7ebb91c9e78176dd7d0c5ce9ca5069b05262256598f1|0/0|海|mystia, marisa, nitori|—|—|
|evt_enc_nitori_kappa_sub.png|PNG|800×450|RGB 无α|768485|3d37aa8419376f014df7edc6933bd49f2c7f39a445085760194eb71f9db685fe|0/0|海|nitori|—|—|
|evt_enc_okuu_sanae_solar_waterspout.png|PNG|800×450|RGB 无α|818642|18983be4688aab035ea011cfc48900560e6f68530b44c1d7cd64acfac115c2a2|0/0|海|utsuho, sanae †|—|vortex_surge|
|evt_enc_patchouli_alice_floating_library.png|PNG|800×450|RGB 无α|778994|67fd60a63a7e5a7b854c8f925a89392f4ae7968af674011f9205dccf9020cf06|0/0|海|patchouli, alice|—|—|
|evt_enc_prismriver_fog_concert_boat.png|PNG|800×450|RGB 无α|767914|acf9f183646ee69ff6ac2e0496224b8622891dfa38feef79efe21950420fcb92|0/0|海|lunasa_prismriver, merlin_prismriver, lyrica_prismriver †|—|dense_fog|
|evt_enc_reimu_daiyousei_lily_wriggle_dawn_arch.png|PNG|800×450|RGB 无α|786383|8f69d29498de63a833f1c87e32eec3f45c8cdfb60f34e139b5900de1ee6bf307|0/0|海|reimu, daiyousei, lily_white, wriggle|—|—|
|evt_enc_reimu_sanae_twin_shrine_boats.png|PNG|800×450|RGB 无α|754639|ca148fe3733ace552274b1c637cc3d54c1f078fb6dc8f13ae34031c229b4b27d|0/0|海|reimu, sanae|—|—|
|evt_enc_reimu_sea_torii.png|PNG|800×450|RGB 无α|735261|1df3e8b1fc26dd5945a8ea0403b429885aaa52233173d13c63e4f8fe057464e4|0/0|海|reimu|—|—|
|evt_enc_reisen_tewi_moon_tide.png|PNG|800×450|RGB 无α|743421|df3dc2c7159f0e46f57f39b9b21f6b93820c853feb5f023a39b4b7aed20c34ee|0/0|海|reisen, tewi|—|—|
|evt_enc_remilia_okuu_eclipse_sea.png|PNG|800×450|RGB 无α|778627|968c885419ce839f448ec8df53857c5551542f7da85235d2b2c66827e53877b2|0/0|海|remilia, utsuho †|—|—|
|evt_enc_remilia_sakuya_crimson_barge.png|PNG|800×450|RGB 无α|778503|e30d5b1444b5eac527a0a15bd90cb9c649c52ce90ffb1a918815c5ec69703ab9|0/0|海|remilia, sakuya|—|—|
|evt_enc_rumia_fog_buoy.png|PNG|800×450|RGB 无α|767997|93039ef0504135997e92b236dcdb3e52dd892e756d2b4b98d50c39517ec41b81|0/0|海|rumia|—|dense_fog|
|evt_enc_rumia_mystia_wriggle_night_buoy.png|PNG|800×450|RGB 无α|716715|c5caf98ab389bd0e2d15838e7e587845ab6b1cb275ff0c8c7c9ba9b3660244ef|0/0|海|rumia, mystia, wriggle|—|—|
|evt_enc_sakuya_youmu_silver_mist.png|PNG|800×450|RGB 无α|765655|649505a16b740b82ee742da4bd9405e6d315749c21d18f7dd1272b0083fbfeca|0/0|海|sakuya, youmu|—|dense_fog|
|evt_enc_satori_luna_silent_sea_mirror.png|PNG|800×450|RGB 无α|664171|d94816248c7cacc13efbea0fb395cd5a1e220178972dfcca8dc223924ea65d43|0/0|海|satori, luna_child|—|—|
|evt_enc_satori_orin_lantern_barge.png|PNG|800×450|RGB 无α|696885|211a38a4cb6730b63f1aa6fc20d69a837932e8b7444c9b3790b321f77e2f24d5|0/0|海|satori, orin|—|—|
|evt_enc_seija_marisa_inverted_ship.png|PNG|800×450|RGB 无α|759954|81c9ded9a4c99cb541330a0f631c18a8769a0f171bfa4cc9681444b311bc7d70|0/0|海|seija, marisa|—|—|
|evt_enc_seija_star_upside_down_horizon.png|PNG|800×450|RGB 无α|725211|d4aa114a92dde9f5477f64153144d5bdc412cd1a5a645daacf07cc4a6ea03b25|0/0|海|seija, star_sapphire|—|—|
|evt_enc_star_meteor_horizon.png|PNG|800×450|RGB 无α|714541|5b29a28b22df7c450d5268a583128fc4490d6a392de24fbd42bb1ebcad1cc7de|0/0|海|star_sapphire|—|—|
|evt_enc_sunny_luna_star_rainbow_reef.png|PNG|800×450|RGB 无α|780522|995f08677046081d31ad71d5738c34c8f136122fa9330ef2d62867a958057ea7|0/0|海|sunny_milk, luna_child, star_sapphire|—|reef_scrape|
|evt_enc_sunny_mirage_arch.png|PNG|800×450|RGB 无α|788693|8062ac59a2a487d3617aa7980d7c3045dfc329fe330caac775423d7f37d5e462|0/0|海|sunny_milk|—|—|
|evt_enc_tewi_chen_lucky_treasure_barrel.png|PNG|800×450|RGB 无α|787133|548580139de032788c5206f414fb45e620af1d7e2e4e806ab1eb0aa821a4083a|0/0|海|tewi, chen|—|—|
|evt_enc_wriggle_firefly_reef.png|PNG|800×450|RGB 无α|742529|334e300433ffd0b839706d90255a6ac69492ef84d2891ec1ee7c36af19ee1b7d|0/0|海|wriggle|—|reef_scrape|
|evt_enc_youmu_meiling_mist_dojo_raft.png|PNG|800×450|RGB 无α|754654|a6445ed7ab3a58cdbec6e0258f27ce441c8f115b1cac3c6336d8349c5ff88fc6|0/0|海|youmu, meiling|—|dense_fog|

## 4 · WebP 估算与静态兼容性

按 Windows 相对路径排序，净增序列等分十段取中点，Pillow 13.0.0 内存编码，800×450 RGB、quality=92、method=4。逐图输出/输入均值 20.78%，样本合计比 20.86%，约 4.79∶1。用合计比外推 256,949,062 B → 51.12 MiB，节省 79.14%。不含回收、替换、Git 历史与旁文件。

|样本|PNG B|WebP B|保留率|
|---|---|---|---|
|evt_sea_aesthetic_satori_koishi_mirror_dusk.png|658898|114536|17.38%|
|evt_sea_group_scarlet_nether_moonview.png|769718|162962|21.17%|
|evt_ship_lunasa_satori_remilia_rainy_tea.png|780325|165306|21.18%|
|evt_ship_luna_star_marisa_stargazing_deck.png|798954|174564|21.85%|
|evt_duo_chen_orin_dry_barrel_fish.png|811786|178526|21.99%|
|evt_duo_chen_nitori_fish_drone.png|840761|189426|22.53%|
|evt_duo_lily_cirno_snowball_petals.png|817737|172806|21.13%|
|evt_sea_lyrica_floating_synth_buoy.png|729495|146280|20.05%|
|evt_solo_wriggle_firefly_compass.png|763872|153552|20.10%|
|evt_enc_reimu_sea_torii.png|735261|149756|20.37%|

**PCK 纹理情景估算**。现役 315 份 .png.import 均为 compress/mode=0。按旁文件路径只读缓存头，命中 VP8L 315 份。假设仍用无损 WebP 存纹理，同一组样本用原 PNG 解码像素、Q92 解码像素分别在内存无损重编码，得到 5,391,972 与 5,008,636 B。按每张平均差外推 332 张，纹理负载预计减少 12.14 MiB（7.11%）。只模拟纹理载荷，编码器参数、导出过滤与封装均可改变结果。实际 .pck 差值待核实，未执行导入或导出。

### 兼容性检查

扫描 scenes/event_modal.gd、core/event_card_registry.gd 与 tests 下全部 79 份 test_*.gd。行号从 1 开始。运行时无仅 PNG、仅根目录或上述总量限制。弹窗优先读清单，递归补齐，按无后缀文件名建键。声明过的键会跳过后续同名文件，因此入仓前还应独立查重。注册表只管理插图键和差分。

|源码|实读行|用途|
|---|---|---|
|scenes/event_modal.gd|19, 638, 639, 644, 652, 653, 691, 705, 708, 723, 726|扩展名、递归、键优先级|
|core/event_card_registry.gd|256, 268, 875, 879, 882|主键和差分收集|
|core/event_pool_balancer.gd|18, 32, 34, 35|在船优先，其次未登船，否则 general。纯 NPC 不虚构门控|

### 总量与关联断言

按文件列出需复核的实际表达式及配套提示。322 为非访客卡、229 为非访客包。历史批次专属数量保持独立，避免全局替换。

|文件|行|性质|原文节选|
|---|---|---|---|
|tests/test_baton10c_rich_ledger_selfcheck.gd|116|表达式|check(bodies.size() == 333, "found exact 333 event bodies", "actual=%d" % bodies.size())|
|tests/test_baton10c_rich_ledger_selfcheck.gd|153|表达式|check(checked_bodies == all_cards.size() and all_cards.size() == 333, "all 333 event bodies untouched by BBCode", "checked=%d total=%d recruit_suffix=%d" % [checked_bodies, all_car|
|tests/test_baton13_release_readiness_selfcheck.gd|85|表达式|_check((events_res.get("errors", []) as Array).is_empty() and event_cards.size() == 333,|
|tests/test_baton13_release_readiness_selfcheck.gd|86|提示|"333 event cards loaded with 0 errors",|
|tests/test_baton15_balance_waterpower_selfcheck.gd|263|表达式|_check(cards.size() == 333, "T4: expected 333 event cards, got %d" % cards.size())|
|tests/test_baton23_5_ux_polish_selfcheck.gd|286|表达式|_check(reg.get_loaded_files().size() == 232 and reg.get_card_count() == 333, "V1 事件包 232 / 333 卡")|
|tests/test_baton23_5_ux_polish_selfcheck.gd|290|表达式|_check(non_g_files.size() == 232, "V1 磁盘事件 JSON 共 232 个")|
|tests/test_baton23_curation_visitors_selfcheck.gd|916|表达式|_expect(reg.get_card_count() == 333 and reg.get_loaded_files().size() == 232, "333 卡 / 232 包")|
|tests/test_baton23_curation_visitors_selfcheck.gd|939|表达式|_expect(raw_non_gallery.size() == 322 and unchanged, "非访客池 322 张卡权重/优先级/正文/条件零变化")|
|tests/test_baton23_curation_visitors_selfcheck.gd|1412|表达式|_expect(reg_base.get_card_count() == 322 and reg_full.get_card_count() == 333, "基线 322 与实验 333 注册表就绪")|
|tests/test_baton23_curation_visitors_selfcheck.gd|2386|表达式|_expect(ev_jsons.size() == 232 and json_art_hits.is_empty(), "232 个事件 JSON 零具体画作 ID：%s" % str(json_art_hits.slice(0, 3)))|
|tests/test_baton23_curation_visitors_selfcheck.gd|2436|表达式|_expect(ev_files.size() == 232 and non_g_files == 229, "事件包文件总数 232，其中非访客包 229 个")|
|tests/test_baton23_curation_visitors_selfcheck.gd|2532|表达式|_expect(ev_ill.size() == 315 and gp.size() == 5 and (manifest.get("sprites", {}) as Dictionary).size() == 247, "manifest event_illustrations=315、guest_portraits=5 且 sprites=247")|
|tests/test_baton23_curation_visitors_selfcheck.gd|2555|表达式|var idx_ok: bool = index.size() == 315 and modal.get_illustration_duplicates().is_empty()|
|tests/test_baton23_curation_visitors_selfcheck.gd|2569|表达式|_expect(ref_keys == decl_keys and ref_keys.size() == 315, "get_all_referenced_illustration_keys 与 315 清单键集合完全相等")|
|tests/test_baton25a_cg_weather_events_selfcheck.gd|100|提示|_check("art_manifest.json sprites=247 且 event_illustrations=315",|
|tests/test_baton25a_cg_weather_events_selfcheck.gd|102|表达式|and (manifest.get("event_illustrations", {}) as Dictionary).size() == 315)|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|65|表达式|_check("80 张 dispatch_duo PNG 存在、.import 完整且可加载", art_ok and png_files.size() == 80)|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|69|提示|_check("art_manifest.json sprites=247 且 event_illustrations=315",|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|71|表达式|and (manifest.get("event_illustrations", {}) as Dictionary).size() == 315)|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|81|表达式|var cards_ok := duo_cards.size() == 80 and ev_reg.get_last_load_errors().is_empty()|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|90|表达式|if dci.size() != 2:|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|97|提示|_check("80 张双人探查卡全部加载、无重名、插图有效且未泄漏进 day_start/salvage", cards_ok and not leaked_day_start)|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|169|提示|_check("4 套字库（2772 码点）对全部 80 张双人探查文案 FontFile.has_char 零缺字", font_ok)|
|tests/test_baton26a_hull_tiers_selfcheck.gd|108|表达式|_check((manifest.get("event_illustrations", {}) as Dictionary).size() == 315, "art_manifest event_illustrations == 315")|
|tests/test_baton26b_fortress_workshop_selfcheck.gd|109|表达式|_check((manifest.get("event_illustrations", {}) as Dictionary).size() == 315, "art_manifest event_illustrations == 315")|
|tests/test_baton26c_weather_vfx_selfcheck.gd|74|表达式|_check((manifest.get("event_illustrations", {}) as Dictionary).size() == 315, "art_manifest event_illustrations == 315")|
|tests/test_baton27_v05_event_skeleton_selfcheck.gd|502|提示|_check("R3: art_manifest.json 升级为 sprites=247, event_illustrations=315（实际 %d/%d）" % [sp_cnt, ill_cnt],|
|tests/test_baton27_v05_event_skeleton_selfcheck.gd|503|表达式|sp_cnt == 247 and ill_cnt == 315)|
|tests/test_baton27_v05_event_skeleton_selfcheck.gd|509|提示|_check("R4: data/events/ 升级为 232 文件 / 333 卡（实际 %d/%d）" % [files_cnt, cards_cnt],|
|tests/test_baton27_v05_event_skeleton_selfcheck.gd|510|表达式|files_cnt == 232 and cards_cnt == 333)|
|tests/test_baton28a_v05_polish_and_caps_selfcheck.gd|430|提示|_check("R3: art_manifest.json 升级为 sprites=247, event_illustrations=315（实际 %d/%d）" % [sp_cnt, ill_cnt],|
|tests/test_baton28a_v05_polish_and_caps_selfcheck.gd|431|表达式|sp_cnt == 247 and ill_cnt == 315)|
|tests/test_baton28a_v05_polish_and_caps_selfcheck.gd|436|提示|_check("R4: data/events/ 升级为 232 文件 / 333 卡（实际 %d/%d）" % [files_cnt, cards_cnt],|
|tests/test_baton28a_v05_polish_and_caps_selfcheck.gd|437|表达式|files_cnt == 232 and cards_cnt == 333)|
|tests/test_baton28b_35crew_synergies_merge_selfcheck.gd|143|提示|_check("D6: 事件注册表 232 文件 / 333 卡零错误加载（actual=%d/%d）" % [ev_reg.get_loaded_files().size(), ev_reg.get_card_count()],|
|tests/test_baton28b_35crew_synergies_merge_selfcheck.gd|144|表达式|ev_ok and ev_reg.get_loaded_files().size() == 232 and ev_reg.get_card_count() == 333)|
|tests/test_baton28b_35crew_synergies_merge_selfcheck.gd|459|提示|_check("R4: art_manifest.json 精确为 sprites=247, event_illustrations=315, guest_portraits=5",|
|tests/test_baton28b_35crew_synergies_merge_selfcheck.gd|461|表达式|and (manifest.get("event_illustrations", {}) as Dictionary).size() == 315|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|263|表达式|registry.load_from_file() and registry.get_loaded_files().size() == 232|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|264|表达式|and registry.get_card_count() == 333 and registry.get_last_load_errors().is_empty())|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|270|表达式|_check("illustration index has 315 unique entries", index.size() == 315|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|320|表达式|_check("manifest event_illustrations count 315 (+14 new arrivals)", manifest.event_illustrations.size() == 315)|
|tests/test_baton7b_events_merge_selfcheck.gd|116|表达式|_check(loaded and _registry.get_loaded_files().size() == 232 and _registry.get_card_count() == 333|
|tests/test_baton7b_events_merge_selfcheck.gd|117|表达式|and _registry.get_last_load_errors().is_empty() and cards.size() == 333,|
|tests/test_baton7b_events_merge_selfcheck.gd|130|表达式|_check(ids.size() == 333 and duplicate_ids.is_empty(),|
|tests/test_baton7b_events_merge_selfcheck.gd|135|表达式|_check(index.size() == 315 and modal.get_illustration_duplicates().is_empty(),|
|tests/test_baton7b_events_merge_selfcheck.gd|139|表达式|_check(declared.size() == 315 and declared.size() == index.size(),|
|tests/test_m3_events_selfcheck.gd|128|表达式|reg.get_loaded_files().size() == 232 and reg.get_card_count() == 333 and reg.get_last_load_errors().is_empty())|
|tests/test_m3_events_selfcheck.gd|1476|表达式|index.size() == 315 and all_indexed_art_ok and modal.get_illustration_duplicates().is_empty())|
|tests/test_m3_events_selfcheck.gd|1502|表达式|ref_keys.size() == 315 and ref_keys == declared_keys and ref_keys == _sorted_strings(ref_keys))|
|tests/test_v011_rc1_selfcheck.gd|799|表达式|_check(ev_ok and ev_reg.get_card_count() == 333, "333 event cards loaded for text scan (got %d)" % ev_reg.get_card_count())|
|tests/test_wave2_content_merge_selfcheck.gd|154|表达式|and entries.cards.size() == 27 + 65 + 7 + 125 + 11 + 4 + 80 + 14 and registry.get_card_count() == entries.cards.size(), "27 baseline + 65 Wave 2 + 7 Baton 7A crew arrival + 125 Bat|
|tests/test_wave2_content_merge_selfcheck.gd|172|表达式|_check(index.size() == 315 and index.keys().all(func(key: String) -> bool: return used.has(key))|

### 路径与扩展名风险

总量与关联断言表共涉及 18 个测试文件。下表给出逐行证据。

- test_baton25c_duo_dispatch_events_selfcheck.gd 仅平扫 dispatch_duo 子目录。改成递归、按清单分池验证 PNG 和 WebP，保留导入、加载、唯一键和泄漏检查。现行 dci.size() != 2 也会拒绝 3+ 人，扩展时另测有效且互异的成员。
- test_m3_events_selfcheck.gd 的根层白名单跳过子目录，只负责根层整洁。全索引另验分层或显式登记。新目录必须写清单。
- test_wave2_content_merge_selfcheck.gd 锁定觉的原图哈希。将旧指纹检查转到回收 PNG，现役补新指纹，保留原事件文件检查。其余固定路径以旧批次为限。
- test_v011_asset_integrity_selfcheck.gd 接受 WebP。28A 的模拟子目录测试仍需辅以真实纹理加载。

|测试文件|行|扫描、特定路径或夹具原文|
|---|---|---|
|tests/test_baton13_release_readiness_selfcheck.gd|100|_check(EventModalScript._normalize_pck_entry_name("evt_demo.webp.import") == "evt_demo.webp",|
|tests/test_baton13_release_readiness_selfcheck.gd|102|_check(EventModalScript._normalize_pck_entry_name("evt_demo.png.remap") == "evt_demo.png",|
|tests/test_baton13_release_readiness_selfcheck.gd|104|_check(EventModalScript._normalize_pck_entry_name("evt_demo.webp") == "evt_demo.webp",|
|tests/test_baton23_curation_visitors_selfcheck.gd|2544|var expected_path: String = "res://assets/sprites/events/gallery_visit/%s.png" % k|
|tests/test_baton25a_cg_weather_events_selfcheck.gd|10|"res://assets/sprites/events/weather/evt_salvage_dense_fog_buoy.png",|
|tests/test_baton25a_cg_weather_events_selfcheck.gd|11|"res://assets/sprites/events/weather/evt_salvage_cold_snap_icebox.png",|
|tests/test_baton25a_cg_weather_events_selfcheck.gd|12|"res://assets/sprites/events/weather/evt_salvage_driftwood_algae_raft.png",|
|tests/test_baton25a_cg_weather_events_selfcheck.gd|13|"res://assets/sprites/events/weather/evt_salvage_ghost_tide_torii_box.png",|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|4|const DUO_DIR: String = "res://assets/sprites/events/dispatch_duo"|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|46|var dir := DirAccess.open(DUO_DIR)|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|47|var png_files: Array[String] = []|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|48|var art_ok := dir != null|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|49|if dir != null:|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|50|dir.list_dir_begin()|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|51|var fn: String = dir.get_next()|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|52|while fn != "":|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|53|if not dir.current_is_dir() and fn.ends_with(".png"):|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|54|png_files.append(fn)|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|55|var full := DUO_DIR + "/" + fn|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|56|if not FileAccess.file_exists(full + ".import"):|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|57|printerr("MISSING IMPORT: ", full)|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|58|art_ok = false|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|59|var tex: Texture2D = ResourceLoader.load(full, "Texture2D") as Texture2D if ResourceLoader.exists(full) else null|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|60|if tex == null:|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|61|printerr("LOAD FAIL: ", full)|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|62|art_ok = false|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|63|fn = dir.get_next()|
|tests/test_baton25c_duo_dispatch_events_selfcheck.gd|64|dir.list_dir_end()|
|tests/test_baton28a_v05_polish_and_caps_selfcheck.gd|236|var fake_webp: String = ProjectSettings.globalize_path(tmp_root + "/sea_encounters/evt_test_28a_sub.webp")|
|tests/test_baton28a_v05_polish_and_caps_selfcheck.gd|242|var webp_ok: bool = EventModal.ALLOWED_IMAGE_EXTS.has("webp") and EventModal.ALLOWED_IMAGE_EXTS.has("png") \|
|tests/test_baton28a_v05_polish_and_caps_selfcheck.gd|243|and idx.has("evt_test_28a_sub") and str(idx.get("evt_test_28a_sub", "")).ends_with(".webp")|
|tests/test_baton28b_35crew_synergies_merge_selfcheck.gd|45|"res://assets/sprites/events/dispatch_duo/evt_duo_sakuya_satori_time_mind.png",|
|tests/test_baton28b_35crew_synergies_merge_selfcheck.gd|46|"res://assets/sprites/events/dispatch_duo/evt_duo_satori_utsuho_forgotten_instruction.png",|
|tests/test_baton28b_35crew_synergies_merge_selfcheck.gd|47|"res://assets/sprites/events/dispatch_duo/evt_duo_utsuho_youmu_glowing_radish.png",|
|tests/test_baton28b_35crew_synergies_merge_selfcheck.gd|188|if not _check_tex_and_import("res://assets/sprites/events/evt_crew_%s_arrival.png" % cid, Vector2(800, 450)):|
|tests/test_baton3_selfcheck.gd|1222|for directory: String in ["res://data/events", "res://assets/sprites/events"]:|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|120|"res://assets/sprites/events/evt_crew_reimu_arrival.png": "8551e5bc9c81f4648f0103439903cf334945fdc4ac782722adb5918d949aaaa0",|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|121|"res://assets/sprites/events/special/evt_daily_satori_deck.png": "6c64c505800c8cd3be11ed0a411aab19e2571c89d4d0d1309c7d2de47e6fb75f",|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|122|"res://assets/sprites/events/special/evt_touhou_remilia_water.png": "d0960a974cb0fd2a9e352e262a8ab131cd76c73eea15dd5cf9f9640dde32dbf0",|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|135|"res://assets/sprites/events/evt_enc_duo_satori_koishi.png": "5633820784b91eee99f32786c62220cf41ba95b45e2fa6669652939c48289d10",|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|136|"res://assets/sprites/events/evt_enc_quartet_scarlet_komeiji.png": "2508ed8071c4a8299b97793af6ed36e745362a9bddd27fc6ec8181f9acb14628",|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|137|"res://assets/sprites/events/evt_enc_swap_remilia_koishi.png": "3e1a27dd0446958dcfc338164ed0b79c6075d195e3dc09afb15a2b8d23a46e48",|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|138|"res://assets/sprites/events/evt_enc_swap_satori_flandre.png": "fe61c8b672dedb57fe0d49b15d1ae4d44782a27b71d8652011c2c980379aac7b",|
|tests/test_baton7a_crew_sig_merge_selfcheck.gd|277|var ill_path := "res://assets/sprites/events/%s.png" % ill_key|
|tests/test_baton7b_events_merge_selfcheck.gd|74|"res://assets/sprites/events/evt_crew_reimu_arrival.png": "8551e5bc9c81f4648f0103439903cf334945fdc4ac782722adb5918d949aaaa0",|
|tests/test_baton7b_events_merge_selfcheck.gd|75|"res://assets/sprites/events/special/evt_daily_satori_deck.png": "6c64c505800c8cd3be11ed0a411aab19e2571c89d4d0d1309c7d2de47e6fb75f",|
|tests/test_baton7b_events_merge_selfcheck.gd|76|"res://assets/sprites/events/special/evt_touhou_remilia_water.png": "d0960a974cb0fd2a9e352e262a8ab131cd76c73eea15dd5cf9f9640dde32dbf0",|
|tests/test_baton7b_events_merge_selfcheck.gd|169|var expected: String = "res://assets/sprites/events/%s.png" % key|
|tests/test_captain_selfcheck.gd|225|and game._hud.get_event_modal().get_illustration_path(card.illustration_key) == "res://assets/sprites/events/evt_crew_reimu_arrival.png")|
|tests/test_m3_events_selfcheck.gd|1388|_check("EventModal 默认扫描 res://assets/sprites/events 建立索引且缺失键返回空串",|
|tests/test_m3_events_selfcheck.gd|1390|and modal.get_illustration_path("evt_bg_deck_dawn").ends_with("evt_bg_deck_dawn.png") \|
|tests/test_m3_events_selfcheck.gd|1465|var valid_layers: Array[String] = ["generic", "weather", "special", "dispatch_duo"]|
|tests/test_m3_events_selfcheck.gd|1466|var explicit_art := ConfigLoader.get_dict(ConfigLoader.load_dict("res://data/art_manifest.json"), "event_illustrations")|
|tests/test_m3_events_selfcheck.gd|1467|var all_indexed_art_ok := true|
|tests/test_m3_events_selfcheck.gd|1468|for key: String in index:|
|tests/test_m3_events_selfcheck.gd|1469|var path: String = index[key]|
|tests/test_m3_events_selfcheck.gd|1470|var layer := path.trim_prefix("res://assets/sprites/events/").get_slice("/", 0)|
|tests/test_m3_events_selfcheck.gd|1471|var texture := ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null|
|tests/test_m3_events_selfcheck.gd|1472|if (not valid_layers.has(layer) and explicit_art.get(key) != path) or texture == null:|
|tests/test_m3_events_selfcheck.gd|1523|var ev_dir: DirAccess = DirAccess.open("res://assets/sprites/events")|
|tests/test_m3_events_selfcheck.gd|1524|if ev_dir != null:|
|tests/test_m3_events_selfcheck.gd|1525|ev_dir.list_dir_begin()|
|tests/test_m3_events_selfcheck.gd|1526|var fname: String = ev_dir.get_next()|
|tests/test_m3_events_selfcheck.gd|1527|while fname != "":|
|tests/test_m3_events_selfcheck.gd|1528|if not fname.begins_with(".") and not ev_dir.current_is_dir():|
|tests/test_m3_events_selfcheck.gd|1529|var path := "res://assets/sprites/events/" + fname.trim_suffix(".import")|
|tests/test_m3_events_selfcheck.gd|1530|if not explicit_art.values().has(path):|
|tests/test_m3_events_selfcheck.gd|1531|events_root_clean = false|
|tests/test_m3_events_selfcheck.gd|1532|fname = ev_dir.get_next()|
|tests/test_m3_events_selfcheck.gd|1533|ev_dir.list_dir_end()|
|tests/test_v011_asset_integrity_selfcheck.gd|152|var is_asset_dir: bool = rel in ["assets/sprites/blocks", "assets/sprites/crew", "assets/sprites/events", "assets/sprites/sea_props"]|
|tests/test_v011_asset_integrity_selfcheck.gd|154|continue|
|tests/test_v011_asset_integrity_selfcheck.gd|155|if ext != "" and not ["png", "webp", "jpg", "jpeg", "json", "otf", "ttf", "tres", "tscn"].has(ext):|
|tests/test_wave2_content_merge_selfcheck.gd|175|EventModal._collect_image_files_recursive("res://assets/sprites/events", "", image_files)|
|tests/test_wave2_content_merge_selfcheck.gd|177|return index.get(file.get_file().get_basename()) == "res://assets/sprites/events/" + file),|
|tests/test_wave2_content_merge_selfcheck.gd|185|_check(FileAccess.get_sha256("res://data/events/salvage/touhou_satori.json") ==|
|tests/test_wave2_content_merge_selfcheck.gd|186|"94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310"|
|tests/test_wave2_content_merge_selfcheck.gd|187|and FileAccess.get_sha256("res://assets/sprites/events/special/evt_crew_satori_arrival.png") ==|
|tests/test_wave2_content_merge_selfcheck.gd|188|"bf2eefb053480a2e38690cb01bdebfa27c7df885db1d415af0857251cfa54517", "original Satori event and restored arrival art fingerprints")|

## 5 · 拟分三棒合入

每张新图和回收图各配一张新卡。拟按每包最多 5 张、单卡含分隔行不超过 84 行、外层含末尾换行不超过 10 行，合计 ≤430 行。按测试相同口径用换行符切分计数，超限先拆包再更新总数。跨子目录同池可拼包。

|棒|来源与动作|新增 JSON 包|新增卡及键|累计包 / 卡 / 键|非访客包 / 卡|
|---|---|---|---|---|---|
|1|A 跳过。B 换 11、回收海遇 11。C 老角色返修余 10 + 新角色双人 93|3 回收 + 21 探查|114|256 / 447 / 429|253 / 436|
|2|多人船上日常 76 + 02_solo_ship_events_new14 的 28|21 日常|104|277 / 551 / 533|274 / 540|
|3|多人海上偶遇 63 + 海上偶遇 48 + 01_sea_encounter_new14 的 14|25 海遇|125|302 / 676 / 658|299 / 665|

第一棒先处理路径、哈希和断言，后续只同步批次基线。探查 80 → 183，day_start 118 → 129 → 233 → 358。每棒检查文件名、清单、引用集合相等，逐图加载、检查条件可满足性，并复核相同题材的不同画面，避免重复文案。海遇多人卡需全员未上船，单独测后期可触发率。

**建议最后一棒统一重编四套字体**。前两棒先累计缺字清单，避免多次二进制变更。若中间批次也要独立发布或缺字门禁失败，就在受影响批次重编，不跳过门禁。末棒重扫所有事件文案、核字形、跑全套测试并对照导出包体。

现役字体为 assets/fonts/touhouark_kai_medium.ttf、assets/fonts/touhouark_serif_bold.otf、assets/fonts/touhouark_serif_regular.otf、assets/fonts/touhouark_serif_semibold.otf。

