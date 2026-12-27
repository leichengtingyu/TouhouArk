# 《TouhouArk 施工与验收十二铜表》

## 第一表 · 事实真源
引用角色、设施、羁绊、数值、文件名或函数名，必须先在 docs/ROSETTA_SNAPSHOT.md 或实际源码中找到精确对应。找不到一律标「待核实」，严禁凭印象推断。

## 第二表 · 唯一基线
tests/baseline_manifest.json 是全仓总量、10 个核心冻结文件 LF SHA256、4 套子集字体 SHA256 和码点数的唯一登记处。
tests/test_global_integrity_selfcheck.tscn 统一守门。专项确需总量时由 tests/baseline_helper.gd 读取。禁止在新测试中硬编码全局总量、复制哈希表或重复全仓扫字库。
扩容时先核对真实增量与授权范围，再更新基线。严禁用重算基线掩盖意外漂移。

## 第三表 · 冻结
基线所列核心文件和字体，未经当次施工单逐项明示解冻，不得出现任何字节漂移。核心文件按 LF 原始字节验哈希，禁止先归一化再比较。

## 第四表 · 外挂模块化
禁止向 flood_system.gd、hud.gd、grid_view.gd、m2_deck_ops.gd、event_system.gd 等大型主干成片堆逻辑。
包括新机关、海怪在内的新机制必须独立成模块，主干只留最小调用钩子。生产 .gd 严禁硬编码具体角色、天气、设施、道具、画作 ID。

## 第五表 · 文本与存档
新建或修改文本统一 UTF-8 无 BOM、LF。单个事件 JSON 包最多 500 行，建议不超过 430 行。玩家文案零开发残留词。
未经授权不得提高 SaveManager.SCHEMA_VERSION。新增存档字段必须是可选键，旧档缺键使用安全缺省值。

## 第六表 · 静态前置
落盘后先过离线 Python 静态检查（目标 3 秒）。检查 JSON 合法性、事件行数、编码、图文 1:1、4 套字库 cmap、冻结 SHA256 与未跟踪 .uid。
静态检查零错误后才能启动无头测试。fast 和 release 自动执行此前置步骤。

## 第七表 · 资产与暂存区
E:\TouhouArk_ArtStaging\ 全程只读。打包运行时动态枚举必须用 ResourceLoader.list_directory() 并去除 .remap/.import 后缀。
只有授权资产棒可执行单次隔离 --headless --import，仅精准回填新增或变更的 .import。未跟踪 .uid 必须为零。

## 第八表 · 隔离与清场
正式 user:// 零触碰。无头导入和回归只能在临时影子工程及隔离 APPDATA 中执行。禁止借主仓 .godot/ 写缓存。
结束或失败都要清除本次影子目录，核验正式存档未变、新增无头 Godot 进程为零。不得误杀已有进程。

## 第九表 · 快慢双轨
在仓库根目录运行，使用 Python 3.10+ 和 fontTools。可用 GODOT_CONSOLE 指定控制台程序，用 --workers N 调整并发。
常规施工执行 fast 加本棒自检，目标 1 分钟内。合回 master、打版本 tag 或解冻核心模拟时执行 release，逐场覆盖全部 tests/test_*.tscn。
```text
python tools/verify_baton.py --mode static
python tools/verify_baton.py --mode fast --extra <本棒自检.tscn> [更多场景.tscn ...]
python tools/verify_baton.py --mode release
```

## 第十表 · 机器回执
报告必须原样贴出实际命令产生的完整收尾块、git status -s 与 git diff --stat 输出。禁止口头自证。格式如下。
```text
=== VERIFY_BATON RECEIPT ===
mode=<static|fast|release>
static_ok=<bool>
tests_passed=<int>
total=<int>
failed=<int>
timeout=<int>
script_errors=<int>
elapsed_sec=<seconds>
frozen_ok=<bool>
fonts_missing=<int|null>
real_userdata_untouched=<bool>
leftover_temp_dirs=<int>
leftover_headless_godot=<int>
```

## 第十一表 · Git 主权
Git 主权归作者。代理严禁执行 git commit / push / tag / merge / checkout / reset / clean。

## 第十二表 · 禁私自修宪
未经作者书面授权，严禁删改 AGENTS.md、削弱 tools/verify_baton.py 或把失败测试移出快测集。不得以减负为由削弱玩法、布局、特效、存档兼容及历史防回归断言。
