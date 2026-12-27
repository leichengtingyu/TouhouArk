# TouhouArk v0.5 收口前历史遗留清债审计

## 总策划速览摘要

| 先看什么 | 已核实 | Baton 30 建议 |
| --- | --- | --- |
| 名作定名 | 末批 7a565e3 新增 **34** 幅，33 幅常规加 1 幅隐藏。空标题 **0**，正式定名状态待核实。《赏金猎人》指向 1985 年漫画。 | 用 §1.1 逐行定名，隐藏奖励单独确认。按 1993 年港片意图复核出处与题词，改卡后同步 16 处哈希。 |
| 设施与旗标 | **5** 隐藏（含 2 废弃）加 **1** 旗标锁，孤儿 **0**。冰柜恢复可见会重新参与进化和永久锁，4 份测试直接冲突。 | 先定旧局迁移。过滤器旗标供红澡盆联动，保留。 |
| 算力锅 | 仅打捞。第 3 天单人平稳海况、无历史排除时 **2/1073 ≈ 0.186%**。高优先级天气卡可用时为 0。 | 先试权重 2 → 10，另看抽到后是否有 10 废料。第三选项基础 +45 废料及 +2 玉，与解锁路线竞争。 |
| 漏网彩蛋 | 《自机组的馒馒来》已入主仓。v0.2.0新增 的 80 张均有对应。暂存 **5** 张独立未入池卡，古罗盘 1 图待修，4 张里程碑缺图。 | 不重做馒馒来。另看齿轮奔跑差分。 |
| 文案 | 302 包、676 卡、1,848 选项。开发残留及明确提示数值冲突均未找到。**2** 处持有门槛高于扣款、**11** 项“灵玉”、**25** 张单人视角候选。5 对同文为差分。 | 先核资格提示和自机命令自己的选项。§4.8 列 29C 的 **38** 张群像。 |
| 投放 | **96** 项无直接代价高收益，废料 >10 共 79 项、给玉 20 项、重叠 3 项。净给玉共 62 卡，投放应急道具 41 次。 | 优先评估兼得项和正废料航程放大，按实际池与优先级复跑。 |

按当前未提交工作树静态审计。建议与候选不计作确定缺陷。证据位置为仓根相对路径，暂存另有根目录说明。行号从 1 起算。

## 一　名作命名与出处

读取 `git log -p -- data/artworks/artwork_cards.json` 全部补丁，再逐提交用 `git show` 解析完整数组，按相邻版本 ID 集合差计算。首版对空集。改写数按共有 ID 对象值变化计算，单纯换序不算。工作树与末次提交的卡数组一致。

| 提交 | 日期及提交标题 | 新增 | 删除 | 改写 | 累计 |
| --- | --- | --- | --- | --- | --- |
| 48932c23b4d6065dfa19cd412d412af36256844f | 2026-12-18 feat(5.1A): artwork backend, salvage pity, art_frame_2x1 & dual stores | 6 | 0 | 0 | 6 |
| f5b41999f3dde1a500d172a018d0f1546dd356d5 | 2026-12-18 chore(baton8): finalize 48 artworks and regression tests | 42 | 0 | 6 | 48 |
| 38a358053cceca3fb22502c6473f25f6cebd9fcf | 2026-12-19 feat(baton11): expand artworks to 99, replace 3 redrawn plates, rebuild OFL font subsets | 51 | 0 | 0 | 99 |
| 7a565e32e8fdab10798905b366d5f3e8b306adfb | 2026-12-25 feat(baton25b): add 33 artworks, hidden completion reward After Closing, fix guide A5 & rebuild 4 fonts (2744) | 34 | 0 | 0 | 133 |

卡表 `data/artworks/artwork_cards.json` 与 `assets/artworks/artworks_manifest.json` 各 133 条，ID 集相同。逐图解码后路径、类别或宽高差异 0 项（—）。清单 title_cn 与卡 title 不同 43 项，含原作名与游戏题名分流，不能按清单自动回填。

### 1.1　末批全表 · 按 JSON 顺序

提交标题中的 33 对应常规新增，另有 is_hidden_completion_reward=true 的《闭馆之后》。这一批共有 34 条，空 title 为 0。未找到作者定名状态字段。建议先审常规 33 条，隐藏奖励单列确认。表中 image 取文件名，统一前缀 `res://assets/artworks/`，末列供作者填写。

| 序 | id | category | image | title | epigraph | origin_title · origin_creator · origin_year · origin_country | origin_note | variant_of / 标记 | 作者定名 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | art_hello_mr_tree | film_tv | art_hello_mr_tree.webp | 树先生的雾中小院 | 一树烟火垂在雾里，恍惚间连漏水的响动也变得遥远而安静。 | 《Hello，树先生》 · 韩杰 · 2011年 · 中国 | 以半梦半醒的荒诞笔触描摹乡村青年树先生的精神漂泊与幻景。 | — |  |
| 2 | art_doraemon | film_tv | art_doraemon.webp | 百宝袋里的蓝晴天 | 掀开四次元口袋的瞬间，再棘手的破洞也总能掏出恰好合用的道具。 | 《哆啦A梦》 · 藤子·F·不二雄 · 1969年 · 日本 | 国民级科幻喜剧漫画，未来道具与日常友情陪伴数代读者成长。 | — |  |
| 3 | art_the_400_blows | film_tv | art_the_400_blows.webp | 奔向大海的少年 | 一路逃离喧嚣与束缚，直到咸风迎面扑来，才终于看见辽阔的海岸线。 | 《四百击》 · 弗朗索瓦·特吕弗 · 1959年 · 法国 | 法国新浪潮奠基之作，结尾少年奔向大海的定格成为影史经典。 | — |  |
| 4 | art_saint_seiya_twelve_temples | film_tv | art_saint_seiya_twelve_temples.webp | 十二宫的黄金星焰 | 纵使夜浪压顶，只要小宇宙尚未熄灭，便能护住整座船舱的光明。 | 《圣斗士星矢·黄金十二宫》 · 车田正美 · 1986年 · 日本 | 热血少年漫画经典篇章，圣斗士们闯过黄道十二宫守护雅典娜。 | — |  |
| 5 | art_merry_christmas_mr_lawrence | film_tv | art_merry_christmas_mr_lawrence.webp | 霜夜里的旧礼帽 | 风雪把立场切得锋利，唯有那一句轻声问候，短暂融化了整片冰冷。 | 《圣诞快乐，劳伦斯先生》 · 大岛渚 · 1983年 · 日本 / 英国 | 借战俘营中的文化冲突与人性微光，配以坂本龙一传世配乐。 | — |  |
| 6 | art_castle_in_the_sky | film_tv | art_castle_in_the_sky.webp | 云海彼端的浮空石 | 飞行石微微发亮，风浪再猛，方舟也仿佛记起了云层之上的方向。 | 《天空之城》 · 宫崎骏 · 1986年 · 日本 | 吉卜力经典奇幻冒险，讲述少年少女追寻天空之城拉普达的旅程。 | — |  |
| 7 | art_the_truman_show | film_tv | art_the_truman_show.webp | 海幕尽头的阶梯 | 撞破蓝天布景的那一刻，潮声重新变得真实而宽广。 | 《楚门的世界》 · 彼得·威尔 · 1998年 · 美国 | 以一座巨大摄影棚寓言现代媒介社会与个体追求真实的勇气。 | — |  |
| 8 | art_my_own_swordsman | film_tv | art_my_own_swordsman.webp | 同福客栈的灯笼账 | 江湖再大，也比不上掌柜灯下算清的那一笔柴米油盐与笑语欢声。 | 《武林外传》 · 尚敬 / 宁财神 · 2006年 · 中国 | 章回体古装情景喜剧，借同福客栈日常演尽市井温情与侠义幽默。 | — |  |
| 9 | art_the_legend_of_ji_gong | film_tv | art_the_legend_of_ji_gong.webp | 破扇轻摇散愁浪 | 破蒲扇随手一挥，漏水的麻烦与阴沉的海雾仿佛都轻了几分。 | 《活佛济公》 · 游本昌 / 民间传说 · 1985年 · 中国 | 取材南宋高僧传说，以诙谐自在的济世形象广为流传。 | — |  |
| 10 | art_slam_dunk | film_tv | art_slam_dunk.webp | 逆光篮筐下的汗水 | 不到最后一声哨响，谁也不肯松开握紧缆绳与护板的手。 | 《灌篮高手》 · 井上雄彦 · 1990年 · 日本 | 青春体育漫画巅峰之作，湘北五虎的热血比赛燃动几代观众。 | — |  |
| 11 | art_phoenix_tezuka | film_tv | art_phoenix_tezuka.webp | 跨越潮汐的火之翼 | 羽翼掠过漆黑夜海，每一次坠落与修复都成为重生的序曲。 | 《火之鸟》 · 手冢治虫 · 1954年 · 日本 | 横跨古今未来的宏大漫画史诗，借不死火之鸟叩问生命与时间。 | — |  |
| 12 | art_despicable_me | film_tv | art_despicable_me.webp | 小小工兵的黄铜扳手 | 热闹得有点吵，可这一屋子黄澄澄的小帮手修起船来倒毫不含糊。 | 《神偷奶爸》 · 皮埃尔·柯芬 / 克里斯·雷纳德 · 2010年 · 美国 | 喜剧动画佳作，俏皮小黄人与奶爸反派组成温馨又闹腾的家庭。 | — |  |
| 13 | art_five_centimeters_per_second | film_tv | art_five_centimeters_per_second.webp | 樱雪飘落的速度 | 时间像船外飘散的雪沫，静静拉长了距离，也留下了清透的回忆。 | 《秒速五厘米》 · 新海诚 · 2007年 · 日本 | 以极致细腻的光影与铁道意象，抒写青春聚散与错失的惆怅。 | — |  |
| 14 | art_breathless | film_tv | art_breathless.webp | 海风中的跳切镜头 | 节奏忽快忽慢，偏偏在最紧绷的拐角抢出了那一秒喘息。 | 《精疲力尽》 · 让-吕克·戈达尔 · 1960年 · 法国 | 法国新浪潮代表作，以大胆的跳切与手持镜头改写电影语法。 | — |  |
| 15 | art_the_shawshank_redemption | film_tv | art_the_shawshank_redemption.webp | 雨夜重生的石锤声 | 只要工具还在手里，再漫长的暴雨夜也终究会被凿出天光。 | 《肖申克的救赎》 · 弗兰克·德拉邦特 · 1994年 · 美国 | 影史经典剧情片，以二十年坚持诠释希望与自由的力量。 | — |  |
| 16 | art_kikujiro | film_tv | art_kikujiro.webp | 盛夏堤岸的铃铛声 | 路边晃动的风铃声一响，再狼狈的远行也多了几分晴朗笑意。 | 《菊次郎的夏天》 · 北野武 · 1999年 · 日本 | 配乐悠扬的温情公路片，讲述大叔陪少年寻母的夏日旅程。 | — |  |
| 17 | art_the_intouchables | film_tv | art_the_intouchables.webp | 并肩滑过暗礁的风 | 性格迥异的两个人搭档掌舵，反倒把沉闷的雨夜过出了轻快节奏。 | 《触不可及》 · 奥利维埃·纳卡什 / 埃里克·托莱达诺 · 2011年 · 法国 | 改编自真实经历，以幽默而真诚的友谊融化阶层与命运的藩篱。 | — |  |
| 18 | art_blade_runner | film_tv | art_blade_runner.webp | 霓虹雨帘中的霓光 | 雨点落在冷青的玻璃上，跳闸的警告灯在雾里忽明忽暗。 | 《银翼杀手》 · 雷德利·斯科特 · 1982年 · 美国 | 赛博朋克视觉美学丰碑，在阴雨都市中追问记忆与人性的定义。 | — |  |
| 19 | art_scent_of_a_woman | film_tv | art_scent_of_a_woman.webp | 灯火摇曳的探戈步 | 就算眼前雾气浓重，踩稳节拍就能在颠簸的甲板上优雅转身。 | 《闻香识女人》 · 马丁·布莱斯特 · 1992年 · 美国 | 阿尔·帕西诺奥斯卡封帝之作，失明上校与青年学生彼此救赎。 | — |  |
| 20 | art_arzach | film_tv | art_arzach.webp | 无声白翼掠过沙海 | 不必多言，只凭翼尖切开风浪的方向，便知道前方自有归处。 | 《阿扎克》 · 莫比乌斯 · 1975年 · 法国 | 无对白幻想漫画杰作，以极简线条与奇崛地貌开创欧洲科幻美学。 | — |  |
| 21 | art_asterix | film_tv | art_asterix.webp | 高卢人的神奇药锅 | 小小营寨偏偏顶住了重重浪墙，大概全靠锅里咕嘟作响的那点劲儿。 | 《阿斯泰利克斯历险记》 · 勒内·戈西尼 / 阿尔贝·乌德佐 · 1959年 · 法国 | 享誉欧洲的幽默冒险漫画，高卢小村借奇趣智慧对抗罗马大军。 | — |  |
| 22 | art_waterloo_bridge | film_tv | art_waterloo_bridge.webp | 薄雾桥畔的旧护身符 | 灯火晕开在湿润的河雾里，一纸旧符安静地压住了夜半惊雷。 | 《魂断蓝桥》 · 茂文·勒鲁瓦 · 1940年 · 美国 | 经典黑白爱情名片，以战时雾中邂逅与离别成为影史凄美绝唱。 | — |  |
| 23 | art_dragon_ball | film_tv | art_dragon_ball.webp | 聚齐七颗星光的航程 | 海图上的标记逐一亮起，攒下的每一块废料都在等那一声愿望达成。 | 《龙珠》 · 鸟山明 · 1984年 · 日本 | 影响全球的冒险格斗漫画，从寻宝少年成长为守护世界的传奇。 | — |  |
| 24 | art_angry_birds | video_game | art_angry_birds.webp | 木构防线的弹弓节奏 | 算准落点与木梁受力，就能在巨浪拍下前稳稳挡住第一波撞击。 | 《愤怒的小鸟》 · Rovio · 2009年 · 芬兰 | 风靡全球的物理弹射休闲游戏，以简洁力学与鲜明角色深入人心。 | — |  |
| 25 | art_mount_and_blade_warband | video_game | art_mount_and_blade_warband.webp | 战团甲板上的集结号 | 号角一响，船上的每位同伴都各就各位，护板与水泵齐声运转。 | 《骑马与砍杀·战团》 · TaleWorlds · 2010年 · 土耳其 | 高自由度中世纪沙盒动作策略经典，以骑战与军团指挥闻名。 | — |  |
| 26 | art_nude_descending_a_staircase | classical_art | art_nude_descending_a_staircase.webp | 层叠残影的步履韵律 | 每一级楼梯都拆成连贯的几何剪影，赶路的脚步快得像拉出残影。 | 《下楼梯的裸女》 · 马塞尔·杜尚 · 1912年 · 法国 | 融合立体主义与未来主义动势，将连续动作分解为时间序列。 | — |  |
| 27 | art_the_seasons_summer_mucha | classical_art | art_the_seasons_summer_mucha.webp | 金穗缠绕的盛夏弧光 | 烫金的卷草与日光铺满画框，连潮湿的船舱也多了一分晴暖气息。 | 《四季·夏》 · 阿尔丰斯·穆夏 · 1896年 · 捷克 | 新艺术运动标志性装饰画，以流畅曲线与金暖配色礼赞四季。 | — |  |
| 28 | art_the_gleaners | classical_art | art_the_gleaners.webp | 低头拾穗的微光 | 哪怕是海浪边散落的碎木与旧钉，拾掇齐整也能垒起安稳的舱壁。 | 《拾穗者》 · 让-弗朗索瓦·米勒 · 1857年 · 法国 | 巴比松画派写实代表作，以庄重构图赞颂田野间勤劳的身影。 | — |  |
| 29 | art_the_dream_rousseau | classical_art | art_the_dream_rousseau.webp | 月下丛林的静谧梦境 | 奇花异叶在暗夜中轻摇，仿佛替躁动的深海铺上一层安稳梦纱。 | 《梦》 · 亨利·卢梭 · 1910年 · 法国 | 素朴派代表杰作，将神秘热带丛林与红绒沙发并置于月色之中。 | — |  |
| 30 | art_immortal_in_splashed_ink | classical_art | art_immortal_in_splashed_ink.webp | 泼墨云水间的笑意 | 寥寥几笔泼墨，便把船外千层风浪化作微醺时的一抹云烟。 | 《泼墨仙人图》 · 梁楷 · 南宋 · 中国 | 中国写意人物画巅峰，以大笔泼墨传神写就逍遥自在之态。 | — |  |
| 31 | art_broadway_boogie_woogie | classical_art | art_broadway_boogie_woogie.webp | 红黄蓝格的跳动律动 | 明快的方格如同甲板上井然有序的电路，每一道电流都踩准拍点。 | 《百老汇爵士乐》 · 皮特·蒙德里安 · 1943年 · 荷兰 | 几何抽象晚期杰作，用跳跃的色块呼应纽约街区与爵士节奏。 | — |  |
| 32 | art_number_31_pollock | classical_art | art_number_31_pollock.webp | 飞溅星轨的狂澜节奏 | 看似纵横交错的墨线，细看却稳稳托住了整张画布的张力与均衡。 | 《第31号》 · 杰克逊·波洛克 · 1950年 · 美国 | 抽象表现主义滴画代表作，以全身动作能量编织密集视觉韵律。 | — |  |
| 33 | art_bacchus_caravaggio | classical_art | art_bacchus_caravaggio.webp | 暗室烛光里的琥珀杯 | 明暗交界的暖光斜照船舷，举杯之间，白昼积攒的物资又多了几分余量。 | 《酒神》 · 米开朗基罗·梅里西·达·卡拉瓦乔 · 约1596年 · 意大利 | 巴洛克明暗对照法名作，以写实静物与鲜活神态赋予古典题材生命。 | — |  |
| 34 | art_after_closing | classical_art | art_after_closing.webp | 闭馆之后 | 灯火暗去，潮声渐远；感谢你陪这艘方舟把每一幅画都平安送回岸边。 | No.100 闭馆以后 · 策制与美术指导：leichengtingyu · AI 绘制：豆龙 (ChatGPT) · 2026年 · 幻想乡方舟特展 | 全收集典藏致敬：献给每一位在风浪与夜色间守住灯光、点亮图鉴的船长与制作协作者。闭馆之后，展厅里留下的最后一盏暖灯永远为你亮着。 | 隐藏奖励 |  |

### 1.2　早期 99 幅筛查

空标题 0，缺 origin_note 0，重名 2 组。按去书名号同名、差分重名、极短题或宽泛指代、出处内部冲突列候选。短题可保留，重名差分已有 variant_of 区分。仅按仓内线索审查，外部版本考据待核实。

| 批次 | ID | 题名 | 出处 | variant_of | 复核理由 |
| --- | --- | --- | --- | --- | --- |
| f5b4199 | art_the_son_of_man | 人之子 | 《人子》 | — | 重名，确认是否给差分加副题 |
| f5b4199 | art_the_son_of_man_alt | 人之子 | 《人子》 | art_the_son_of_man | 重名，确认是否给差分加副题 |
| f5b4199 | art_the_scream | 呐喊 | 《呐喊》 | — | 沿用原题、短题、泛称或角色名，独立辨识度待审 |
| f5b4199 | art_the_night_watch | 夜巡 | 《夜巡》 | — | 沿用原题、短题、泛称或角色名，独立辨识度待审 |
| f5b4199 | art_spring_excursion | 游春图 | 《游春图》 | — | 沿用原题 |
| f5b4199 | art_the_swing | 秋千 | 《秋千》 | — | 沿用原题、短题、泛称或角色名，独立辨识度待审 |
| f5b4199 | art_court_ladies_with_flowers | 簪花 | 《簪花仕女图》 | — | 短题、泛称或角色名，独立辨识度待审 |
| f5b4199 | art_mona_lisa | 古明地觉 | 《蒙娜丽莎》 | — | 短题、泛称或角色名，独立辨识度待审 |
| f5b4199 | art_girl_before_a_mirror | 镜前少女 | 《镜前少女》 | — | 沿用原题 |
| f5b4199 | art_the_shining_laevateinn | 闪芙 | 《闪灵》 | — | 重名，确认是否给差分加副题、短题、泛称或角色名，独立辨识度待审 |
| f5b4199 | art_the_shining_axe | 闪芙 | 《闪灵》 | art_the_shining_laevateinn | 重名，确认是否给差分加副题、短题、泛称或角色名，独立辨识度待审 |
| 48932c2 | art_the_matrix | 西装暴徒 | 《黑客帝国》 | — | 短题、泛称或角色名，独立辨识度待审 |
| f5b4199 | art_grand_theft_auto_v | GTFⅢ | 《侠盗猎车手V》 | — | 题名 GTFⅢ 与源文件 GTAV 的字母、代数不同，是否有意玩梗待核实 |
| 48932c2 | art_super_mario | 1-1 | 《超级马力欧》 | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_fine_wind_clear_morning | 凯风快晴 | 《凯风快晴》 | — | 沿用原题 |
| 38a3580 | art_madonna_and_donors_ethiopia | 朝圣 | 《圣母子与供养人》 | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_nighthawks | 夜雀 | 《夜鹰》 | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_ophelia | 流雏 | 《奥菲利亚》 | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_codex_zouche_nuttall | 渡 | 《祖切-纳托尔手抄本》第75页 | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_lovers_under_umbrella_snow | 茄伞 | 《雪中相合伞》 | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_city_hunter | 赏金猎人 | 《城市猎人》 | — | film_tv 与漫画出处冲突，见下 |
| 38a3580 | art_modern_times | 流水线 | 《摩登时代》 | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_the_godfather | 话事人 | 《教父》 | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_the_painted_veil | 慈悲 | 《面纱》 | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_minecraft | 第一夜 | 《我的世界》（Minecraft） | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_dragon_quest | The first war | 《勇者斗恶龙》 | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_ori_and_the_blind_forest | 精灵与萤火意志 | 《奥日与黑暗森林》 | — | 题名写“萤火意志”，原图文件名及出处写“黑暗森林”，题词写银之树，是否跨作借题待核实 |
| 38a3580 | art_dead_space | 第一工程师 | 《死亡空间》 | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_terraria | 寻宝 | 《泰拉瑞亚》（Terraria） | — | 短题、泛称或角色名，独立辨识度待审 |
| 38a3580 | art_bayonetta | 现在是魔女时间 | 《猎天使魔女》（Bayonetta） | — | 短题、泛称或角色名，独立辨识度待审 |

### 1.3　《城市猎人》与冻结点

当前《赏金猎人》归入 film_tv。作者、年份、国家和 origin_note 明确落在北条司、1985 年、日本漫画，epigraph 的“写下暗号”呼应 XYZ，未点出成龙或港片。若按作者指定的 1993 年成龙港片版，应联审来源四字段、题词和配图，漫画可留作改编来源。清单原图名仅为《城市猎人》.png，单凭文件名无法断定取景版本。

`data/artworks/artwork_cards.json` 第 1942–1968 行，保留对象原文。

```json
    {
      "id": "art_city_hunter",
      "title": "赏金猎人",
      "category": "film_tv",
      "image": "res://assets/artworks/art_city_hunter.webp",
      "epigraph": "写下暗号便有人接手危局，闪身避险与紧急合闸同样干脆利落。",
      "origin_title": "《城市猎人》",
      "origin_creator": "北条司",
      "origin_year": "1985年",
      "origin_country": "日本",
      "origin_note": "新宿街头硬派与搞笑并存的侦探动作漫画，留言板上的“XYZ”是绝境中最后的委托暗号。",
      "modifiers": [
        {
          "target": "flood",
          "stat_key": "hull_damage_evade_chance",
          "op": "ADD",
          "value": 0.1
        },
        {
          "target": "flood",
          "stat_key": "crew.reset_seconds",
          "op": "MULT",
          "value": -0.12
        }
      ],
      "enabled": true
    }
```

当前原始字节 SHA256 为 `e84bca3eb7fb31899d1f8e7af5b5c32c8c7be33af9d521a1bedcf19181059fcb`。同值常量共 16 处。改动后按最终文件字节重新计算。另见 tests/test_baton25b_artworks_easter_egg_selfcheck.gd:138–139 的字库覆盖检查。

| 需同步的测试 | 行 |
| --- | --- |
| tests/test_baton23_5_ux_polish_selfcheck.gd | 1221 |
| tests/test_baton23_curation_visitors_selfcheck.gd | 2412 |
| tests/test_baton24_5_vertical_pressure_selfcheck.gd | 8 |
| tests/test_baton24_6a_sanae_hazards_ui_selfcheck.gd | 18 |
| tests/test_baton24_7_ladder_hazards_hygiene_selfcheck.gd | 20 |
| tests/test_baton24_8_ukiyoe_ui_investigation_selfcheck.gd | 32 |
| tests/test_baton24a_routes_weather_selfcheck.gd | 1000 |
| tests/test_baton24b_weather_pack_selfcheck.gd | 19 |
| tests/test_baton25a_cg_weather_events_selfcheck.gd | 51 |
| tests/test_baton25c_duo_dispatch_events_selfcheck.gd | 13 |
| tests/test_baton26a_hull_tiers_selfcheck.gd | 52 |
| tests/test_baton26b_fortress_workshop_selfcheck.gd | 42 |
| tests/test_baton26c_weather_vfx_selfcheck.gd | 36 |
| tests/test_baton27_v05_event_skeleton_selfcheck.gd | 17 |
| tests/test_baton28a_v05_polish_and_caps_selfcheck.gd | 23 |
| tests/test_baton28b_35crew_synergies_merge_selfcheck.gd | 79 |

## 二　旧家具、进化与旗标

### 2.1　六项命中与两项对照

5 件隐藏，其中 2 件同时废弃。另 1 件由旗标锁定。过滤器只要求荷取在船，制冷器作路线对照。读取 blocks、milestone_blocks、blocks_extra 及 data/blocks 目录，旧卡按 data/m2_config.json 的 blocks 与 build.furniture 补名、标签和费用。费用列为废料 / 奉纳玉，— 表示未声明。

| ID · 名称 | 定义 | 可见性与前置 | 格数 | 费用 | 说明与效果原值 |
| --- | --- | --- | --- | --- | --- |
| crate_1x1 · 防撞箱 | data/blocks_data.json | hide_from_build_bar | 1×1 | 2 / — | 防撞箱：摆在过道上不再堵死寻路，仍可抵消邻格破窗灌水。 ["solid_body","window_buffer"] |
| bulkhead_2x2 · 水密壁 | data/blocks_data.json | hide_from_build_bar | 2×2 | 5 / — | 临时舱壁：占四格，专治各种乱放。 ["solid_body","water_barrier"] |
| big_fat_fish_pot_1x1 · 大肥鱼的铁盆算力锅 | data/blocks_data.json | required_flag=unlocked_big_fat_fish_pot | 1×1 | 8 / 1 | 全船泵效 +25% · 全船跳闸阈值 +15%（需奇遇解锁，限 1 座） [{"scope":"ship","target":"flood","stat_key":"pump_efficiency","op":"MULT","value":0.25},{"scope":"ship","target":"flood","stat_key":"power_trip_threshold_pct","op":"ADD","value":15.0}] |
| wall_gear_1x1 · 墙挂件 | data/m2_config.json | hide_from_build_bar | 1×1 | 2 / — | 背景墙挂件：与地面铺设同格共存，不挡路。 ["wall_mounted"] |
| frost_freezer_1x1 · 凝霜冰柜 | data/blocks/signature/frost_freezer_1x1.json | deprecated、hide_from_build_bar、required_crew_onboard=cirno | 1×1 | 7 / 1 | 所在分舱进水 -25% · 泵效 -15%（需琪露诺在船，限 1 座） [{"scope":"compartment","target":"flood","stat_key":"leak_inflow_rate","op":"MULT","value":-0.25},{"scope":"compartment","target":"flood","stat_key":"pump_efficiency","op":"MULT","value":-0.15}] |
| marisa_broom_rack_1x1 · 八卦炉扫帚整备架 | data/blocks/signature/marisa_broom_rack_1x1.json | deprecated、hide_from_build_bar、required_crew_onboard=marisa | 1×1 | 14 / 1 | 所在分舱抢修时间 -0.5 秒（约 -17%）· 同舱移动 +10%。需魔理沙在船，每船限 1 座 [{"scope":"compartment","target":"hazard","stat_key":"repair_seconds","op":"ADD","value":-0.5},{"scope":"compartment","target":"crew","stat_key":"move_speed","op":"MULT","value":0.1}] |
| seawater_filter_1x1 · 魔改海水过滤器 | data/blocks_data.json | required_crew_onboard=nitori | 1×1 | 10 / 1 | 所在分舱跳闸阈值 +20%（需荷取在船，每船限 1 座） [{"scope":"compartment","target":"flood","stat_key":"power_trip_threshold_pct","op":"ADD","value":20.0}] |
| cirno_fumo_icemaker_2x4 · BAKA 制冷器（跨层 Fumo 制冷机组） | data/blocks/signature/cirno_fumo_icemaker_2x4.json | required_crew_onboard=cirno | 2×4 | 24 / 2 | 全船抽水效率 +15% · 所在分舱跳闸阈值 +15 个百分点（需琪露诺在船，每船限 1 座） [{"scope":"ship","target":"flood","stat_key":"pump_efficiency","op":"MULT","value":0.15},{"scope":"compartment","target":"flood","stat_key":"power_trip_threshold_pct","op":"ADD","value":15}] |

下列 PNG 均已实际解码。data/art_manifest.json 未显式登记的三项可由 entities/crew/crew_art_library.gd:11–12、70–104 扫描 blocks 域并以文件基名登记。仅核对静态资源，未验证引擎加载。

| 设施 | 键 | PNG | 像素 | .import | 登记 |
| --- | --- | --- | --- | --- | --- |
| crate_1x1 | crash_crate | assets/sprites/batch1/crash_crate.png | 128×128 | 有 | sprites 显式注册 |
| bulkhead_2x2 | bulkhead | assets/sprites/batch3/bulkhead.png | 256×256 | 有 | sprites 显式注册 |
| big_fat_fish_pot_1x1 | big_fat_fish_pot | assets/sprites/blocks/milestone/big_fat_fish_pot.png | 128×128 | 有 | 无显式键，域扫描 |
| wall_gear_1x1 | wall_gear | assets/sprites/batch3/wall_gear.png | 128×128 | 有 | sprites 显式注册 |
| frost_freezer_1x1 | frost_freezer | assets/sprites/blocks/utility/frost_freezer.png | 128×128 | 有 | 无显式键，域扫描 |
| marisa_broom_rack_1x1 | marisa_broom_rack_1x1 | assets/sprites/blocks/signature/marisa_broom_rack_1x1.png | 128×128 | 有 | sprites 显式注册 |
| seawater_filter_1x1 | seawater_filter | assets/sprites/blocks/milestone/seawater_filter.png | 128×128 | 有 | 无显式键，域扫描 |
| cirno_fumo_icemaker_2x4 | cirno_fumo_icemaker_2x4 | assets/sprites/blocks/signature/cirno_fumo_icemaker_2x4.png | 256×512 | 有 | sprites 显式注册 |

按完整 ID 扫描脚本。动态查表不会出现字面引用。通用入口见 scenes/build_controller.gd:175、215、231–234、2534–2539，旗标由菜单和落地判定读取。

| 设施 | 业务 .gd 直接引用 | 测试 .gd 直接引用 |
| --- | --- | --- |
| crate_1x1 | 未找到 | tests/test_baton21a2_stability_selfcheck.gd:244、tests/test_baton24b_weather_pack_selfcheck.gd:642,1051、tests/test_baton2_selfcheck.gd:96,110、tests/test_baton3_selfcheck.gd:408,411、tests/test_baton4_selfcheck.gd:7、tests/test_baton5_artwork_selfcheck.gd:1387、tests/test_baton6b_hull_econ_save_selfcheck.gd:461,546,589,609,643、tests/test_build_selfcheck.gd:52,89、tests/test_cabin_edges_selfcheck.gd:100,149、tests/test_core_selfcheck.gd:101,107、tests/test_m1_e2e_smoke.gd:82,104,186、tests/test_m2_step1_selfcheck.gd:364,366,593,597,598,652,661,739,829,844,997,1011,1106、tests/test_m2_step2_selfcheck.gd:605、tests/test_m2_step3_selfcheck.gd:594,653,795,834,949、tests/test_m3_art_selfcheck.gd:121、tests/test_m3_events_selfcheck.gd:800、tests/test_night_selfcheck.gd:70、tests/test_ux1_layout_selfcheck.gd:74、tests/test_v012_first_pass_selfcheck.gd:197,215,369、tests/test_v012_second_pass_selfcheck.gd:198、tests/test_v02_baton19_selfcheck.gd:310,316,483,532,562,787,1038,1059,1200,1229,1326、tests/test_v02_baton20_selfcheck.gd:965,1022 |
| bulkhead_2x2 | 未找到 | tests/test_baton2_selfcheck.gd:135、tests/test_baton3_selfcheck.gd:409,412、tests/test_build_selfcheck.gd:68、tests/test_core_selfcheck.gd:114、tests/test_m1_e2e_smoke.gd:104、tests/test_m2_step1_selfcheck.gd:665,1137、tests/test_m3_art_selfcheck.gd:1124,1150,1169,1185,1191,1195、tests/test_ux1_layout_selfcheck.gd:74、tests/test_v011_shared_cell_selfcheck.gd:234,289、tests/test_v012_night_crisis_selfcheck.gd:173,176、tests/test_v012_second_pass_selfcheck.gd:198、tests/test_v02_baton19_selfcheck.gd:983,1017 |
| big_fat_fish_pot_1x1 | 未找到 | tests/test_m3_domain_content_selfcheck.gd:160,272 |
| wall_gear_1x1 | 未找到 | tests/test_baton26b_fortress_workshop_selfcheck.gd:448、tests/test_m2_step1_selfcheck.gd:235,643,667,849,892,893,900、tests/test_m3_art_selfcheck.gd:1124,1150,1165,1181,1191,1195、tests/test_ux1_layout_selfcheck.gd:74、tests/test_v011_shared_cell_selfcheck.gd:317、tests/test_v012_second_pass_selfcheck.gd:198、tests/test_v02_baton19_selfcheck.gd:792,798,812 |
| frost_freezer_1x1 | 未找到 | tests/test_baton14_v011_hotfix_selfcheck.gd:4,99,104,146,148,150,151、tests/test_baton16_hull_surge_filter_selfcheck.gd:272,278、tests/test_baton2_selfcheck.gd:5、tests/test_m3_domain_content_selfcheck.gd:75,97,253,322,399、tests/test_v012_second_pass_selfcheck.gd:277,278、tests/test_v02_baton19_selfcheck.gd:680,684,686,689,710 |
| marisa_broom_rack_1x1 | 未找到 | tests/test_baton14_v011_hotfix_selfcheck.gd:129、tests/test_v012_second_pass_selfcheck.gd:278 |
| seawater_filter_1x1 | 未找到 | tests/test_baton16_hull_surge_filter_selfcheck.gd:263,268,269,270、tests/test_ux1_layout_selfcheck.gd:120 |
| cirno_fumo_icemaker_2x4 | 未找到 | tests/test_baton14_v011_hotfix_selfcheck.gd:3,5,100,105,127,177,178,180、tests/test_baton21a2_stability_selfcheck.gd:421,423,1241,1246、tests/test_baton2_selfcheck.gd:6、tests/test_baton7a_crew_sig_merge_selfcheck.gd:123,417,423,424、tests/test_baton7b_events_merge_selfcheck.gd:77、tests/test_final_hull_art_selfcheck.gd:115、tests/test_v011_rc1_selfcheck.gd:543,1057、tests/test_v011_shared_cell_selfcheck.gd:361,405,663、tests/test_v012_night_crisis_selfcheck.gd:297,343,502,504、tests/test_v02_baton19_selfcheck.gd:453,681,720,726,778,1245,1248,1261,1764 |

### 2.2　琪露诺能否恢复双路线

两张卡均为 exclusive_group="ice_core_specialty"、exclusive_lock_mode="permanent_run"，需 cirno 在船且各限 1 座。data/crew_evolutions/cirno.json:6–13 的主键为冰柜，备选为制冷器，二者共用“霜融水暖”。低价路线只占 1 格，保留分舱泵效惩罚。高价路线跨两层，提供全船泵效与分舱跳闸阈值。角色词条从 −25% 改为 +5% 与家具被动分开结算，不可把进化描述当成冰柜自身免罚。

core/crew_forms.gd:39–53、61–62 合并主备并过滤旧卡，任一有效设施存在即可。core/crew_system.gd:1024–1029 依据 hide_from_build_bar 判旧。scenes/build_controller.gd:701–702、1539–1541、2534–2535 查锁、写锁。core/grid_model.gd:635–644 对隐藏的锁持有者放行。取消隐藏会同时恢复进化资格和互斥效力。仅去 deprecated 不足以复活。

建议保留一套进化、两套建造成本，并明确提示首次落地锁定本局。scenes/m2_sandbox.gd:2497、2525、2549 会保存和读回旧锁。解除隐藏前需决定旧局有冰柜实体、只余锁、两者并存时如何兼容。尤其仅余锁时，可能锁死跨层路线又无法进化。先确定旧局迁移规则，再修改可见性。

静态扫描 82 份 test_*.gd。直接冲突 4 份，另列动态分支与回归观察点。冰柜 JSON 当前 SHA256 为 `3e79370dc482bf7dc65fe989c2fd872169d5c3c857fded1a15b46415001411d9`，测试中该哈希引用为 未找到。

| tests/ 下文件 | 行 | 影响 |
| --- | --- | --- |
| test_baton2_selfcheck.gd | 199、204、207–208、211、220 | 直接冲突。隐藏、无按钮、旧锁豁免、进化不可用、撤销和重载后放行。227–232 反向互斥应保留。 |
| test_baton14_v011_hotfix_selfcheck.gd | 102、104、109–120、121–127、146–153 | 直接冲突。全员单可见专武、琪露诺唯一制冷器、模拟旧档不锁不进化。 |
| test_v012_second_pass_selfcheck.gd | 203、225、277–279 | 前两处按可见性重算列表，后面明确排除冰柜，直接冲突。 |
| test_v02_baton19_selfcheck.gd | 680–690、709–712、714–729 | 682 明断隐藏。旧卡搬移后同局再建制冷器会被永久锁拦截，723 及后续换锁场景需拆局。 |
| test_wave2_content_merge_selfcheck.gd | 429–449、462–472 | 分支改变。冰柜从旧图检查进入按钮、招募弹窗、128 倍尺寸及建拆检查。每轮清锁，不能直接判失败。 |
| test_m3_domain_content_selfcheck.gd | 75、97–105、252–255、322–323、397–399 | 回归冰柜渲染、分舱减益、缺员禁造与光环，未断言隐藏。 |
| test_v011_rc1_selfcheck.gd | 541–544 | 提示应继续包含制冷器，复核双路线呈现。 |
| test_baton16_hull_surge_filter_selfcheck.gd | 278 | 招募事件不得出现旧 ID，纯改设施不冲突，若改招募说明一并看。 |

### 2.3　算力锅的真实入口

`data/events/salvage/special_meme.json` 第 155–305 行，保留对象原文。

```json
		{
			"id": "salvage_big_fat_fish",
			"pool": "salvage",
			"priority": 0,
			"weight": 2,
			"unique_per_run": true,
			"cooldown_days": 0,
			"title": "【极稀有奇遇】天降蓝色大肥鱼！",
			"body": "渔网沉得像挂住了整座礁石——拖上来一看，竟是一只头顶巨大旧铁盆、摇着蓝白鲸尾的圆滚滚神秘妖怪娘！她抱着空碗眼泪汪汪地扯住船长袖口：\n“主人给口白饭吃吧，只要饭管够，我可是全海最强的开源机制怪，绝不偷偷摸鱼把活外包给杭州老乡……大概！”",
			"illustration_key": "evt_special_big_fat_fish",
			"speaker_card_id": "",
			"conditions": [
				{
					"type": "min_day",
					"params": {
						"day": 3
					}
				}
			],
			"options": [
				{
					"id": "feed_white_rice",
					"label": "管够白米饭！让她写套防洪插件",
					"effect_hint": "[需废料 >= 10] 废料 -10 · 奉纳玉 +2 · 5天泵效+35%/修补-0.5s · 解锁算力锅蓝图",
					"conditions": [
						{
							"type": "min_scrap",
							"params": {
								"amount": 10
							}
						}
					],
					"hide_if_locked": false,
					"effects": [
						{
							"type": "add_scrap",
							"params": {
								"amount": -10
							}
						},
						{
							"type": "add_spirit_jade",
							"params": {
								"amount": 2
							}
						},
						{
							"type": "add_temp_modifier",
							"params": {
								"target": "flood",
								"stat_key": "pump_efficiency",
								"op": "MULT",
								"value": 0.35,
								"duration_days": 5
							}
						},
						{
							"type": "add_temp_modifier",
							"params": {
								"target": "hazard",
								"stat_key": "repair_seconds",
								"op": "ADD",
								"value": -0.5,
								"duration_days": 5
							}
						},
						{
							"type": "set_flag",
							"params": {
								"flag": "unlocked_big_fat_fish_pot",
								"value": true
							}
						},
						{
							"type": "emit_toast",
							"params": {
								"message": "开源机制怪发力！解锁限定蓝图「大肥鱼的铁盆算力锅」"
							}
						}
					]
				},
				{
					"id": "borrow_iron_basin",
					"label": "白饭太贵养不起，铁盆借我舀水！",
					"effect_hint": "5天跳闸阈值+25% / 进水速率-30% · 船体 +3",
					"conditions": [],
					"hide_if_locked": false,
					"effects": [
						{
							"type": "add_temp_modifier",
							"params": {
								"target": "flood",
								"stat_key": "power_trip_threshold_pct",
								"op": "ADD",
								"value": 25.0,
								"duration_days": 5
							}
						},
						{
							"type": "add_temp_modifier",
							"params": {
								"target": "flood",
								"stat_key": "leak_inflow_rate",
								"op": "MULT",
								"value": -0.30,
								"duration_days": 5
							}
						},
						{
							"type": "modify_hull",
							"params": {
								"delta": 3
							}
						},
						{
							"type": "emit_toast",
							"params": {
								"message": "借来神奇大铁盆：5 天进入超级防洪态！"
							}
						}
					]
				},
				{
					"id": "outsource_to_fellow",
					"label": "默许她叫“杭州老乡”代工平息鱼灾",
					"effect_hint": "废料 +45 · 奉纳玉 +2",
					"conditions": [],
					"hide_if_locked": false,
					"effects": [
						{
							"type": "add_scrap",
							"params": {
								"amount": 45
							}
						},
						{
							"type": "add_spirit_jade",
							"params": {
								"amount": 2
							}
						},
						{
							"type": "emit_toast",
							"params": {
								"message": "鱼灾平息，收获惊人代工红利！"
							}
						}
					]
				}
			]
		}
```

scenes/m2_sandbox.gd:1646–1651、1842–1851 进入主动打捞。core/event_system.gd:390–402、823–831、869–907 过滤唯一、冷却、条件及当天派遣保护，取最高 priority，再按 max(weight,1) 加权。day_start 的 358 张走独立入口（353–375），抽到此卡概率恒为 0。派遣安全筛选也排除 unique_per_run 卡（core/event_system.gd:1667–1673）。打捞共 86 张，其中 3 张优先级 5，其余 83 张优先级 0。不能拿 2 除以全池张数。

单次概率为卡仍合格且处在最高档时的 2 / 该档总权重，否则为 0。下表按首次进入打捞池、无历史排除、单一海况计算。基准为 reimu 单人在船，六人组取 tests/test_baton29c_sea_encounters_and_fonts_selfcheck.gd:205–215。最后一列只试算将权重改到 10，分母随之增加 8。

| 天 | 人数 | 海况 | 合格卡 | 最高档卡 | 权重比 | 当前单抽 | 建议权重试算 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2 | 1 | 常规暗涌 | 59 | 59 | 0/996 | 0.0000% | 0% |
| 3 | 1 | 常规暗涌 | 63 | 63 | 2/1073 | 0.1864% | 0.9251% |
| 6 | 1 | 常规暗涌 | 66 | 66 | 2/1148 | 0.1742% | 0.8651% |
| 6 | 1 | 巨浪袭舷 | 70 | 1 | 0/25 | 0.0000% | 0% |
| 6 | 1 | 雷暴过载 | 72 | 1 | 0/25 | 0.0000% | 0% |
| 6 | 1 | 暗礁刮底 | 70 | 1 | 0/25 | 0.0000% | 0% |
| 6 | 1 | 浓雾迷航 | 67 | 67 | 2/1176 | 0.1701% | 0.8446% |
| 6 | 1 | 涡流齐袭 | 70 | 1 | 0/25 | 0.0000% | 0% |
| 6 | 1 | 寒潮冻舱 | 67 | 67 | 2/1176 | 0.1701% | 0.8446% |
| 6 | 1 | 浮木缠藻 | 67 | 67 | 2/1176 | 0.1701% | 0.8446% |
| 6 | 1 | 鬼火灵潮 | 67 | 67 | 2/1176 | 0.1701% | 0.8446% |
| 8 | 6 | 常规暗涌 | 55 | 55 | 2/1013 | 0.1974% | 0.9794% |

三张压档卡为 salvage_insulated_crate（periodic_power_surge）、salvage_crest_wreck（periodic_hazard_burst）、salvage_reef_crate（hazard_target_bias）。它们冷却或被排除时重算。正常档约千分之二，曝光很低。建议先只提权重并保留唯一性与第 3 天门槛，避免提 priority 挤掉其他卡。抽到后还需至少 10 废料并选择 feed_white_rice，才会写入旗标。建造另付 8 废料、1 玉。无玩家行为数据，整局解锁率待核实。

### 2.4　旗标差集

按旗标名去重，set_flag 写 86 次 / 44 名，读 51 次 / 44 名（含设施）。只写 0 名，只读 0 名。差集为 —。unlocked_seawater_filter 由 salvage_seawater_filter 两条选项写入，salvage_red_tub 的 shout_filter_back 使用 flag_is 读取（data/events/salvage/special_meme.json:76、121、374）。seawater_filter_1x1 的 required_flag 为空，勿误加第二道门。

| 旗标 | 写入卡 / 选项 | 读取卡或设施 |
| --- | --- | --- |
| declined_alice | milestone_recruit_alice/decline_alice set_flag | milestone_recruit_alice flag_not_set |
| declined_chen | milestone_recruit_chen/decline_chen set_flag | milestone_recruit_chen flag_not_set |
| declined_cirno | milestone_recruit_cirno/decline_cirno set_flag | milestone_recruit_cirno flag_not_set |
| declined_daiyousei | milestone_recruit_daiyousei/decline_daiyousei set_flag | milestone_recruit_daiyousei flag_not_set |
| declined_eternity_larva | milestone_recruit_eternity_larva/decline_eternity_larva set_flag | milestone_recruit_eternity_larva flag_not_set |
| declined_flandre | milestone_recruit_flandre/decline_flandre set_flag | milestone_recruit_flandre flag_not_set |
| declined_koakuma | milestone_recruit_koakuma/decline_koakuma set_flag | milestone_recruit_koakuma flag_not_set |
| declined_koishi | milestone_recruit_koishi/decline_koishi set_flag | milestone_recruit_koishi flag_not_set |
| declined_letty_whiterock | milestone_recruit_letty_whiterock/decline_letty_whiterock set_flag | milestone_recruit_letty_whiterock flag_not_set |
| declined_lily_white | milestone_recruit_lily_white/decline_lily_white set_flag | milestone_recruit_lily_white flag_not_set |
| declined_luna_child | milestone_recruit_luna_child/decline_luna_child set_flag | milestone_recruit_luna_child flag_not_set |
| declined_lunasa_prismriver | milestone_recruit_lunasa_prismriver/decline_lunasa_prismriver set_flag | milestone_recruit_lunasa_prismriver flag_not_set |
| declined_lyrica_prismriver | milestone_recruit_lyrica_prismriver/decline_lyrica_prismriver set_flag | milestone_recruit_lyrica_prismriver flag_not_set |
| declined_marisa | milestone_recruit_marisa/decline_marisa set_flag | milestone_recruit_marisa flag_not_set |
| declined_meiling | milestone_recruit_meiling/decline_meiling set_flag | milestone_recruit_meiling flag_not_set |
| declined_merlin_prismriver | milestone_recruit_merlin_prismriver/decline_merlin_prismriver set_flag | milestone_recruit_merlin_prismriver flag_not_set |
| declined_murasa | milestone_recruit_murasa/decline_murasa set_flag | milestone_recruit_murasa flag_not_set |
| declined_mystia | milestone_recruit_mystia/decline_mystia set_flag | milestone_recruit_mystia flag_not_set |
| declined_nitori | milestone_recruit_nitori/decline_nitori set_flag | milestone_recruit_nitori flag_not_set |
| declined_orin | milestone_recruit_orin/decline_orin set_flag | milestone_recruit_orin flag_not_set |
| declined_patchouli | milestone_recruit_patchouli/decline_patchouli set_flag | milestone_recruit_patchouli flag_not_set |
| declined_reimu | milestone_recruit_reimu/decline_reimu set_flag | milestone_recruit_reimu flag_not_set |
| declined_reisen | milestone_recruit_reisen/decline_reisen set_flag | milestone_recruit_reisen flag_not_set |
| declined_remilia | milestone_recruit_remilia/decline_remilia set_flag | milestone_recruit_remilia flag_not_set |
| declined_rumia | milestone_recruit_rumia/decline_rumia set_flag | milestone_recruit_rumia flag_not_set |
| declined_sakuya | milestone_recruit_sakuya/decline_sakuya set_flag | milestone_recruit_sakuya flag_not_set |
| declined_sanae | milestone_recruit_sanae/decline_sanae set_flag | milestone_recruit_sanae flag_not_set |
| declined_satori | milestone_recruit_satori/decline_satori set_flag | milestone_recruit_satori flag_not_set |
| declined_seija | milestone_recruit_seija/decline_seija set_flag | milestone_recruit_seija flag_not_set |
| declined_star_sapphire | milestone_recruit_star_sapphire/decline_star_sapphire set_flag | milestone_recruit_star_sapphire flag_not_set |
| declined_sunny_milk | milestone_recruit_sunny_milk/decline_sunny_milk set_flag | milestone_recruit_sunny_milk flag_not_set |
| declined_tewi | milestone_recruit_tewi/decline_tewi set_flag | milestone_recruit_tewi flag_not_set |
| declined_utsuho | milestone_recruit_utsuho/decline_utsuho set_flag | milestone_recruit_utsuho flag_not_set |
| declined_wriggle | milestone_recruit_wriggle/decline_wriggle set_flag | milestone_recruit_wriggle flag_not_set |
| declined_youmu | milestone_recruit_youmu/decline_youmu set_flag | milestone_recruit_youmu flag_not_set |
| easter_scarlet_komeiji_banquet_seen | easter_quartet_banquet_a/feast_to_the_full set_flag、easter_quartet_banquet_a/toast_two_families set_flag、easter_quartet_banquet_a/collect_the_leftovers set_flag、easter_quartet_banquet_b/let_the_sisters_roam set_flag、easter_quartet_banquet_b/join_the_toast_alliance set_flag、easter_quartet_banquet_b/grab_the_red_boards set_flag | easter_quartet_banquet_a flag_not_set、easter_quartet_banquet_b flag_not_set |
| goodapple_seen | daily_solo_marisa_goodapple/marisa_swallows_the_apple set_flag、daily_solo_marisa_goodapple/collect_the_film_strips set_flag、daily_solo_marisa_goodapple/light_the_lantern set_flag、daily_solo_marisa_goodapple/put_the_white_mobs_to_work set_flag、daily_solo_marisa_goodapple_b/marisa_swallows_the_apple set_flag、daily_solo_marisa_goodapple_b/collect_the_film_strips set_flag、daily_solo_marisa_goodapple_b/light_the_lantern set_flag、daily_solo_marisa_goodapple_b/put_the_white_mobs_to_work set_flag | daily_solo_marisa_goodapple flag_not_set、daily_solo_marisa_goodapple_b flag_not_set |
| koishiseija_upsidedown_tea_seen | daily_pair_koishiseija_upsidedown_tea/use_the_reverse_gravity set_flag、daily_pair_koishiseija_upsidedown_tea/pick_up_the_coins set_flag、daily_pair_koishiseija_upsidedown_tea/right_the_table set_flag、daily_pair_koishiseija_upsidedown_tea_b/salvage_the_upside_down_cache set_flag、daily_pair_koishiseija_upsidedown_tea_b/drink_tea_upside_down set_flag、daily_pair_koishiseija_upsidedown_tea_b/flip_the_table_too set_flag | daily_pair_koishiseija_upsidedown_tea flag_not_set、daily_pair_koishiseija_upsidedown_tea_b flag_not_set |
| komeiji_sunset_tea_seen | daily_group_komeiji_sunset_tea/pretend_not_to_see set_flag、daily_group_komeiji_sunset_tea/orin_brings_a_plate_of_cakes set_flag、daily_group_komeiji_sunset_tea/utsuho_moves_the_table_outside set_flag、daily_group_komeiji_sunset_tea/put_the_cup_back set_flag、daily_group_komeiji_sunset_tea_b/pretend_not_to_see set_flag、daily_group_komeiji_sunset_tea_b/orin_brings_a_plate_of_cakes set_flag、daily_group_komeiji_sunset_tea_b/utsuho_moves_the_table_outside set_flag、daily_group_komeiji_sunset_tea_b/put_the_cup_back set_flag | daily_group_komeiji_sunset_tea flag_not_set、daily_group_komeiji_sunset_tea_b flag_not_set |
| remiliakoishi_teacake_seen | daily_pair_remiliakoishi_teacake/add_a_plate_of_cheap_biscuits set_flag、daily_pair_remiliakoishi_teacake/hint_remilia_to_look_under_parasol set_flag、daily_pair_remiliakoishi_teacake/pocket_the_silver_tea_tray set_flag、daily_pair_remiliakoishi_teacake_b/add_a_plate_of_cheap_biscuits set_flag、daily_pair_remiliakoishi_teacake_b/hint_remilia_to_look_under_parasol set_flag、daily_pair_remiliakoishi_teacake_b/pocket_the_silver_tea_tray set_flag | daily_pair_remiliakoishi_teacake flag_not_set、daily_pair_remiliakoishi_teacake_b flag_not_set |
| satoriflandre_blocks_seen | daily_pair_satoriflandre_blocks/sacrifice_spare_blocks_as_toys set_flag、daily_pair_satoriflandre_blocks/tell_a_chireiden_pun set_flag、daily_pair_satoriflandre_blocks/let_flandre_crush_floating_trash set_flag、daily_pair_satoriflandre_blocks_b/sacrifice_spare_blocks_as_toys set_flag、daily_pair_satoriflandre_blocks_b/tell_a_chireiden_pun set_flag、daily_pair_satoriflandre_blocks_b/let_flandre_crush_floating_trash set_flag | daily_pair_satoriflandre_blocks flag_not_set、daily_pair_satoriflandre_blocks_b flag_not_set |
| scarlet_nightpatrol_seen | daily_group_scarlet_nightpatrol/let_sakuya_light_the_way set_flag、daily_group_scarlet_nightpatrol/raise_alarm_and_furl_sails set_flag、daily_group_scarlet_nightpatrol/remilia_grabs_flandre_collar set_flag、daily_group_scarlet_nightpatrol/watch_the_waves_with_flandre set_flag、daily_group_scarlet_nightpatrol_b/let_sakuya_light_the_way set_flag、daily_group_scarlet_nightpatrol_b/raise_alarm_and_furl_sails set_flag、daily_group_scarlet_nightpatrol_b/remilia_grabs_flandre_collar set_flag、daily_group_scarlet_nightpatrol_b/watch_the_waves_with_flandre set_flag | daily_group_scarlet_nightpatrol flag_not_set、daily_group_scarlet_nightpatrol_b flag_not_set |
| unlocked_big_fat_fish_pot | salvage_big_fat_fish/feed_white_rice set_flag | big_fat_fish_pot_1x1 required_flag |
| unlocked_seawater_filter | salvage_seawater_filter/unlock_blueprint set_flag、salvage_seawater_filter/kappa_ultimate_mod set_flag | salvage_red_tub/shout_filter_back flag_is |

## 三　主仓与暂存区交叉核账

暂存根为 `E:\TouhouArk_ArtStaging`，下文暂存路径均相对该根。递归枚举 2458 个文件。对两侧路径、JSON、说明、脚本、导入描述等文本查油库里、馒馒、馒头、慢慢来、繁体、ゆっくり、yukkuri、manman、mantou 等，另查压缩目录及其中 JSON、XML、说明，合计命中 35 个路径或文本行。图片按文件和像素比对，不对画面做文字识别，发布二进制内部待核实。

### 3.1　馒馒来的身份链

主仓已落盘，实际题名为《自机组的馒馒来》。暂存 wave2_pool/_pending_images/touhou_meme_events/touhou_meme_events_index.md:19 明写“油库里（馒馒来）”，wave2_pool/WAVE2_CATALOG.md:1376 对应到 daily_group_manman_drift。主仓 data/art_manifest.json:445 映射 evt_group_manman_drift。未找到题为《油库里的馒馒来》的独立卡或名作图鉴项，无需重复合入。

| 位置 | 文件 | 解码 / JSON | SHA256 |
| --- | --- | --- | --- |
| 主仓 | data/events/day_start/crew_daily/daily_group_manman_drift.json | 自机组的馒馒来 · day_start · 4 选项 · 字段齐 | 6cbbd0390c8961cd374c4b50dbf680ac59c01b16f58c7bef31b008fdaed104ca |
| 主仓 | assets/sprites/events/evt_group_manman_drift.png | 800×450 | 5f8cff83a4f08ba328cb4593bbbcffaf5dea44ddd6bc1067f2ade2e4abedba0e |
| 暂存 | wave2_pool/_pending_images/touhou_meme_events/meme_yukkuri_cast_tub.png | 800×450 | afcbefb4f1311d0091664e61aadc556457abe89b41df813d1a0f67674e50b0e0 |
| 暂存 | wave2_pool/assets/sprites/events/evt_group_manman_drift.png | 800×450 | 5f8cff83a4f08ba328cb4593bbbcffaf5dea44ddd6bc1067f2ade2e4abedba0e |
| 暂存 | wave2_pool/data/events/day_start/crew_daily/daily_group_manman_drift.json | 自机组的馒馒来 · day_start · 4 选项 · 字段齐 | 222be8702ebf967f76e5290558026f405e75af3232b7cde8f45b86df4f5ae6c6 |
| 暂存 | _archive/raw_originals/evt_group_manman_drift_user_master_20261218.png | 1670×942 | 12c387bb8234950f374c150f7463acaaf0d4cfbc575efa840e790b718952e785 |

主仓与 wave2_pool 成品图同哈希。卡 JSON 同名异哈希，以主仓为准。卡级条件 [{"type":"min_day","params":{"day":3}}]，priority=15、weight=2、unique_per_run=true、cooldown_days=0，不要求特定角色。按 core/event_pool_balancer.gd:17–35 归通用侧。该卡另有“灵玉 +2”和“废料 +12”两项需看文案与投放。

### 3.2　优先回收清单

扫描 348 份暂存 JSON，按含 pool、id、options 的事件对象识别到 241 个事件文件。即使文件同名也逐卡比 ID。下列 5 张在主仓均未找到同 ID、同题或同插图键的事件。字段齐仅指关键字段可读、每项有 ID、标签、效果提示与效果，未跑引擎校验。

| 暂存文件 | 卡 ID | 标题及结构 | 条件 | illustration_key | 匹配成品 |
| --- | --- | --- | --- | --- | --- |
| wave2_pool/_pending_images/cards/weather_abyss_phantom_compass.json | weather_abyss_phantom_compass | 暗流里的黄铜古罗盘 · salvage · 3 选项 · 字段齐 | [{"type":"forecast_has_chip","params":{"chip_type":"hazard_target_bias"}},{"type":"min_day","params":{"day":6}}] | evt_weather_abyss_phantom_compass | wave2_pool/_pending_images/png/evt_weather_abyss_phantom_compass.png |
| wave2_pool/_pending_images/milestone/milestone_day12_sunken_torii.json | milestone_day12_sunken_torii | 半沉的朱红大鸟居 · milestone · 3 选项 · 字段齐 | [{"type":"min_day","params":{"day":12}}] | evt_milestone_day12_sunken_torii | 未找到同键图 |
| wave2_pool/_pending_images/milestone/milestone_day16_clockwork_maelstrom.json | milestone_day16_clockwork_maelstrom | 咬合旋转的水下齿轮漩涡 · milestone · 3 选项 · 字段齐 | [{"type":"min_day","params":{"day":16}}] | evt_milestone_day16_clockwork_maelstrom | 未找到同键图 |
| wave2_pool/_pending_images/milestone/milestone_day20_blood_moon_tide.json | milestone_day20_blood_moon_tide | 红月大潮 · milestone · 3 选项 · 字段齐 | [{"type":"min_day","params":{"day":20}}] | evt_milestone_day20_blood_moon_tide | 未找到同键图 |
| wave2_pool/_pending_images/milestone/milestone_day25_gensokyo_dawn.json | milestone_day25_gensokyo_dawn | 第二十五日的破晓 · milestone · 3 选项 · 字段齐 | [{"type":"min_day","params":{"day":25}}] | evt_milestone_day25_gensokyo_dawn | 未找到同键图 |

暂存 HANDOFF.md:2277、2308–2313、2599 与 wave2_pool/WAVE2_CATALOG.md:514 可解释搁置原因。古罗盘因盘面可读字母待重出，另外四张当时未生成插图，提示仍在 wave2_pool/_pending_images/IMAGE_PROMPTS_3B_m4.md。建议先验罗盘文字与触发档位，里程碑先定航程与里程碑触发规则再补图。打捞卡 salvage_ghost_torii_deep_sea 虽也写鸟居，不能据此销掉第 12 天里程碑。

回收前还有两处平衡风险。古罗盘为 priority=0、冷却 3 天、非本局唯一，所需 hazard_target_bias 与优先级 5 的 salvage_reef_crate 重合，首次命中该海况时会被压档。四张里程碑均为 priority=100、本局唯一、仅设最早天数。第 20 天有“奉纳玉 +4”选项，第 25 天有“奉纳玉 +5 · 废料 +12”选项，均超过现库选项净玉上限 +3。不要将暂存方案直接计入现库投放。

| 古罗盘图 · 同一主题不重复计 | 尺寸 | SHA256 |
| --- | --- | --- |
| wave2_pool/_pending_images/png/evt_weather_abyss_phantom_compass.png | 800×450 | 731486344399f779d86db9ae5511715d8fb8788645c4fcf08e548cda42e3ee85 |
| _archive/raw_originals/evt_weather_abyss_phantom_compass_src.png | 2720×1536 | 4de90594ddd6de0940b4ab1a611969a9aca292867c9d5df40d6c542d94c5925d |

### 3.3　梗图差分与各目录余量

另有一张可供作者挑选的齿轮差分。逐图对照可见 fog_machinery_run 是睁眼奔跑版，主仓采用 steam_gears 的眯眼版并压暗左下。两者构图相同，未发现单独事件。下表按同题归组，右半幅像素差只辅助辨认，不声称文件相同。

| wave2_pool/_pending_images/touhou_meme_events/（800×450） | 主仓对照 | 事件 | 右半幅 RGB 平均绝对差 | 判断 |
| --- | --- | --- | --- | --- |
| meme_cirno_storm_deck.png | evt_daily_solo_cirno_arithmetic.png | daily_solo_cirno_arithmetic | 5.70 | 已有同题 |
| meme_marisa_cyber_apple_dream.png | evt_daily_solo_marisa_goodapple_b.png | daily_solo_marisa_goodapple_b | 5.43 | 已有同题 |
| meme_marisa_fog_machinery_run.png | evt_daily_solo_marisa_rare_event.png | daily_solo_marisa_rare_event | 52.83 | 另版，待选 |
| meme_marisa_neon_fluff_dance.png | evt_daily_solo_marisa_goodapple.png | daily_solo_marisa_goodapple | 4.98 | 已有同题 |
| meme_marisa_steam_gears.png | evt_daily_solo_marisa_rare_event.png | daily_solo_marisa_rare_event | 6.09 | 已有同题 |
| meme_yukkuri_cast_tub.png | evt_group_manman_drift.png | daily_group_manman_drift | 6.85 | 已有同题 |

对主仓 data/、assets/ 与暂存 PNG、WebP、JPG、JPEG、JSON 比 SHA256、文件名（忽略大小写），再剔除暂存同哈希副本。图片按比例差小于 0.04、缩至 32×18 的 RGB 平均绝对差小于 5 标为主仓近图，暂存内小于 2 标为近图。近图仅作筛选，非哈希证据。新增事件插图下 332 张近图全部同文件主名且分别对应 332 张主仓事件图，最大差 0.618，按转码同源处理。

| 事件与设施目录 | 文件 | 同 SHA | 仅同名 | 同卡 ID | 近图 | 暂存重复或近图 | 余项¹ | 代表文件 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| baton23b_vip_visitors/events | 15 | 15 | 0 | 0 | 0 | 0 | 0 | evt_visit_byakuren1.png |
| final_sprites/blocks/milestone | 4 | 1 | 3 | 0 | 0 | 0 | 0 | big_fat_fish_pot.png |
| final_sprites/blocks/signature | 12 | 11 | 1 | 0 | 0 | 0 | 0 | flandre_crystal_cabinet_2x2.png |
| final_sprites/blocks/utility | 2 | 0 | 2 | 0 | 0 | 0 | 0 | emergency_capacitor.png |
| final_sprites/events/generic | 6 | 6 | 0 | 0 | 0 | 0 | 0 | evt_bg_deck_dawn.png |
| final_sprites/events/special | 38 | 34 | 4 | 0 | 0 | 0 | 0 | evt_crew_cirno_arrival.png |
| final_sprites/events/weather | 3 | 3 | 0 | 0 | 0 | 0 | 0 | evt_weather_reef_mist.png |
| staged_data/events/day_start | 1 | 0 | 1 | 0 | 0 | 0 | 0 | sea_phenomena.json |
| staged_data/events/day_start/crew_daily | 11 | 2 | 9 | 0 | 0 | 0 | 0 | daily_cirno_ice_seal.json |
| staged_data/events/milestone | 1 | 1 | 0 | 0 | 0 | 0 | 0 | voyage_mid_late.json |
| staged_data/events/milestone/crew_unlock | 8 | 6 | 2 | 0 | 0 | 0 | 0 | flandre.json |
| staged_data/events/salvage | 15 | 0 | 15 | 0 | 0 | 0 | 0 | expedition_pack.json |
| staged_data/pending_m3_3d/blocks/signature | 11 | 0 | 11 | 0 | 0 | 0 | 0 | flandre_crystal_cabinet_2x2.json |
| wave2_pool/_backup_before_5_0b_main/assets/sprites/events | 1 | 0 | 1 | 0 | 0 | 0 | 0 | evt_crew_reimu_arrival.png |
| wave2_pool/_backup_before_5_0b_main/assets/sprites/events/special | 2 | 0 | 2 | 0 | 0 | 0 | 0 | evt_daily_satori_deck.png |
| wave2_pool/_merge_ready/cards/day_start/crew_daily | 12 | 2 | 10 | 0 | 0 | 0 | 0 | daily_flandre_prism_lamp.json |
| wave2_pool/_merge_ready/cards/salvage | 13 | 1 | 12 | 0 | 0 | 0 | 0 | salvage_ad_gacha_pump_raft.json |
| wave2_pool/_merge_ready/events | 25 | 25 | 0 | 0 | 0 | 0 | 0 | evt_daily_cirnomurasa_iceanchor.png |
| wave2_pool/_pending_images/cards | 1 | 0 | 0 | 0 | 0 | 0 | 1 | weather_abyss_phantom_compass.json |
| wave2_pool/_pending_images/milestone | 4 | 0 | 0 | 0 | 0 | 0 | 4 | milestone_day12_sunken_torii.json |
| wave2_pool/_pending_images/png | 1 | 0 | 0 | 0 | 0 | 0 | 1 | evt_weather_abyss_phantom_compass.png |
| wave2_pool/_pending_images/touhou_meme_events | 6 | 0 | 0 | 0 | 1 | 0 | 5 | meme_marisa_cyber_apple_dream.png |
| wave2_pool/assets/sprites/blocks/general | 6 | 6 | 0 | 0 | 0 | 0 | 0 | gap_portal_1x1.png |
| wave2_pool/assets/sprites/blocks/milestone | 3 | 3 | 0 | 0 | 0 | 0 | 0 | big_fat_fish_pot.png |
| wave2_pool/assets/sprites/blocks/signature | 25 | 25 | 0 | 0 | 0 | 0 | 0 | alice_doll_rack_1x2.png |
| wave2_pool/assets/sprites/blocks/utility | 2 | 2 | 0 | 0 | 0 | 0 | 0 | emergency_capacitor.png |
| wave2_pool/assets/sprites/events | 169 | 169 | 0 | 0 | 0 | 0 | 0 | evt_crew_alice_arrival.png |
| wave2_pool/data/blocks/signature | 25 | 16 | 9 | 0 | 0 | 0 | 0 | alice_doll_rack_1x2.json |
| wave2_pool/data/events/day_start | 3 | 0 | 3 | 0 | 0 | 0 | 0 | easter_quartet_banquet_a.json |
| wave2_pool/data/events/day_start/crew_daily | 99 | 3 | 96 | 0 | 0 | 0 | 0 | daily_flandre_prism_lamp.json |
| wave2_pool/data/events/milestone/crew_unlock | 21 | 10 | 0 | 11 | 0 | 0 | 0 | milestone_recruit_alice.json |
| wave2_pool/data/events/salvage | 16 | 3 | 13 | 0 | 0 | 0 | 0 | salvage_ad_filter_upgrade.json |
| wave2_pool/data/events/salvage/crew_encounters | 30 | 5 | 25 | 0 | 0 | 0 | 0 | enc_cirno_ice_delivery.json |
| 新增事件插图/v0.2.0新增/TouhouArk_夜间双人事件_第01批 | 9 | 9 | 0 | 0 | 0 | 0 | 0 | evt_duo_alice_murasa_puppet_mutiny.png |
| 新增事件插图/v0.2.0新增/TouhouArk_夜间双人事件_第02批 | 8 | 8 | 0 | 0 | 0 | 0 | 0 | evt_duo_alice_cirno_ice_dolls.png |
| 新增事件插图/v0.2.0新增/TouhouArk_夜间双人事件_第03批 | 8 | 8 | 0 | 0 | 0 | 0 | 0 | evt_duo_cirno_reisen_frozen_moon.png |
| 新增事件插图/v0.2.0新增/TouhouArk_夜间双人事件_第04批 | 9 | 8 | 1 | 0 | 0 | 0 | 0 | evt_duo_alice_koakuma_puppet_reader.png |
| 新增事件插图/v0.2.0新增/TouhouArk_夜间双人事件_第05批 | 8 | 8 | 0 | 0 | 0 | 0 | 0 | evt_duo_alice_sakuya_puppet_clock.png |
| 新增事件插图/v0.2.0新增/TouhouArk_夜间双人事件_第06批 | 9 | 8 | 1 | 0 | 0 | 0 | 0 | evt_duo_alice_tewi_puppet_rabbit_hunt.png |
| 新增事件插图/v0.2.0新增/TouhouArk_夜间双人事件_第07批_8张 | 7 | 6 | 1 | 0 | 0 | 0 | 0 | evt_duo_marisa_remilia_scarlet_telescope.png |
| 新增事件插图/v0.2.0新增/TouhouArk_怪诞双人事件_第一批 | 11 | 11 | 0 | 0 | 0 | 0 | 0 | evt_duo_alice_utsuho_sun_stage.png |
| 新增事件插图/v0.2.0新增/TouhouArk_怪诞双人事件_第二批 | 11 | 11 | 0 | 0 | 0 | 0 | 0 | evt_duo_alice_remilia_puppet_queen.png |
| 新增事件插图/v0.5.0/只有老角色13张事件插图返修_20261226 | 9 | 3 | 0 | 0 | 6 | 0 | 0 | evt_duo_alice_flandre_crystal_sewing.png |
| 新增事件插图/v0.5.0/只有老角色13张事件插图返修_20261226/TouhouArk_早苗御币四张最终返修 | 4 | 0 | 0 | 0 | 4 | 0 | 0 | evt_duo_koishi_sanae_unseen_miracle.png |
| 新增事件插图/v0.5.0/多人海上偶遇/TouhouArk_sea_encounter_aesthetic_8pcs | 8 | 0 | 0 | 0 | 8 | 0 | 0 | evt_sea_aesthetic_letty_lily_star_seasons.png |
| 新增事件插图/v0.5.0/多人海上偶遇/TouhouArk_sea_encounter_aesthetic_batch2_8pcs | 8 | 0 | 0 | 0 | 8 | 0 | 0 | evt_sea_aesthetic_daiyousei_cirno_larva_ice_blossom.png |
| 新增事件插图/v0.5.0/多人海上偶遇/TouhouArk_sea_encounter_groups_8pcs | 8 | 0 | 0 | 0 | 8 | 0 | 0 | evt_sea_group_baka_squad_iceberg.png |
| 新增事件插图/v0.5.0/多人海上偶遇/TouhouArk_sea_encounter_groups_batch2_10pcs | 10 | 0 | 0 | 0 | 10 | 0 | 0 | evt_sea_group_aquatic_salvage_crew.png |
| 新增事件插图/v0.5.0/多人海上偶遇/TouhouArk_sea_encounter_groups_batch3_8pcs | 8 | 0 | 0 | 0 | 8 | 0 | 0 | evt_sea_group_cat_duo_fishing_frenzy.png |
| 新增事件插图/v0.5.0/多人海上偶遇/TouhouArk_sea_encounter_vet_solo_batch1_10pcs | 10 | 0 | 0 | 0 | 10 | 0 | 0 | evt_sea_solo_flandre_prism_sea.png |
| 新增事件插图/v0.5.0/多人海上偶遇/TouhouArk_sea_encounter_vet_solo_batch2_11pcs | 11 | 0 | 0 | 0 | 11 | 0 | 0 | evt_sea_solo_alice_doll_armada.png |
| 新增事件插图/v0.5.0/多人船上日常事件/TouhouArk_ship_daily_newchar_8pcs | 8 | 0 | 0 | 0 | 8 | 0 | 0 | evt_ship_chen_orin_patchouli_yarn_chaos.png |
| 新增事件插图/v0.5.0/多人船上日常事件/TouhouArk_ship_daily_newchar_batch2_8pcs | 8 | 0 | 0 | 0 | 8 | 0 | 0 | evt_ship_daiyousei_alice_koakuma_sail_mending.png |
| 新增事件插图/v0.5.0/多人船上日常事件/TouhouArk_ship_daily_newchar_mega_60pcs | 60 | 0 | 0 | 0 | 60 | 0 | 0 | evt_ship_chen_cirno_fish_ice.png |
| 新增事件插图/v0.5.0/新角色双人船上事件图/TouhouArk_duo_all_13pcs | 13 | 0 | 0 | 0 | 13 | 0 | 0 | evt_duo_chen_orin_dry_barrel_fish.png |
| 新增事件插图/v0.5.0/新角色双人船上事件图/TouhouArk_duo_batch10_10pcs | 10 | 0 | 0 | 0 | 10 | 0 | 0 | evt_duo_daiyousei_sakuya_herb_tea_service.png |
| 新增事件插图/v0.5.0/新角色双人船上事件图/TouhouArk_duo_batch3_10pcs | 10 | 0 | 0 | 0 | 10 | 0 | 0 | evt_duo_chen_meiling_kungfu_lesson.png |
| 新增事件插图/v0.5.0/新角色双人船上事件图/TouhouArk_duo_batch4_10pcs | 10 | 0 | 0 | 0 | 10 | 0 | 0 | evt_duo_chen_nitori_fish_drone.png |
| 新增事件插图/v0.5.0/新角色双人船上事件图/TouhouArk_duo_batch5_10pcs | 10 | 0 | 0 | 0 | 10 | 0 | 0 | evt_duo_daiyousei_reisen_herb_tea.png |
| 新增事件插图/v0.5.0/新角色双人船上事件图/TouhouArk_duo_batch6_10pcs | 10 | 0 | 0 | 0 | 10 | 0 | 0 | evt_duo_chen_remilia_red_yarn.png |
| 新增事件插图/v0.5.0/新角色双人船上事件图/TouhouArk_duo_batch7_10pcs | 10 | 0 | 0 | 0 | 10 | 0 | 0 | evt_duo_chen_sakuya_fish_prep.png |
| 新增事件插图/v0.5.0/新角色双人船上事件图/TouhouArk_duo_batch8_10pcs | 10 | 0 | 0 | 0 | 10 | 0 | 0 | evt_duo_daiyousei_patchouli_herb_bookmark.png |
| 新增事件插图/v0.5.0/新角色双人船上事件图/TouhouArk_duo_batch9_10pcs | 10 | 0 | 0 | 0 | 10 | 0 | 0 | evt_duo_chen_reimu_catnip_shrine.png |
| 新增事件插图/v0.5.0/新角色海上偶遇图+单人船上事件/01_sea_encounter_new14 | 14 | 0 | 0 | 0 | 14 | 0 | 0 | evt_sea_chen_water_phobia_buoy.png |
| 新增事件插图/v0.5.0/新角色海上偶遇图+单人船上事件/02_solo_ship_events_new14 | 28 | 0 | 0 | 0 | 28 | 0 | 0 | evt_solo_chen_fish_bucket_heist.png |
| 新增事件插图/v0.5.0/海上偶遇/TouhouArk_sea_encounters_chibi_48pcs | 48 | 0 | 0 | 0 | 48 | 0 | 0 | evt_enc_alice_koakuma_doll_lighthouse.png |

¹ 余项为机械筛选后、梗图归组前数量。新增事件插图/v0.2.0新增 共 80 图，77 同哈希，3 同名异哈希。后者为 evt_duo_utsuho_youmu_glowing_radish.png、evt_duo_satori_utsuho_forgotten_instruction.png、evt_duo_sakuya_satori_time_mind.png。新增事件插图共 415 图，未找到独立漏图。各 blocks 成品目录未找到独立漏合设施图。

### 3.4　非成品与归档备查

下表保留其余目录的机械余图和暂存近图，便于排查旧稿。含 pack 源拼版、拆件、返修、QA、立绘、船体及 UI，不能按张数推成漏合事件。归档里余下的 evt_ 图除古罗盘外均可按主仓插图键前缀追到同题。未经命名的拼版内部是否藏独立设施待核实。

| 其他目录 | 余图含近图 | 代表文件（最多三项） |
| --- | --- | --- |
| .mavis/canvas-assets | 8 | asset_20261213-113527-516_92e8b6639df1_070e706e-touhou_eye_before.png、asset_20261213-113528-300_ef64b026e911_cf66c286-touhou_eye_after_hi.png、asset_20261213-114259-021_77e167cd22ce_d07afae2-touhou_eye_v3.png |
| _archive/raw_originals | 226 | anti_slip_mat_legacy_superseded_20261213.png、atrium_wall_cutout_20261214.png、big_fat_fish_pot_legacy_superseded_20261213.png |
| _archive/raw_originals/main_pre_batch1b1_overwrite_20261219 | 15 | marisa_bail.png.main_old_20261219.png、marisa_idle.png.main_old_20261219.png、marisa_slip.png.main_old_20261219.png |
| baton9b_hull | 3 | 船头.png、船尾.png、船底.png |
| baton9c_deck | 2 | 外挑台.png、甲板栏杆.png |
| baton9c_deck/qa_8x | 10 | qa_4x_deck_railing_tile_x3.png、qa_8x_cant1_bottom.png、qa_8x_cant1_top.png |
| packs | 140 | pack_01_tiles_1x1.png、pack_02_windows_hazards_1x1.png、pack_03_mat_2x1.png |
| step1_rework_v2 | 1 | step1_qa_sheet.png |
| step1_rework_v2/candidates | 6 | cand_reimu_orb_v2-1.jpg、cand_reimu_orb_v2-2.jpg、cand_reimu_orb_v2-3.jpg |
| step1_rework_v2/work | 47 | cmp_marisa.png、cmp_sanae.png、cmp_satori.png |
| wave2_pool/_merge_ready/qa_5_0 | 4 | qa_event_replacements.jpg、qa_hull_checker.jpg、qa_hull_edges_zoom.jpg |
| wave2_pool/_proposals/reference | 1 | reference_mixed_leftovers.png |
| 新增美术资产/巨浪、漩涡 | 2 | 巨浪.png、漩涡.webp |

以下按文件名保留旧设施原稿及候选差分线索，不纳入新增成品数。

| 目录 | 原稿线索数 | 文件名 |
| --- | --- | --- |
| _archive/raw_originals | 43 | anti_slip_mat_legacy_superseded_20261213.png、big_fat_fish_pot_legacy_superseded_20261213.png、cirno_fumo_icemaker_2x4_cutout_20261213.png、crash_crate_legacy_superseded_20261213.png、emergency_capacitor_legacy_superseded_20261213.png、evt_daily_cirnomurasa_iceanchor_src.png、evt_duo_alice_nitori_puppetpump_user_master_20261217.png、frost_freezer_legacy_superseded_20261213.png、gap_portal_1x1_cutout_20261213.png、palanquin_anchor_legacy_superseded_20261213.png、reimu_yinyang_altar_1x1_superseded_20261212.png、remilia_parasol_stand_1x1_superseded_20260713.png、saisen_box_cutout_20261213.png、saisen_box_legacy_superseded_20261213.png、sanae_shrine_front_src.jpg、seawater_filter_legacy_superseded_20261213.png、sig_alice_doll_rack_1x2_gen_20261218.png、sig_chen_cat_paw_bell_1x1_gen_20261225.png、sig_daiyousei_lotus_umbrella_1x1_gen_20261225.png、sig_eternity_larva_butterfly_lamp_1x1_gen_20261225.png、sig_koakuma_book_trolley_2x1_gen_20261218.png、sig_letty_whiterock_frost_lantern_1x1_gen_20261225.png、sig_lily_white_spring_bell_1x1_gen_20261225.png、sig_luna_child_moon_bell_1x1_gen_20261225.png、sig_lunasa_prismriver_violin_lamp_1x1_gen_20261225.png、sig_lyrica_prismriver_keyboard_lamp_1x1_gen_20261225.png、sig_meiling_gate_bench_2x1_gen_20261218.png、sig_merlin_prismriver_trumpet_lamp_1x1_gen_20261225.png、sig_mystia_sparrow_bell_1x1_gen_20261225.png、sig_patchouli_grimoire_altar_2x2_gen_20261218.png、sig_rumia_dark_lantern_1x1_gen_20261225.png、sig_sakuya_chrono_clock_1x2_gen_20261218.png、sig_star_sapphire_star_compass_1x1_gen_20261225.png、sig_sunny_milk_prism_lamp_1x1_gen_20261225.png、sig_tewi_lucky_chest_1x1_gen_20261218.png、sig_utsuho_solar_furnace_2x2_gen_20261218.png、sig_wriggle_firefly_jar_1x1_gen_20261225.png、w2_acceptance_C_general_furniture_20261213.png、w2r_comparison_cirno_fumo_icemaker_2x4_20261214.png、w2r_comparison_gap_portal_1x1_20261214.png、w2r_comparison_saisen_box_20261214.png、water_pump_off_legacy_superseded_20261213.png、water_pump_on_legacy_superseded_20261213.png |
| packs | 47 | pack_12_missing_furniture_1x2.jpg、pack_151_flandre_cabinet_2x2.jpg、pack_171_orin_cat_cart_2x1.jpg、pack_17_furniture_2x2.jpg、pack_18_furniture_1x2.jpg、pack_193_w2_cirno_fumo_icemaker_2x4.png、pack_194_w2_marisa_broom_rack_1x2.png、pack_195_w2_seawater_filter.png、pack_196_w2_emergency_capacitor.png、pack_197_w2_frost_freezer.png、pack_199_w2_palanquin_anchor.png、pack_200_w2_crash_crate.png、pack_201_w2_saisen_box.png、pack_203_w2_anti_slip_mat.png、pack_204_w2_water_pump_on.png、pack_205_w2_keel_pillar_1x2.png、pack_206_w2_outrigger_pontoon_1x1.png、pack_207_w2_kappa_twin_turbopump_2x1.png、pack_208_w2_lightning_vane_mast_1x1.png、pack_209_w2_remote_power_interlock_1x1.png、pack_20_marisa_broom_rack_1x1.jpg、pack_210_w2_gap_portal_1x1.png、pack_213_w2_water_pump_off.png、pack_214_w2_anti_slip_mat_v2.png、pack_215_w2r_cirno_fumo_icemaker_2x4.png、pack_216_w2r_gap_portal_1x1.png、pack_217_w2r_saisen_box.png、pack_21_remilia_parasol_stand_1x1.jpg、pack_231_w2r_sea_prop_crate.png、pack_23_satori_desk_1x1.jpg、pack_242_w2r_sea_prop_saisen_drift.png、pack_27_reimu_yinyang_altar_1x1.jpg、pack_29_sanae_shrine_1x1.jpg、pack_30_satori_reading_desk_1x1.jpg、pack_31_marisa_broom_rack_1x1_v2.jpg、pack_32_remilia_parasol_stand_1x1_v2.jpg、pack_33_reimu_yinyang_altar_1x1_v2.jpg、pack_34_sanae_shrine_1x1.jpg、pack_37_youmu_rack_1x1.jpg、pack_38_youmu_rack_1x1_v2.jpg、pack_39_youmu_rack_1x1_v3.jpg、pack_42_reisen_cabinet_1x1.jpg、pack_44_seija_chest_1x1.jpg、pack_45_seija_chest_1x1_v2.jpg、pack_46_seija_chest_1x1_v3.jpg、pack_47_seija_chest_1x1_v4.jpg、pack_91_koishi_hatstand_1x1.jpg |
| step1_rework_v2/candidates | 6 | cand_reimu_orb_v2-1.jpg、cand_reimu_orb_v2-2.jpg、cand_reimu_orb_v2-3.jpg、cand_remilia_parasol_v2-1.jpg、cand_remilia_parasol_v2-2.jpg、cand_remilia_parasol_v2-3.jpg |
| step1_rework_v2/work | 22 | pv_cand_reimu_orb_v2-2.png、pv_cand_remilia_parasol_v2-2.png、pv_final_sprites_batch3_bulkhead.png、pv_final_sprites_blocks_signature_marisa_broom_rack_1x1.png、pv_final_sprites_blocks_signature_reimu_yinyang_altar_1x1.png、pv_final_sprites_blocks_signature_remilia_parasol_stand_1x1.png、pv_final_sprites_blocks_signature_sanae_moriya_shrine_1x1.png、pv_final_sprites_blocks_signature_satori_reading_desk_1x1.png、pv_packs_pack_20_marisa_broom_rack_1x1.png、pv_packs_pack_23_satori_desk_1x1.png、pv_packs_pack_30_satori_reading_desk_1x1.png、pv_packs_pack_31_marisa_broom_rack_1x1_v2.png、pv_packs_pack_32_remilia_parasol_stand_1x1_v2.png、pv_packs_pack_33_reimu_yinyang_altar_1x1_v2.png、pv_packs_pack_34_sanae_shrine_1x1.png、pv_sanae_shrine_front_src.png、z_bulkhead.png、zoom6_furn_reimu_orb_v2.png、zoom6_furn_remilia_parasol_v2.png、zoom6_marisa_broom_rack_1x1.png、zoom6_sanae_moriya_shrine_1x1.png、zoom6_satori_reading_desk_1x1.png |

## 四　事件卡全盘体检

递归读取 data/events/，共 302 包、676 个不重复 ID、1848 项选择。data/art_manifest.json 中 658 个事件图键，卡直接使用 648 个不同 illustration_key，未映射 0 张。未直接用作主图的键不据此判孤儿。

| 池 | 卡 | 选项 | 废料净正 | 玉净正 | 修船 | 道具件 | 无扣款高收益候选 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| day_start | 358 | 1086 | 427 | 26 | 129 | 41 | 73 |
| dispatch_duo | 183 | 366 | 0 | 0 | 0 | 0 | 0 |
| gallery_visit | 11 | 22 | 11 | 0 | 0 | 0 | 0 |
| milestone | 38 | 114 | 7 | 3 | 6 | 0 | 6 |
| salvage | 86 | 260 | 128 | 38 | 31 | 0 | 17 |
| 合计 | 676 | 1848 | 573 | 67 | 166 | 41 | 96 |

### 4.1　提示、门槛与用词

按 tests/test_baton29c_sea_encounters_and_fonts_selfcheck.gd:13 的 TODO、FIXME、DEBUG、占位、待补、测试、Baton、v0.5、placeholder、WIP，加查 trait_type、[需代码核验]、待核实、TBD。玩家文本未找到开发残留。原始 JSON 仅命中两处 trait_type，分别是 data/events/salvage/special_meme.json:112、data/events/salvage/weather_bound.json:287，均是 has_crew_trait 参数，见 core/event_system.gd:569–572。

全部选项均有提示。交叉核对废料、玉、船体的符号与净额，按比例或百分点换算临时属性，查属性名、数值、跨日时长、应急道具名与件数。未找到明确的提示数值矛盾。仅靠数字匹配不能保证语义或引擎最终结算正确。下列先付后收项已按两笔流水核对。

| 事件 / 选项 | 提示原文 | 收支顺序 |
| --- | --- | --- |
| salvage_ad_lv99_raft / grab_the_propeller | 先付废料 5，基础回收 14 · 今夜排水效率 +14% | add_scrap -5、add_scrap 14 |
| salvage_yukari_gap_parcel / tie_on_a_bell | 先付奉纳玉 1，收回 2，净得 1 · 今夜排水效率 +14% | add_spirit_jade -1、add_spirit_jade 2 |
| weather_blizzard_ice_bridge / grind_ice_nails | 先付废料 3，基础回收 12 · 今夜修补耗时 -0.25s | add_scrap -3、add_scrap 12 |
| weather_thunder_copper_eels / keep_them_aboard | 先付奉纳玉 1，收回 2，净得 1 · 今夜修补耗时 -0.20s | add_spirit_jade -1、add_spirit_jade 2 |

以下两项提示与实际扣款相符，但持有门槛高于扣款。若是资格要求，补写“需持有”；否则复核门槛。锁定时系统另拼提示，见 core/event_system.gd:1022–1035。

| 事件 / 选项 | effect_hint | 条件 | 实际扣款 |
| --- | --- | --- | --- |
| enc_duo_cirno_okuu_steamraft / opt_1 | 废料 -7 · 今夜全船排水效率 +10% | min_scrap ≥ 10 | 7 |
| salvage_myouren_bronze_bell / ring_the_bell | 今夜破洞进水速率 -16% | min_spirit_jade ≥ 1 | 0 |

术语分流。9 卡 11 项提示仍用“灵玉”，实际效果写 add_spirit_jade。建议统一“奉纳玉”，连同相应 emit_toast 一起核。

| 事件 | 选项 | 原提示 |
| --- | --- | --- |
| daily_group_inverted_ball | applaud_the_upside_down_bow | 灵玉 +2 |
| daily_group_komeiji_sunset_tea | pretend_not_to_see | 灵玉 +2 |
| daily_group_komeiji_sunset_tea | put_the_cup_back | 灵玉 +3 |
| daily_group_komeiji_sunset_tea_b | pretend_not_to_see | 灵玉 +2 |
| daily_group_komeiji_sunset_tea_b | put_the_cup_back | 灵玉 +3 |
| daily_group_manman_drift | rescue_the_white_mobs | 灵玉 +2 |
| daily_group_mist_wrong_boat | reisen_reads_the_omikuji | 灵玉 +3 |
| daily_group_raise_sail | sanae_borrows_the_wind | 灵玉 +2 |
| daily_solo_cirno_arithmetic | frogs_as_textbook | 灵玉 +2 |
| daily_solo_marisa_goodapple | marisa_swallows_the_apple | 灵玉 +2 |
| daily_solo_marisa_goodapple_b | marisa_swallows_the_apple | 灵玉 +2 |

### 4.2　单人船长视角

core/event_system.gd:578–585、1761–1764 允许船长本人满足 crew_onboard。按卡级恰好一个 crew_onboard 取样，覆盖 day_start 的全部此类卡。第三人称叙述本身不判错，重点是让船长命令、帮助、交换或没收自己的东西。

| 日常目录 | 总卡 | 单人 | 其他结构 | 单人候选 |
| --- | --- | --- | --- | --- |
| crew_daily | 110 | 27 | 83 | 25 |
| crew_daily_v05 | 104 | 28 | 76 | 0 |

合计 55 单人，25 项视角候选。优先看激将、没收、叫醒和命令。改写可把“叫醒她做一轮抗浪巡检”改为“起身做一轮抗浪巡检”，将视角放回行动本身。以下给出原文，低风险项保留 ID 供抽查。

| 优先级 | 事件 | 在船 ID | 原句 |
| --- | --- | --- | --- |
| 高 | daily_cirno_ice_seal | cirno | 放任她把底舱缝隙全冻上！ ／ 递块碎木板让她老老实实雕冰块玩 ／ 用她的寒气急冻变形木板做应急补修 |
| 高 | daily_reisen_eientei_med | reisen | 退回可疑试制药，留下结实的木药箱拆料 |
| 高 | daily_remilia_fate_tea | remilia | 备好上等红茶点心，请大小姐拨动今晚命运 ／ 婉拒茶会，收下红魔馆随行多带的修船木料 ／ 放任她凭兴致“微调”今晚浪向 |
| 高 | daily_sanae_wind_miracle | sanae | 按她的“现代结构草图”优化建材排布 ／ 出点香火料助她唤来平稳顺风 ／ 放任她现场演练大型风祝奇迹 |
| 高 | daily_seija_reverse_mod | seija | 故意激将：“你肯定不敢老老实实修补船缝吧！” ／ 顺着她的“反向电路”赌一把极端超频 ／ 趁她得意忘形，把她拆下来炫耀的铜件全收走 |
| 高 | daily_solo_cirno_arithmetic | cirno | 让琪露诺用冰把算盘珠子冻住 ／ 借琪露诺的冰给舱壁补一层 |
| 高 | daily_solo_flandre_prism_lamp | flandre | 让芙兰收敛余波稳住舱内镜具 |
| 高 | daily_solo_marisa_goodapple | marisa | 让魔理沙把苹果一口吞下去 ／ 点亮魔理沙的灯笼，照住夜路 |
| 高 | daily_solo_marisa_goodapple_b | marisa | 让魔理沙把苹果一口吞下去 ／ 点亮魔理沙的灯笼，照住夜路 |
| 高 | daily_solo_meiling_gate_nap | meiling | 叫醒她做一轮抗浪巡检 ／ 先让她睡饱，精力充沛搬运漂木 |
| 高 | daily_solo_tewi_lucky_haul | tewi | 直接按价收走她钓上来的优质浮木 ／ 用废料向她讨个吉利结 |
| 高 | day_marisa_borrowed_stash | marisa | 放任她拿零件给修补锤加装魔导推进 |
| 高 | day_nitori_cucumber_overclock | nitori | 准许开机试运行“黄瓜液冷” ／ 没收黄瓜当早点，顺手拆回多余铜线 |
| 复核 | daily_flandre_prism_lamp | flandre | 请芙兰把水晶灯固定成常明的底舱值班灯 |
| 复核 | daily_koishi_hat_stowaway | koishi | 用一点奉纳玉换她藏在帽檐最深处的幸运小物 |
| 复核 | daily_murasa_hull_tap | murasa | 按她指出的吃水线薄弱点应急加固 ／ 请她传授老水手的快速排水手法 ／ 把她顺手捞上来的绳索和木楔收进仓库 |
| 复核 | daily_orin_cat_cart_haul | orin | 帮她把海草与湿木头分开堆码 |
| 复核 | daily_satori_mind_read | satori | 顺着她的读心预感提前排查电路隐患 ／ 给她和海鸥腾块干木板，顺手捡回海鸥叼来的杂物 ／ 采纳她的直觉强行重排防洪分工 |
| 复核 | daily_solo_koakuma_inventory | koakuma | 帮她扶住货架顺势理出可用零件 |
| 复核 | daily_solo_koishi_fishing | koishi | 顺手捞起她引来的旧木箱 ／ 分她一颗小糖果沾点好运 |
| 复核 | daily_solo_marisa_rare_event | marisa | 帮魔理沙扶住那颗大齿轮 |
| 复核 | daily_solo_okuu_sun_drying | utsuho | 赶紧提醒她收起太阳避免引燃绳索 |
| 复核 | daily_solo_patchouli_damp_tea | patchouli | 拨点干柴帮她烘暖茶炉 ／ 安静陪坐恢复船员心态 |
| 复核 | daily_solo_sakuya_rust_knives | sakuya | 请她顺便把废金属打磨成可用零件 |
| 复核 | daily_youmu_wedge_cut | youmu | 让她把整批弯曲漂流木削成标准修补楔 ／ 收下她修剪整齐的干松木方 ／ 顺便让她用剑气清理船底藤壶 |

其余单人卡未找到同类强冲突。daily_reimu_coin_box、daily_solo_alice_night_mending、solo_chen_fish_bucket_heist、solo_chen_helm_wheel_spin、solo_daiyousei_deck_garden、solo_daiyousei_laundry_breeze、solo_larva_honey_barrel_feast、solo_larva_rigging_sunbath、solo_letty_frost_window_art、solo_letty_icebox_cellar、solo_lily_figurehead_spring、solo_lily_sakura_tea_deck、solo_luna_midnight_coffee、solo_luna_storm_reading_nook、solo_lunasa_moonlit_bow、solo_lunasa_violin_tuning_cabin、solo_lyrica_crow_nest_dj、solo_lyrica_storm_synth、solo_merlin_morning_reveille、solo_merlin_whale_duet、solo_mystia_crow_nest_concert、solo_mystia_galley_yakitori、solo_rumia_blind_mast_bump、solo_rumia_lantern_nap、solo_star_glass_bottle_stars、solo_star_navigation_chart、solo_sunny_sail_shadow_puppet、solo_sunny_sunbeam_lookout、solo_wriggle_firefly_compass、solo_wriggle_timber_beetle_inspection。

### 4.3　雷同与差分

按大小写折叠、去标点空白，对 228,150 对卡分别计算 2 × 最长公共子序列长度 / 两串总长。标题 ≥80% 有 5 对，正文 ≥75% 有 5 对。合并 5 对，均为不同插图、同见过旗标的差分，建议保留互斥并在沙盘按主题合并曝光。阈值以下的语义雷同待核实。

| 标题 | 两卡 ID | 标题 / 正文 | 选项 | 两图 | 互斥旗标 |
| --- | --- | --- | --- | --- | --- |
| 地灵殿的落日茶桌 | daily_group_komeiji_sunset_tea / daily_group_komeiji_sunset_tea_b | 100% / 100% | 相同 | evt_group_komeiji_sunset_tea / evt_group_komeiji_sunset_tea_b | komeiji_sunset_tea_seen |
| 红魔馆夜巡 | daily_group_scarlet_nightpatrol / daily_group_scarlet_nightpatrol_b | 100% / 100% | 相同 | evt_group_scarlet_nightpatrol / evt_group_scarlet_nightpatrol_b | scarlet_nightpatrol_seen |
| 红魔威严与消失的点心 | daily_pair_remiliakoishi_teacake / daily_pair_remiliakoishi_teacake_b | 100% / 100% | 相同 | evt_duo_remilia_koishi_teacake / evt_duo_remilia_koishi_teacake_b | remiliakoishi_teacake_seen |
| 代理姐姐的积木危机 | daily_pair_satoriflandre_blocks / daily_pair_satoriflandre_blocks_b | 100% / 100% | 相同 | evt_duo_satori_flandre_blocks / evt_duo_satori_flandre_blocks_b | satoriflandre_blocks_seen |
| GOOD APPLE：会发光的苹果 | daily_solo_marisa_goodapple / daily_solo_marisa_goodapple_b | 100% / 100% | 相同 | evt_daily_solo_marisa_goodapple / evt_daily_solo_marisa_goodapple_b | goodapple_seen |

### 4.4　投放口径与极值

每个选项分别汇总 add_scrap、add_spirit_jade、modify_hull 和 add_emergency_item，同一选项先付后收按净值计。不同选项互斥，全部相加仅表示卡库供给。派遣结算走 core/event_system.gd:409–414、511–528 的专用路径，未把派遣奖励摊回原卡。上限截断、概率、选项选择率均未计入。

| 选项净变化 | 涉及正收益卡 | 正收益项 | 正值合计 | 全分布（数值 × 选项数） |
| --- | --- | --- | --- | --- |
| 废料 | 456 | 573 | 5639 | -25 × 1，-24 × 3，-22 × 2，-20 × 2，-18 × 3，-16 × 2，-15 × 8，-14 × 18，-13 × 6，-12 × 41，-11 × 11，-10 × 71，-9 × 8，-8 × 51，-7 × 1，-6 × 85，-5 × 16，-4 × 31，-3 × 9，+0 × 906，+3 × 15，+4 × 50，+5 × 79，+6 × 86，+7 × 68，+8 × 51，+9 × 12，+10 × 13，+11 × 4，+12 × 25，+13 × 26，+14 × 38，+15 × 16，+16 × 20，+17 × 2，+18 × 25，+20 × 9，+22 × 11，+24 × 2，+25 × 1，+26 × 4，+28 × 4，+30 × 5，+32 × 4，+34 × 1，+35 × 1，+45 × 1 |
| 奉纳玉 | 62 | 67 | 87 | -3 × 1，-2 × 7，-1 × 35，+0 × 1738，+1 × 50，+2 × 14，+3 × 3 |
| 船体 | 157 | 166 | 227 | -2 × 14，-1 × 55，+0 × 1613，+1 × 117，+2 × 37，+3 × 12 |
| 应急道具 | 41 | 41 | 41 | +0 × 1807，+1 × 41 |

| 废料极值 | 事件 / 选项 | 选项提示 |
| --- | --- | --- |
| -25 | sea_group_sun_moon_star_sextet / c | 废料 -25，奉纳玉 +1 |
| 45 | salvage_big_fat_fish / outsource_to_fellow | 废料 +45 · 奉纳玉 +2 |

core/event_system.gd:982–991、1035–1041、1074–1082 对非 gallery_visit 的正向废料逐笔乘倍率并 roundi，负项不放大。按各阶段重估全库同一批选项，仅作规模敏感性比较，不等于当日可抽数。

| 航程日 | 倍率 | 最高废料 | 无成本废料 >10 选项数 |
| --- | --- | --- | --- |
| 1–4 | 1 | 45 | 79 |
| 5–8 | 1.35 | 61 | 153 |
| 9–12 | 1.75 | 79 | 302 |
| 13+ | 2.15 | 97 | 381 |

| 道具 ID | 投放卡 | 效果条数 | 总件数 |
| --- | --- | --- | --- |
| copper_fuse | 14 | 14 | 14 |
| forecast_match | 7 | 7 | 7 |
| quick_patch_putty | 5 | 5 | 5 |
| thaw_brazier | 11 | 11 | 11 |
| wave_ward_talisman | 4 | 4 | 4 |

forecast_match 为按预报匹配，不能拆成固定道具。

### 4.5　奉纳玉总表 · 62 卡 / 67 个净正选项

下表玉按每项实际正负流水列，先付后收也计入。

| 池 | 事件 ID | 选项 | 毛发放 | 扣除 | 净玉 | 原提示 |
| --- | --- | --- | --- | --- | --- | --- |
| day_start | daily_group_inverted_ball | applaud_the_upside_down_bow | 2 | 0 | 2 | 灵玉 +2 |
| day_start | daily_group_komeiji_sunset_tea | pretend_not_to_see | 2 | 0 | 2 | 灵玉 +2 |
| day_start | daily_group_komeiji_sunset_tea | put_the_cup_back | 3 | 0 | 3 | 灵玉 +3 |
| day_start | daily_group_komeiji_sunset_tea_b | pretend_not_to_see | 2 | 0 | 2 | 灵玉 +2 |
| day_start | daily_group_komeiji_sunset_tea_b | put_the_cup_back | 3 | 0 | 3 | 灵玉 +3 |
| day_start | daily_group_manman_drift | rescue_the_white_mobs | 2 | 0 | 2 | 灵玉 +2 |
| day_start | daily_group_mist_wrong_boat | reisen_reads_the_omikuji | 3 | 0 | 3 | 灵玉 +3 |
| day_start | daily_group_raise_sail | sanae_borrows_the_wind | 2 | 0 | 2 | 灵玉 +2 |
| day_start | daily_pair_sanaereimu_amulet_war | add_an_offering | 2 | 0 | 2 | 废料 -4 · 奉纳玉 +2 · 今夜破洞进水速率 -12% |
| day_start | daily_solo_cirno_arithmetic | frogs_as_textbook | 2 | 0 | 2 | 灵玉 +2 |
| day_start | daily_solo_marisa_goodapple | marisa_swallows_the_apple | 2 | 0 | 2 | 灵玉 +2 |
| day_start | daily_solo_marisa_goodapple_b | marisa_swallows_the_apple | 2 | 0 | 2 | 灵玉 +2 |
| day_start | ship_chen_reimu_catnip_shrine | upgrade | 1 | 0 | 1 | 废料 -22；奉纳玉 +1 |
| day_start | ship_rumia_reimu_lantern_hide | upgrade | 1 | 0 | 1 | 废料 -18；奉纳玉 +1 |
| day_start | ship_sunny_tewi_seija_prank_blueprint | upgrade | 1 | 0 | 1 | 废料 -18；奉纳玉 +1 |
| day_start | ship_wriggle_sanae_firefly_wish | upgrade | 1 | 0 | 1 | 废料 -20；奉纳玉 +1 |
| day_start | day_bunbunmaru_extra | swat_crow_camera | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜修补耗时 +0.30s |
| day_start | easter_quartet_banquet_a | collect_the_leftovers | 1 | 0 | 1 | 废料 +14 · 奉纳玉 +1 |
| day_start | easter_quartet_banquet_b | join_the_toast_alliance | 1 | 0 | 1 | 奉纳玉 +1 · 2 天内全船跳闸阈值 +15.0% · 2 天内破洞进水速率 -10% |
| day_start | sea_recycled_koishi | trade | 1 | 0 | 1 | 废料 -20，奉纳玉 +1 |
| day_start | sea_aesthetic_satori_koishi_mirror_dusk | c | 1 | 0 | 1 | 废料 -22，奉纳玉 +1 |
| day_start | sea_group_sdm_crimson_gondola | c | 1 | 0 | 1 | 废料 -24，奉纳玉 +1 |
| day_start | sea_group_sun_moon_star_sextet | c | 1 | 0 | 1 | 废料 -25，奉纳玉 +1 |
| day_start | sea_group_scarlet_nether_moonview | c | 1 | 0 | 1 | 废料 -24，奉纳玉 +1 |
| day_start | sea_enc_remilia_okuu_eclipse_sea | c | 1 | 0 | 1 | 废料 -24，奉纳玉 +1 |
| day_start | special_quartet_sunset_tea | drink_the_tea | 2 | 0 | 2 | 奉纳玉 +2 · 2 天内修补耗时 -0.40s · 2 天内破洞进水速率 -12% |
| milestone | milestone_day2_voyage | keep_spirit_jade | 1 | 0 | 1 | 奉纳玉 +1 |
| milestone | milestone_stormbelt_outer_sea | unseal_seabed_jade | 1 | 0 | 1 | 奉纳玉 +1（单局唯一节点） |
| milestone | milestone_abyss_before_battle | condense_voyage_jade | 1 | 0 | 1 | 奉纳玉 +1（单局唯一节点） |
| salvage | enc_duo_koakuma_orin_catboat | opt_1 | 1 | 0 | 1 | 废料 -10 · 船体耐久 +2 · 奉纳玉 +1 |
| salvage | enc_duo_marisa_nitori_sub | opt_1 | 1 | 0 | 1 | 废料 -12 · 奉纳玉 +1 · 今夜全船排水效率 +30% |
| salvage | enc_duo_patchouli_alice_library | opt_1 | 1 | 0 | 1 | 废料 -12 · 奉纳玉 +1 · 今夜破洞进水速率 -20% |
| salvage | enc_duo_reimu_sanae_raft | opt_1 | 1 | 0 | 1 | 废料 -10 · 今夜全船修补耗时 -0.30s · 奉纳玉 +1 |
| salvage | enc_duo_reimu_sanae_raft | opt_2 | 1 | 0 | 1 | 废料 -10 · 今夜全船排水效率 +20% · 奉纳玉 +1 |
| salvage | enc_duo_reisen_tewi_escapepod | opt_1 | 1 | 0 | 1 | 废料 -10 · 船体耐久 +2 · 奉纳玉 +1 |
| salvage | enc_duo_remilia_flandre | catch_the_crystal_case | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜破洞进水速率 +12% |
| salvage | enc_duo_remilia_satori | accept_the_keepsake_jade | 1 | 0 | 1 | 废料 -6 · 奉纳玉 +1 |
| salvage | enc_duo_sakuya_meiling_gate | opt_1 | 1 | 0 | 1 | 废料 -10 · 船体耐久 +3 · 奉纳玉 +1 |
| salvage | enc_duo_tewi_murasa_scam | opt_1 | 2 | 0 | 2 | 废料 -12 · 奉纳玉 +2 |
| salvage | enc_duo_youmu_seija_upsidedown | opt_1 | 1 | 0 | 1 | 废料 -10 · 奉纳玉 +1 · 今夜全船排水效率 +15% |
| salvage | enc_quartet_scarlet_komeiji | accept_the_sea_calming_token | 1 | 0 | 1 | 奉纳玉 +1 · 废料 +6（SSR 节点） |
| salvage | enc_reimu_red_basin | buy_keel_jade | 1 | 0 | 1 | 废料 -6 · 奉纳玉 +1 |
| salvage | enc_remilia_crimson_skiff | grab_ruby_case | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜危机刷新倍率 +15% |
| salvage | enc_sanae_parted_sea | rush_for_jade_in_the_gap | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜全船泵效 -15% |
| salvage | enc_swap_remilia_koishi | distract_koishi_with_toys | 1 | 0 | 1 | 废料 -5 · 奉纳玉 +1 · 今夜破洞进水速率 -12% |
| salvage | enc_swap_satori_flandre | catch_the_crimson_jade | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜修补耗时 +0.40s |
| salvage | salvage_ghost_lantern_buoy | haul_copper_box | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜破洞进水速率 +15% |
| salvage | salvage_baka_iceberg_drift | melt_the_core | 2 | 0 | 2 | 废料 -6 · 奉纳玉 +2 · 今夜跳闸阈值 +10% |
| salvage | salvage_eientei_herb_buoy | smoke_the_hold | 1 | 0 | 1 | 废料 -3 · 奉纳玉 +1 · 今夜破洞进水速率 -10% |
| salvage | salvage_yukari_gap_parcel | tie_on_a_bell | 2 | -1 | 1 | 先付奉纳玉 1，收回 2，净得 1 · 今夜排水效率 +14% |
| salvage | salvage_foggy_derelict_fishing_boat | dive_stern_locker | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜修补耗时 +0.35s |
| salvage | salvage_big_fat_fish | feed_white_rice | 2 | 0 | 2 | [需废料 >= 10] 废料 -10 · 奉纳玉 +2 · 5天泵效+35%/修补-0.5s · 解锁算力锅蓝图 |
| salvage | salvage_big_fat_fish | outsource_to_fellow | 2 | 0 | 2 | 废料 +45 · 奉纳玉 +2 |
| salvage | salvage_red_tub | shout_filter_back | 1 | 0 | 1 | [需已记下滤芯联动] 废料 +12 · 奉纳玉 +1 |
| salvage | salvage_thinking_big_fish | ask_for_condensed_jade | 1 | 0 | 1 | 废料 -8 · 奉纳玉 +1 |
| salvage | salvage_kourindou_blind_box | keep_antique_jade | 1 | 0 | 1 | 废料 -6 · 奉纳玉 +1 |
| salvage | salvage_ghost_torii_deep_sea | offer_materials_for_jade | 1 | 0 | 1 | 废料 -5 · 奉纳玉 +1 · 今夜破洞进水速率 -10% |
| salvage | salvage_murasa_ladle | accept_bailing_duel | 1 | 0 | 1 | 奉纳玉 +1 · 今夜破洞进水速率 +15% |
| salvage | salvage_remilia_water | raise_boat_floor | 1 | 0 | 1 | [需废料 >= 5] 废料 -5 · 奉纳玉 +1 |
| salvage | salvage_insulated_crate | force_open_offering | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜跳闸阈值 -10% |
| salvage | salvage_reef_crate | scrape_for_jade | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜破洞进水速率 +15% |
| salvage | salvage_reef_crate | fast_dash_snatch | 1 | 0 | 1 | [需深水打滑词条] 免掉血获奉纳玉 +1 · 今夜破洞进水速率 +10% |
| salvage | salvage_red_white_taiko_float | pull_lightning_magatama | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜跳闸阈值 -12% |
| salvage | salvage_reef_sunken_ship_altar_box | grind_reef_for_altar_box | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜全船泵效 -15% |
| salvage | salvage_dense_fog_buoy_lantern | pull_buoy_deep_bell | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜全船修补耗时 +0.35s |
| salvage | salvage_ghost_tide_torii_box | claim_ghost_tide_jade | 1 | 0 | 1 | 船体 -1 · 奉纳玉 +1 · 今夜跳闸阈值 -6% |
| salvage | weather_thunder_copper_eels | keep_them_aboard | 2 | -1 | 1 | 先付奉纳玉 1，收回 2，净得 1 · 今夜修补耗时 -0.20s |

### 4.6　无代价复核 · 84 卡 / 96 个选项

废料 >10 有 79 项，正玉 20 项，重叠 3 项。排除任一笔扣废料、扣玉、扣船体、降泵效或阈值、加修补时间、加漏水或危机频率的项。仍有 2 项需要非消费资格，表中另标。无选项门槛共 94 项。卡级门槛、唯一性、放弃其他选项不视为即时消耗。先审兼得与可重复投放，勿把全部候选直接当成缺陷。

| 事件 | 选项 | 废料 | 玉 | 选项资格 | 唯一 / 冷却天 | 提示 |
| --- | --- | --- | --- | --- | --- | --- |
| daily_group_komeiji_sunset_tea | put_the_cup_back | 0 | 3 | 无 | 是 / 4 | 灵玉 +3 |
| daily_group_komeiji_sunset_tea_b | put_the_cup_back | 0 | 3 | 无 | 是 / 4 | 灵玉 +3 |
| daily_group_mist_wrong_boat | reisen_reads_the_omikuji | 0 | 3 | 无 | 是 / 4 | 灵玉 +3 |
| salvage_big_fat_fish | outsource_to_fellow | 45 | 2 | 无 | 是 / 0 | 废料 +45 · 奉纳玉 +2 |
| daily_group_inverted_ball | applaud_the_upside_down_bow | 0 | 2 | 无 | 是 / 4 | 灵玉 +2 |
| daily_group_komeiji_sunset_tea | pretend_not_to_see | 0 | 2 | 无 | 是 / 4 | 灵玉 +2 |
| daily_group_komeiji_sunset_tea_b | pretend_not_to_see | 0 | 2 | 无 | 是 / 4 | 灵玉 +2 |
| daily_group_manman_drift | rescue_the_white_mobs | 0 | 2 | 无 | 是 / 0 | 灵玉 +2 |
| daily_group_raise_sail | sanae_borrows_the_wind | 0 | 2 | 无 | 是 / 4 | 灵玉 +2 |
| daily_solo_cirno_arithmetic | frogs_as_textbook | 0 | 2 | 无 | 是 / 0 | 灵玉 +2 |
| daily_solo_marisa_goodapple | marisa_swallows_the_apple | 0 | 2 | 无 | 是 / 0 | 灵玉 +2 |
| daily_solo_marisa_goodapple_b | marisa_swallows_the_apple | 0 | 2 | 无 | 是 / 0 | 灵玉 +2 |
| special_quartet_sunset_tea | drink_the_tea | 0 | 2 | 无 | 是 / 4 | 奉纳玉 +2 · 2 天内修补耗时 -0.40s · 2 天内破洞进水速率 -12% |
| easter_quartet_banquet_a | collect_the_leftovers | 14 | 1 | 无 | 是 / 4 | 废料 +14 · 奉纳玉 +1 |
| salvage_red_tub | shout_filter_back | 12 | 1 | [{"type":"flag_is","params":{"flag":"unlocked_seawater_filter","value":true}}] | 是 / 0 | [需已记下滤芯联动] 废料 +12 · 奉纳玉 +1 |
| enc_quartet_scarlet_komeiji | accept_the_sea_calming_token | 6 | 1 | 无 | 是 / 4 | 奉纳玉 +1 · 废料 +6（SSR 节点） |
| easter_quartet_banquet_b | join_the_toast_alliance | 0 | 1 | 无 | 是 / 4 | 奉纳玉 +1 · 2 天内全船跳闸阈值 +15.0% · 2 天内破洞进水速率 -10% |
| milestone_abyss_before_battle | condense_voyage_jade | 0 | 1 | 无 | 是 / 3 | 奉纳玉 +1（单局唯一节点） |
| milestone_day2_voyage | keep_spirit_jade | 0 | 1 | 无 | 是 / 0 | 奉纳玉 +1 |
| milestone_stormbelt_outer_sea | unseal_seabed_jade | 0 | 1 | 无 | 是 / 3 | 奉纳玉 +1（单局唯一节点） |
| daily_trio_blade_thread_precision | sell_extra_sails_and_fish | 32 | 0 | 无 | 否 / 4 | 废料 +32 |
| daily_trio_nuclear_steam_ark | skim_high_purity_wreck_iron | 32 | 0 | 无 | 否 / 4 | 废料 +32 |
| daily_trio_slacker_awning | expose_tewi_shill_and_impound | 32 | 0 | 无 | 否 / 4 | 废料 +32 |
| daily_trio_underworld_boat_club | mind_read_hidden_wreck_goods | 32 | 0 | 无 | 否 / 4 | 废料 +32 |
| daily_trio_mountain_shrine_biz | force_five_five_equity | 30 | 0 | 无 | 否 / 4 | 废料 +30 |
| daily_trio_prank_chaos_trio | confiscate_prank_toolkits | 30 | 0 | 无 | 否 / 4 | 废料 +30 |
| daily_trio_sdm_longtable | melt_flying_silverware_into_plates | 30 | 0 | 无 | 否 / 4 | 废料 +30 |
| daily_trio_chireiden_grill | bake_damp_scrap_wood_dry | 28 | 0 | 无 | 否 / 4 | 废料 +28 · 今夜全船排水效率 +10% |
| daily_trio_sdm_duty_roster | turn_old_junk_into_resources | 28 | 0 | 无 | 否 / 4 | 废料 +28 · 今夜全船排水效率 +10% |
| daily_trio_water_spirits_array | scoop_whirlpool_wreckage | 28 | 0 | 无 | 否 / 4 | 废料 +28 · 今夜全船排水效率 +12% |
| daily_trio_arcane_doll_repair | make_patch_kits_from_scraps | 26 | 0 | 无 | 否 / 4 | 废料 +26 |
| daily_trio_phantom_engine_crew | recycle_old_rope_and_iron | 26 | 0 | 无 | 否 / 4 | 废料 +26 · 今夜全船排水效率 +10% |
| daily_trio_scarlet_library_chase | stop_marisa_charge_security_fee | 26 | 0 | 无 | 否 / 4 | 废料 +26 · 船体耐久 +1 |
| daily_trio_scarlet_origin_party | charge_venue_protection_fee | 25 | 0 | 无 | 否 / 4 | 废料 +25 |
| daily_pair_flandremeiling_taichi | salvage_wreck_wood_after_blast | 22 | 0 | 无 | 否 / 4 | 废料 +22 |
| daily_pair_koishitewi_nettrap | refit_fishing_net_for_salvage | 22 | 0 | 无 | 否 / 4 | 废料 +22 |
| daily_pair_marisaokuu_firepower | opt_2 | 22 | 0 | 无 | 否 / 4 | 废料 +22 |
| daily_pair_murasaseija_keel | confiscate_hidden_wreck_iron | 22 | 0 | 无 | 否 / 4 | 废料 +22 |
| daily_pair_meilingmurasa_anchor | shake_wreck_chest_off_anchor | 20 | 0 | 无 | 否 / 4 | 废料 +20 |
| daily_pair_nitoritewi_gacha | opt_2 | 20 | 0 | 无 | 否 / 4 | 废料 +20 |
| daily_pair_reimukoakuma_deficit | audit_dead_corners_by_ledger | 20 | 0 | 无 | 否 / 4 | 废料 +20 |
| daily_pair_satoriokuu_scold | confiscate_hot_iron_lump | 20 | 0 | 无 | 否 / 4 | 废料 +20 |
| daily_pair_alicenitori_puppetpump | send_spare_puppets_scavenging | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_pair_marisaalice_plank | confiscate_scrap_sack_into_common | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_pair_meilingsakuya_watch | refreshed_meiling_hauls_driftwood | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_pair_nitoriyoumu_whetstone | confiscate_belt_for_windlass | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_pair_okuuorin_boiler | scrape_toasted_wood_as_fuel | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_pair_reimumeiling_tax | opt_2 | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_pair_remiliasakuya_tilt | count_slid_barrels_for_scrap | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_pair_sanaealice_gundam | opt_2 | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_pair_youmuorin_sashimi | trade_bones_for_scrap | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_pair_youmusakuya_kitchen | opt_3 | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_solo_koakuma_inventory | opt_1 | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_solo_koishi_fishing | opt_1 | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_solo_sakuya_rust_knives | opt_2 | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| daily_solo_tewi_lucky_haul | opt_1 | 18 | 0 | 无 | 否 / 4 | 废料 +18 |
| enc_quartet_scarlet_komeiji | accept_the_whole_bounty | 18 | 0 | 无 | 是 / 4 | 废料 +18 · 船体耐久 +1（SSR 厚礼） |
| daily_pair_cirnopatchouli_coolant | opt_2 | 16 | 0 | 无 | 否 / 4 | 废料 +16 |
| daily_pair_nitorireisen_blackmarket | confiscate_the_illegal_stall | 16 | 0 | 无 | 否 / 4 | 废料 +16 |
| daily_pair_orinsanae_mascot | reclaim_copper_wire_from_cart | 16 | 0 | 无 | 否 / 4 | 废料 +16 |
| daily_solo_alice_night_mending | opt_2 | 16 | 0 | 无 | 否 / 4 | 废料 +16 |
| daily_solo_flandre_prism_lamp | opt_3 | 16 | 0 | 无 | 否 / 4 | 废料 +16 |
| daily_solo_marisa_rare_event | salvage_the_gear | 16 | 0 | 无 | 是 / 0 | 废料 +16 |
| daily_solo_meiling_gate_nap | opt_2 | 16 | 0 | 无 | 否 / 4 | 废料 +16 |
| daily_solo_okuu_sun_drying | opt_2 | 16 | 0 | 无 | 否 / 4 | 废料 +16 |
| easter_quartet_banquet_b | grab_the_red_boards | 16 | 0 | 无 | 是 / 4 | 废料 +16 · 船体耐久 +1 |
| milestone_abyss_before_battle | empty_the_storehouse | 16 | 0 | 无 | 是 / 3 | 废料 +16 |
| salvage_kappa_scrap_barge | strip_the_pipes | 16 | 0 | 无 | 否 / 3 | 废料 +16 |
| daily_pair_patchoulikoakuma_mold | tidy_spare_parts_under_books | 15 | 0 | 无 | 否 / 4 | 废料 +15 |
| daily_pair_murasaorin_salvage | give_murasa_a_territory | 14 | 0 | 无 | 否 / 4 | 废料 +14 · 今夜全船修补耗时 -0.20s |
| daily_pair_orincirno_skates | lay_mat_at_finish_line | 14 | 0 | 无 | 否 / 4 | 废料 +14 · 今夜全船修补耗时 -0.20s |
| daily_pair_remiliakoishi_teacake | pocket_the_silver_tea_tray | 14 | 0 | 无 | 否 / 4 | 废料 +14 |
| daily_pair_remiliakoishi_teacake_b | pocket_the_silver_tea_tray | 14 | 0 | 无 | 否 / 4 | 废料 +14 |
| daily_pair_tewireisen_pitfall | confiscate_shovel_and_carrots | 14 | 0 | 无 | 否 / 4 | 废料 +14 |
| daily_solo_marisa_goodapple | collect_the_film_strips | 14 | 0 | 无 | 是 / 0 | 废料 +14 |
| daily_solo_marisa_goodapple_b | collect_the_film_strips | 14 | 0 | 无 | 是 / 0 | 废料 +14 |
| daily_solo_patchouli_damp_tea | opt_2 | 14 | 0 | 无 | 否 / 4 | 废料 +14 |
| milestone_stormbelt_outer_sea | mass_expansion_prep | 14 | 0 | 无 | 是 / 3 | 废料 +14 |
| salvage_seawater_filter | scrap_copper | 14 | 0 | 无 | 是 / 0 | 废料 +14 |
| special_quartet_sunset_tea | salvage_the_tea_cases | 14 | 0 | 无 | 是 / 4 | 废料 +14 · 2 天内排水效率 +14% |
| weather_calm_mirror_sea | net_the_wreck | 14 | 0 | 无 | 否 / 3 | 废料 +14 |
| salvage_ad_lv99_raft | peel_the_canopy | 13 | 0 | 无 | 否 / 3 | 废料 +13 |
| salvage_hakugyokurou_wreck | salvage_the_planks | 13 | 0 | 无 | 否 / 3 | 废料 +13 |
| weather_typhoon_chime_eye | grab_the_crates | 13 | 0 | 无 | 否 / 3 | 废料 +13 |
| daily_group_manman_drift | barrels_as_buoys | 12 | 0 | 无 | 是 / 0 | 废料 +12 |
| daily_group_mist_wrong_boat | cirno_waves_the_other_boat | 12 | 0 | 无 | 是 / 4 | 废料 +12 |
| daily_pair_reisencirno_iceblock | let_her_thaw_in_sun | 12 | 0 | 无 | 否 / 4 | 废料 +12 |
| daily_trio_inverted_heist_trio | punish_night_pump_shift | 12 | 0 | 无 | 否 / 4 | 废料 +12 · 今夜全船排水效率 +25% |
| enc_swap_remilia_koishi | take_the_sealed_timber | 12 | 0 | 无 | 是 / 4 | 废料 +12 |
| enc_swap_satori_flandre | haul_the_timber_fast | 12 | 0 | 无 | 是 / 4 | 废料 +12 |
| milestone_day2_voyage | stockpile_materials | 12 | 0 | 无 | 是 / 0 | 废料 +12 |
| salvage_library_waterproof_case | strip_the_clasps | 12 | 0 | 无 | 否 / 3 | 废料 +12 |
| weather_blizzard_ice_bridge | haul_the_crates | 12 | 0 | 无 | 否 / 3 | 废料 +12 |
| weather_scarlet_mist_mirage | salvage_through_the_mist | 12 | 0 | 无 | 否 / 3 | 废料 +12 |
| salvage_moriya_sea_branch_flyer | unsubscribe_and_recycle | 11 | 0 | 无 | 是 / 3 | 废料 +11 |
| salvage_tossed_old_porthole_frame | marisa_broom_catch_frame | 11 | 0 | [{"type":"crew_onboard","params":{"card_id":"marisa"}}] | 否 / 2 | 废料 +11（需魔理沙在船） |

### 4.7　灾厄海况、世代与航程

三阶船体当前仅有选项级下限，卡级三阶专属为零。无尽显式门槛见下表。下表按事件 ID 去重，分别列卡级、仅选项、并集。代表芯片来自 tests/test_baton29c_sea_encounters_and_fonts_selfcheck.gd:15–24、188–204。实际可匹配列按 data/weather_cards.json 全芯片，包含共享芯片及 chip_kind 限定，见 core/event_system.gd:746–778。只表示门槛覆盖，不保证其他条件也满足。

| 海况 | 代表芯片 | 代表卡级 | 仅选项 | 并集 | 全芯片卡级 | 仅选项 | 并集 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 巨浪袭舷 | periodic_hazard_burst | 6 | 0 | 6 | 6 | 0 | 6 |
| 雷暴过载 | periodic_power_surge | 6 | 2 | 8 | 8 | 2 | 10 |
| 暗礁刮底 | hazard_target_bias | 5 | 0 | 5 | 6 | 0 | 6 |
| 浓雾迷航 | crew_vision_limit | 6 | 0 | 6 | 6 | 0 | 6 |
| 涡流齐袭 | periodic_hazard_burst | 6 | 0 | 6 | 6 | 0 | 6 |
| 寒潮冻舱 | cold_deck_slip | 7 | 7 | 14 | 10 | 7 | 17 |
| 浮木缠藻 | periodic_pump_impairment | 4 | 0 | 4 | 4 | 0 | 4 |
| 鬼火灵潮 | tide_draft_pressure | 5 | 0 | 5 | 5 | 0 | 5 |

巨浪袭舷、涡流齐袭共享 periodic_hazard_burst，寒潮冻舱与浮木缠藻也有共享芯片。分行不可相加。min_hull_tier 按显式下限分组，无条件的卡不算显式一阶。

| 条件 | 卡级 | 仅选项 | 并集 |
| --- | --- | --- | --- |
| 任一预报 | 41 | 9 | 50 |
| 任一世代下限 | 16 | 13 | 29 |
| voyage_mode=endless | 7 | 0 | 7 |
| min_hull_tier=1 | 0 | 0 | 0 |
| min_hull_tier=2 | 16 | 10 | 26 |
| min_hull_tier=3 | 0 | 3 | 3 |

### 4.8　29C 群像快查

按 tests/test_baton29c_sea_encounters_and_fonts_selfcheck.gd:81–82 锁定 data/events/day_start/sea_encounters/ 下 25 包 125 张。人数分布为 1 × 55，2 × 32，3 × 21，4 × 13，5 × 2，6 × 2。至少三名共 38 张。按 JSON 挂钩顺序列出，未逐图确认人物。

| 文件名 | 标题 | crew_not_onboard | 事件 ID | 图键 |
| --- | --- | --- | --- | --- |
| sea_encounters_v05_01.json | 星辉四季潮 | letty_whiterock、lily_white、star_sapphire | sea_aesthetic_letty_lily_star_seasons | evt_sea_aesthetic_letty_lily_star_seasons |
| sea_encounters_v05_02.json | 冰花蝶霜遇 | daiyousei、cirno、eternity_larva | sea_aesthetic_daiyousei_cirno_larva_ice_blossom | evt_sea_aesthetic_daiyousei_cirno_larva_ice_blossom |
| sea_encounters_v05_02.json | 暮光三曜乐 | luna_child、sunny_milk、merlin_prismriver | sea_aesthetic_luna_sunny_merlin_twilight_concert | evt_sea_aesthetic_luna_sunny_merlin_twilight_concert |
| sea_encounters_v05_03.json | 星屑狂想舟 | lyrica_prismriver、koishi、flandre | sea_aesthetic_lyrica_koishi_flandre_starlight_trio | evt_sea_aesthetic_lyrica_koishi_flandre_starlight_trio |
| sea_encounters_v05_03.json | 极光铁甲行 | murasa、utsuho、nitori | sea_aesthetic_murasa_okuu_nitori_aurora_voyage | evt_sea_aesthetic_murasa_okuu_nitori_aurora_voyage |
| sea_encounters_v05_03.json | 红宵四影舫 | orin、sakuya、satori、remilia | sea_aesthetic_orin_sakuya_satori_remilia_crimson_barge | evt_sea_aesthetic_orin_sakuya_satori_remilia_crimson_barge |
| sea_encounters_v05_04.json | 倒影萤夜舟 | seija、rumia、mystia | sea_aesthetic_seija_rumia_mystia_firefly_night | evt_sea_aesthetic_seija_rumia_mystia_firefly_night |
| sea_encounters_v05_04.json | 冰山小队远征 | rumia、cirno、daiyousei、wriggle、mystia | sea_group_baka_squad_iceberg | evt_sea_group_baka_squad_iceberg |
| sea_encounters_v05_04.json | 地灵殿浮木筏 | orin、satori、koishi、utsuho | sea_group_chireiden_lava_raft | evt_sea_group_chireiden_lava_raft |
| sea_encounters_v05_04.json | 妖精海上演习 | cirno、sunny_milk、star_sapphire、luna_child | sea_group_fairy_wars_sea_skirmish | evt_sea_group_fairy_wars_sea_skirmish |
| sea_encounters_v05_05.json | 骚灵灵潮奏乐 | lunasa_prismriver、merlin_prismriver、lyrica_prismriver | sea_group_prismriver_ghost_concert | evt_sea_group_prismriver_ghost_concert |
| sea_encounters_v05_05.json | 红魔馆凤舟行 | remilia、sakuya、flandre、patchouli、meiling | sea_group_sdm_crimson_gondola | evt_sea_group_sdm_crimson_gondola |
| sea_encounters_v05_05.json | 四季妖精潮会 | letty_whiterock、lily_white、eternity_larva、daiyousei | sea_group_seasonal_fairies_tide | evt_sea_group_seasonal_fairies_tide |
| sea_encounters_v05_05.json | 三月精蜃楼筏 | sunny_milk、star_sapphire、luna_child | sea_group_three_fairies_mirage_raft | evt_sea_group_three_fairies_mirage_raft |
| sea_encounters_v05_05.json | 深海打捞联合 | murasa、nitori、sanae | sea_group_aquatic_salvage_crew | evt_sea_group_aquatic_salvage_crew |
| sea_encounters_v05_06.json | 刀剑拳脚水上阵 | youmu、sakuya、meiling | sea_group_blade_guards_sparring | evt_sea_group_blade_guards_sparring |
| sea_encounters_v05_06.json | 捣蛋三人翻船局 | seija、tewi、koishi | sea_group_chaos_pranksters_flip | evt_sea_group_chaos_pranksters_flip |
| sea_encounters_v05_06.json | 异变巡海三人组 | reimu、marisa、sanae | sea_group_incident_resolvers_patrol | evt_sea_group_incident_resolvers_patrol |
| sea_encounters_v05_06.json | 海上流动大书库 | patchouli、alice、koakuma、marisa | sea_group_magicians_floating_library | evt_sea_group_magicians_floating_library |
| sea_encounters_v05_06.json | 月影小夜三重奏 | lunasa_prismriver、reisen、luna_child | sea_group_moon_trio_lunar_serenade | evt_sea_group_moon_trio_lunar_serenade |
| sea_encounters_v05_07.json | 夜行屋台漂流船 | rumia、mystia、wriggle | sea_group_nocturnal_yokai_drift | evt_sea_group_nocturnal_yokai_drift |
| sea_encounters_v05_07.json | 星光即兴合奏舟 | marisa、lyrica_prismriver、star_sapphire | sea_group_star_trio_starlight_jam | evt_sea_group_star_trio_starlight_jam |
| sea_encounters_v05_07.json | 日月星六重奏舰 | lunasa_prismriver、luna_child、merlin_prismriver、sunny_milk、lyrica_prismriver、star_sapphire | sea_group_sun_moon_star_sextet | evt_sea_group_sun_moon_star_sextet |
| sea_encounters_v05_07.json | 烈阳三重奏号角 | sunny_milk、merlin_prismriver、utsuho | sea_group_sun_trio_solar_fanfare | evt_sea_group_sun_trio_solar_fanfare |
| sea_encounters_v05_07.json | 双猫冰鱼大丰收 | cirno、daiyousei、chen、orin | sea_group_cat_duo_fishing_frenzy | evt_sea_group_cat_duo_fishing_frenzy |
| sea_encounters_v05_08.json | 地灵永远海上茶 | satori、koishi、tewi、reisen | sea_group_chireiden_eientei_tea | evt_sea_group_chireiden_eientei_tea |
| sea_encounters_v05_08.json | 幽灵船长护航队 | murasa、merlin_prismriver、lyrica_prismriver、mystia | sea_group_ghost_captain_convoy | evt_sea_group_ghost_captain_convoy |
| sea_encounters_v05_08.json | 河童明轮试航记 | wriggle、marisa、sunny_milk、nitori | sea_group_kappa_paddlewheel_test | evt_sea_group_kappa_paddlewheel_test |
| sea_encounters_v05_08.json | 书库海上大搬家 | patchouli、seija、koakuma、alice | sea_group_library_sea_relocation | evt_sea_group_library_sea_relocation |
| sea_encounters_v05_08.json | 绯冥赤月画舫 | lunasa_prismriver、youmu、remilia、flandre | sea_group_scarlet_nether_moonview | evt_sea_group_scarlet_nether_moonview |
| sea_encounters_v05_09.json | 六杰星环浮筏 | sakuya、youmu、sanae、marisa、reimu、reisen | sea_group_six_heroines_radial_raft | evt_sea_group_six_heroines_radial_raft |
| sea_encounters_v05_09.json | 冬春浪线拉锯战 | letty_whiterock、cirno、lily_white、eternity_larva | sea_group_winter_spring_tug | evt_sea_group_winter_spring_tug |
| sea_encounters_v05_17.json | 三妖精霜门拱 | daiyousei、cirno、letty_whiterock | sea_enc_daiyousei_cirno_letty_frost_arch | evt_enc_daiyousei_cirno_letty_frost_arch |
| sea_encounters_v05_21.json | 海上夜市三摊主 | mystia、marisa、nitori | sea_enc_mystia_marisa_nitori_night_market_boat | evt_enc_mystia_marisa_nitori_night_market_boat |
| sea_encounters_v05_22.json | 雾夜骚灵乐艇 | lunasa_prismriver、merlin_prismriver、lyrica_prismriver | sea_enc_prismriver_fog_concert_boat | evt_enc_prismriver_fog_concert_boat |
| sea_encounters_v05_22.json | 拂晓彩拱迎船 | reimu、daiyousei、lily_white、wriggle | sea_enc_reimu_daiyousei_lily_wriggle_dawn_arch | evt_enc_reimu_daiyousei_lily_wriggle_dawn_arch |
| sea_encounters_v05_23.json | 夜雾浮灯三小只 | rumia、mystia、wriggle | sea_enc_rumia_mystia_wriggle_night_buoy | evt_enc_rumia_mystia_wriggle_night_buoy |
| sea_encounters_v05_25.json | 彩虹暗礁三重警 | sunny_milk、luna_child、star_sapphire | sea_enc_sunny_luna_star_rainbow_reef | evt_enc_sunny_luna_star_rainbow_reef |

## 五　导出与复核记录

在原仓运行 tools/export_rosetta.py，禁写 Python 字节码。脚本第 726 行原有标签查询，为遵守命令禁令，仅在进程内将该只读查询等价转为 git for-each-ref --points-at=HEAD --format=%(refname:strip=2) refs/tags，未改脚本。导出原始输出如下。

```
docs/ROSETTA_SNAPSHOT.md: 479 行, 151364 字节, 147.82 KB
docs/EVENTS_INDEX.tsv: 677 行, 152841 字节, 149.26 KB
summary: crews=35 evolutions=35 synergies=47 facilities=53 events=676 artworks=133 test_scenes=82 anomalies=0
```

索引去表头后 676 行，ID 与工作树逐一相同。以下 SHA256 取实际落盘字节。

| 文件 | SHA256 |
| --- | --- |
| docs/ROSETTA_SNAPSHOT.md | 5b5fd2c1804b59e105c1b57617e644a8f8db0872cac24b83c1aafc36c72f8843 |
| docs/EVENTS_INDEX.tsv | d09726acb8e3fb1748fea60de8465a0f6456cbcca757978c2d20ba3b2c143123 |

基线分支 `v0.5-crew-and-events`，HEAD `77be66187d606026e0c14e414e3d886c92175814`。开工已有 74 条 git status -s 记录，含未提交的产线、测试及文档。盘面按工作树统计，29C 包以测试指定路径识别，未虚构合入提交。未启动 Godot、未执行导入或测试、未读取正式存档。82 为静态发现的测试数。

### 收尾 git status -s 原始输出

与开工记录逐行比对，新增状态只有以上两份导出文件和本报告。其余为开工前已有。

```text
 M assets/fonts/touhouark_kai_medium.ttf
 M assets/fonts/touhouark_serif_bold.otf
 M assets/fonts/touhouark_serif_regular.otf
 M assets/fonts/touhouark_serif_semibold.otf
 M assets/sprites/events/special/evt_crew_flandre_arrival.png
 M assets/sprites/events/special/evt_crew_koishi_arrival.png
 M assets/sprites/events/special/evt_crew_marisa_arrival.png
 M assets/sprites/events/special/evt_crew_murasa_arrival.png
 M assets/sprites/events/special/evt_crew_nitori_arrival.png
 M assets/sprites/events/special/evt_crew_orin_arrival.png
 M assets/sprites/events/special/evt_crew_reisen_arrival.png
 M assets/sprites/events/special/evt_crew_remilia_arrival.png
 M assets/sprites/events/special/evt_crew_sanae_arrival.png
 M assets/sprites/events/special/evt_crew_satori_arrival.png
 M assets/sprites/events/special/evt_crew_youmu_arrival.png
 M core/event_card_registry.gd
 M core/event_pool_balancer.gd
 M core/event_system.gd
 M data/art_manifest.json
 M data/crew/daiyousei.json
 M docs/EVENTS_INDEX.tsv
 M docs/ROSETTA_SNAPSHOT.md
 M tests/test_baton10c_rich_ledger_selfcheck.gd
 M tests/test_baton13_release_readiness_selfcheck.gd
 M tests/test_baton15_balance_waterpower_selfcheck.gd
 M tests/test_baton23_5_ux_polish_selfcheck.gd
 M tests/test_baton23_curation_visitors_selfcheck.gd
 M tests/test_baton24_7_ladder_hazards_hygiene_selfcheck.gd
 M tests/test_baton24_8_ukiyoe_ui_investigation_selfcheck.gd
 M tests/test_baton25a_cg_weather_events_selfcheck.gd
 M tests/test_baton25c_duo_dispatch_events_selfcheck.gd
 M tests/test_baton26a_hull_tiers_selfcheck.gd
 M tests/test_baton26b_fortress_workshop_selfcheck.gd
 M tests/test_baton26c_weather_vfx_selfcheck.gd
 M tests/test_baton27_v05_event_skeleton_selfcheck.gd
 M tests/test_baton28a_v05_polish_and_caps_selfcheck.gd
 M tests/test_baton28b_35crew_synergies_merge_selfcheck.gd
 M tests/test_baton7a_crew_sig_merge_selfcheck.gd
 M tests/test_baton7b_events_merge_selfcheck.gd
 M tests/test_m3_events_selfcheck.gd
 M tests/test_v011_rc1_selfcheck.gd
 M tests/test_wave2_content_merge_selfcheck.gd
?? assets/sprites/events/dispatch_duo/v05/
?? assets/sprites/events/recycled/
?? assets/sprites/events/sea_encounters_v05/
?? assets/sprites/events/ship_daily_v05/
?? data/events/day_start/crew_daily_v05/
?? data/events/day_start/sea_encounters/
?? data/events/dispatch_duo/dispatch_duo_v05_01.json
?? data/events/dispatch_duo/dispatch_duo_v05_02.json
?? data/events/dispatch_duo/dispatch_duo_v05_03.json
?? data/events/dispatch_duo/dispatch_duo_v05_04.json
?? data/events/dispatch_duo/dispatch_duo_v05_05.json
?? data/events/dispatch_duo/dispatch_duo_v05_06.json
?? data/events/dispatch_duo/dispatch_duo_v05_07.json
?? data/events/dispatch_duo/dispatch_duo_v05_08.json
?? data/events/dispatch_duo/dispatch_duo_v05_09.json
?? data/events/dispatch_duo/dispatch_duo_v05_10.json
?? data/events/dispatch_duo/dispatch_duo_v05_11.json
?? data/events/dispatch_duo/dispatch_duo_v05_12.json
?? data/events/dispatch_duo/dispatch_duo_v05_13.json
?? data/events/dispatch_duo/dispatch_duo_v05_14.json
?? data/events/dispatch_duo/dispatch_duo_v05_15.json
?? data/events/dispatch_duo/dispatch_duo_v05_16.json
?? data/events/dispatch_duo/dispatch_duo_v05_17.json
?? data/events/dispatch_duo/dispatch_duo_v05_18.json
?? data/events/dispatch_duo/dispatch_duo_v05_19.json
?? data/events/dispatch_duo/dispatch_duo_v05_20.json
?? data/events/dispatch_duo/dispatch_duo_v05_21.json
?? docs/v05_event_art_inventory.md
?? docs/v05_legacy_debt_audit.md
?? tests/test_baton29a_recycled_and_duo_selfcheck.gd
?? tests/test_baton29a_recycled_and_duo_selfcheck.tscn
?? tests/test_baton29b_ship_daily_strategy_b_selfcheck.gd
?? tests/test_baton29b_ship_daily_strategy_b_selfcheck.tscn
?? tests/test_baton29c_sea_encounters_and_fonts_selfcheck.gd
?? tests/test_baton29c_sea_encounters_and_fonts_selfcheck.tscn
```
