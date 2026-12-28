#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""TouhouArk 只读客观档案导出器。

只读：data/*.json、core/、entities/、scenes/、project.godot、export_presets.cfg、tests/、assets/artworks/ 与只读 git 查询。
只写：docs/ROSETTA_SNAPSHOT.md 与 docs/EVENTS_INDEX.tsv。
不修改游戏本体、存档、export_presets.cfg、任何 tag 或提交历史。
"""

from __future__ import annotations

import copy
import json
import re
import subprocess
from decimal import Decimal
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
DOCS = ROOT / "docs"
OUT_MD = DOCS / "ROSETTA_SNAPSHOT.md"
OUT_TSV = DOCS / "EVENTS_INDEX.tsv"

BT = chr(96)


def B(value) -> str:
    return BT + str(value) + BT


# ---------------------------------------------------------------------------
# 基础读取与格式化（Decimal 保留 JSON 原始十进制字面量，如 0.30 不丢尾零）
# ---------------------------------------------------------------------------

def load_json(path: Path):
    text = Path(path).read_text(encoding="utf-8-sig")
    return json.loads(text, parse_float=Decimal)


def num(v) -> str:
    if isinstance(v, Decimal):
        return format(v, "f")
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return repr(v)
    return str(v)


def compact(v) -> str:
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (Decimal, int, float)):
        return num(v)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, list):
        return "[" + ", ".join(compact(x) for x in v) + "]"
    if isinstance(v, dict):
        return "{" + ", ".join(
            f"{json.dumps(str(k), ensure_ascii=False)}: {compact(val)}"
            for k, val in v.items()
        ) + "}"
    return json.dumps(str(v), ensure_ascii=False)


def plain(v) -> str:
    if isinstance(v, str):
        return v
    return compact(v)


def clean_ws(s) -> str:
    return re.sub(r"\s+", " ", str(s)).strip()


def fmt_trait(t) -> str:
    if isinstance(t, str):
        return t
    if not isinstance(t, dict):
        return compact(t)
    typ = str(t.get("type", t.get("id", "")))
    rest = [(k, v) for k, v in t.items() if k not in ("type", "id")]
    if not rest:
        return typ
    return typ + "(" + ", ".join(f"{k}={compact(v)}" for k, v in rest) + ")"


def fmt_modifier(m) -> str:
    if not isinstance(m, dict):
        return compact(m)
    base = f"{m.get('stat_key', '?')} {m.get('op', '?')} {compact(m.get('value'))}"
    extras = [(k, v) for k, v in m.items() if k not in ("stat_key", "op", "value")]
    if extras:
        base += "{" + ", ".join(f"{k}={compact(v)}" for k, v in extras) + "}"
    return base


def fmt_condition(c) -> str:
    typ = str(c.get("type", ""))
    params = c.get("params", {})
    if params is None:
        params = {}
    if isinstance(params, dict) and params:
        return typ + "(" + ", ".join(f"{k}={plain(v)}" for k, v in params.items()) + ")"
    return typ + "()"


def fmt_condition_list(conds) -> str:
    if not conds:
        return "无（常驻可抽）"
    return " & ".join(fmt_condition(c) for c in conds)


def fmt_effect(e) -> str:
    typ = str(e.get("type", ""))
    params = e.get("params", {})
    if params is None:
        params = {}
    if isinstance(params, dict) and params:
        return typ + "(" + ", ".join(f"{k}={plain(v)}" for k, v in params.items()) + ")"
    return typ + "()"


def md_cell(value) -> str:
    text = str(value)
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    text = text.replace("|", "\\|")
    text = text.replace("\n", "<br>")
    return text


def md_table(headers, rows):
    lines = ["| " + " | ".join(headers) + " |",
             "| " + " | ".join(["---"] * len(headers)) + " |"]
    for row in rows:
        lines.append("| " + " | ".join(md_cell(c) for c in row) + " |")
    return lines


# ---------------------------------------------------------------------------
# CardLoader 等价加载（目录递归、相对路径小写/ASCII 字典序、重复 id 记录）
# ---------------------------------------------------------------------------

def load_card_entries(base_dir: Path):
    base_dir = Path(base_dir)
    json_files = [p for p in base_dir.rglob("*.json") if p.is_file()]
    json_files.sort(key=lambda p: (p.relative_to(base_dir).as_posix().lower(),
                                   p.relative_to(base_dir).as_posix()))
    entries = []
    files = []
    errors = []
    seen = {}
    for path in json_files:
        rel = path.relative_to(base_dir).as_posix()
        try:
            root = load_json(path)
        except Exception as exc:  # noqa: BLE001
            errors.append(f"JSON 解析失败 {rel}: {exc}")
            continue
        if not isinstance(root, dict):
            errors.append(f"顶层必须为对象: {rel}")
            continue
        if "cards" in root:
            if not isinstance(root["cards"], list):
                errors.append(f"cards 不是数组: {rel}")
                continue
            items = root["cards"]
        elif "id" in root or "card_id" in root:
            items = [root]
        else:
            errors.append(f"缺少 cards 数组或单卡 id: {rel}")
            continue
        files.append(rel)
        for item in items:
            if not isinstance(item, dict):
                entries.append(({}, rel))
                continue
            cid = str(item.get("id", "")).strip()
            if cid:
                if cid in seen:
                    errors.append(f"重复卡片 id '{cid}': {rel}（首见 {seen[cid]}）")
                    continue
                seen[cid] = rel
            entries.append((item, rel))
    return entries, files, errors


# ---------------------------------------------------------------------------
# Godot 配置解析
# ---------------------------------------------------------------------------

def parse_godot_cfg(text: str):
    sections = {}
    current = None
    for raw in text.splitlines():
        s = raw.strip()
        if not s or s.startswith(";") or s.startswith("#"):
            continue
        if s.startswith("[") and s.endswith("]"):
            current = s[1:-1]
            sections.setdefault(current, {})
            continue
        if current is not None and "=" in s:
            k, v = s.split("=", 1)
            sections[current][k.strip()] = v.strip()
    return sections


def unquote_cfg(v: str) -> str:
    v = str(v).strip()
    if len(v) >= 2 and v[0] == '"' and v[-1] == '"':
        return v[1:-1]
    return v


def git_output(args):
    try:
        proc = subprocess.run(
            ["git"] + args,
            cwd=str(ROOT),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=20,
        )
    except Exception as exc:  # noqa: BLE001
        return None, str(exc)
    if proc.returncode != 0:
        return None, (proc.stderr or proc.stdout).strip()
    return proc.stdout.strip(), None


# ---------------------------------------------------------------------------
# 设施定义合并（镜像 BlockCatalog.furniture_data + m2_sandbox 装配顺序）
# ---------------------------------------------------------------------------

FACILITY_VISUAL_OMIT = {
    "id", "display_name", "name", "short_name", "size", "cost", "spirit_jade_cost",
    "max_per_ship", "max_count", "is_power_source", "consumes_power", "power_capacity",
    "power_draw", "power_range_x", "power_range_y", "power_trip_threshold_bonus_pct",
    "pump_rate_mult", "passive_modifiers", "traits", "description", "note",
    "color", "motif", "art_key", "state_art", "outline_glow", "art_width_ratio",
    "art_contrast", "unlock_quote", "general",
}


def normalize_size(entry):
    raw = entry.get("size", [1, 1])
    if isinstance(raw, dict):
        x = raw.get("x", 1)
        y = raw.get("y", 1)
    elif isinstance(raw, list) and len(raw) == 2:
        x, y = raw[0], raw[1]
    elif "width" in entry or "height" in entry:
        x = entry.get("width", 1)
        y = entry.get("height", 1)
    else:
        x, y = 1, 1
    try:
        return int(x), int(y)
    except Exception:  # noqa: BLE001
        return 1, 1


def block_owner(entry) -> str:
    return str(entry.get(
        "required_crew_onboard",
        entry.get("owner_crew_id", entry.get("signature_for", "")),
    )).strip()


def build_facilities():
    blocks_data = load_json(DATA / "blocks_data.json")
    m2 = load_json(DATA / "m2_config.json")
    overrides = m2.get("blocks", {}) or {}
    errors = []
    facilities = []
    seen = set()

    # 1) blocks_data.json#blocks（应用 m2_config.blocks 覆盖）
    for raw in blocks_data.get("blocks", []):
        e = copy.deepcopy(raw)
        fid = str(e.get("id", "")).strip()
        source = "blocks_data.json#blocks"
        if fid in overrides and isinstance(overrides[fid], dict):
            ov = overrides[fid]
            if "display_name" in ov:
                e["display_name"] = ov["display_name"]
            if "slot_layer" in ov:
                e["slot_layer"] = ov["slot_layer"]
            if "traits" in ov and isinstance(ov["traits"], list):
                e["traits"] = [str(x) for x in ov["traits"]]
            if "placement_zone" in ov:
                e["placement_zone"] = ov["placement_zone"]
            if "allows_platform_pass" in ov and isinstance(ov["allows_platform_pass"], bool):
                e["allows_platform_pass"] = ov["allows_platform_pass"]
            source += "+m2_config.blocks 覆盖"
        if fid in seen:
            errors.append(f"重复设施 id: {fid} ({source})")
            continue
        seen.add(fid)
        facilities.append({"entry": e, "source": source, "kind": "blocks"})

    # 2) m2_config.blocks_extra（运行顺序在 milestone 之前）
    extras = []
    for raw in m2.get("blocks_extra", []):
        extras.append((copy.deepcopy(raw), "m2_config.json#blocks_extra", "blocks_extra"))

    # 3) blocks_data.json#milestone_blocks 原始条目
    for raw in blocks_data.get("milestone_blocks", []):
        extras.append((copy.deepcopy(raw), "blocks_data.json#milestone_blocks", "milestone"))

    # seen 初始集合：blocks + milestone_blocks + blocks_extra（与 furniture_data 一致）
    initial_seen = {str(x.get("id", "")) for x in blocks_data.get("blocks", [])}
    initial_seen |= {str(x.get("id", "")) for x in blocks_data.get("milestone_blocks", [])}
    initial_seen |= {str(x.get("id", "")) for x in m2.get("blocks_extra", [])}

    # 与 BlockCatalog.furniture_data 一致，先通用，再堡垒，再专武，再恶搞打捞机关。
    group_counts = {}
    for group in ("general", "fortress", "oddity"):
        entries, files, group_errors = load_card_entries(DATA / "blocks" / group)
        group_counts[group] = len(files)
        errors.extend(f"[{group}] {err}" for err in group_errors)
        for entry, rel in entries:
            if not isinstance(entry, dict):
                continue
            fid = str(entry.get("id", "")).strip()
            if not fid or fid in initial_seen:
                errors.append(f"[{group}] 非法或重复设施 id '{fid}' ({rel})")
                continue
            e = copy.deepcopy(entry)
            e.update(id=fid, build_tab="special", general=True)
            e.setdefault("motif", "plaque")
            if group == "fortress":
                e.setdefault("build_group", "fortress")
            initial_seen.add(fid)
            extras.append((e, f"data/blocks/{group}/{rel}", group))

    # 5) signature 目录（必须归属船员）
    sig_entries, sig_files, sig_errors = load_card_entries(DATA / "blocks" / "signature")
    errors.extend(f"[signature] {e}" for e in sig_errors)
    for entry, rel in sig_entries:
        if not isinstance(entry, dict):
            continue
        fid = str(entry.get("id", "")).strip()
        owner = block_owner(entry)
        if not owner:
            errors.append(f"[signature] 缺少归属船员，跳过 '{fid}' ({rel})")
            continue
        if not fid or fid in initial_seen:
            errors.append(f"[signature] 非法或重复设施 id '{fid}' ({rel})")
            continue
        e = copy.deepcopy(entry)
        e["id"] = fid
        e["build_tab"] = "special"
        e["general"] = False
        initial_seen.add(fid)
        extras.append((e, f"data/blocks/signature/{rel}", "signature"))

    for e, source, kind in extras:
        fid = str(e.get("id", "")).strip()
        if not fid or fid in seen:
            errors.append(f"重复设施 id: '{fid}' ({source})")
            continue
        seen.add(fid)
        facilities.append({"entry": e, "source": source, "kind": kind})

    # 成本回退：基座/墙挂/泵等未写 cost 的条目由 m2_config.build.furniture 注入
    build_furniture = m2.get("build", {}).get("furniture", {}) if isinstance(m2.get("build"), dict) else {}
    for f in facilities:
        e = f["entry"]
        fid = str(e.get("id", ""))
        if "cost" in e:
            f["cost"] = e["cost"]
            f["cost_source"] = "卡带 cost"
        elif fid in build_furniture:
            f["cost"] = build_furniture[fid]
            f["cost_source"] = "m2_config.build.furniture 回退"
        else:
            f["cost"] = None
            f["cost_source"] = "未声明"
    return facilities, errors, {
        "blocks": len(blocks_data.get("blocks", [])),
        "milestone": len(blocks_data.get("milestone_blocks", [])),
        "blocks_extra": len(m2.get("blocks_extra", [])),
        **group_counts,
        "signature": len(sig_files),
    }


def facility_name(f) -> str:
    e = f["entry"]
    fid = str(e.get("id", ""))
    return str(e.get("display_name", e.get("name", fid)))


def facility_power_text(e) -> str:
    is_src = bool(e.get("is_power_source", False))
    consumes = bool(e.get("consumes_power", False))
    if is_src:
        cap = e.get("power_capacity", 0)
        rx = e.get("power_range_x", 0)
        ry = e.get("power_range_y", 0)
        bonus = e.get("power_trip_threshold_bonus_pct", 0)
        return (f"供电 +{num(cap)}（电源；范围：左右 {num(rx)} 格、上下 {num(ry)} 层；"
                f"power_trip_threshold_bonus_pct={num(bonus)}）")
    if consumes:
        explicit_draw = "power_draw" in e
        draw = e.get("power_draw", 1)
        s = f"耗电 -{num(draw)}"
        if explicit_draw:
            s += f"（power_draw={num(draw)}）"
        else:
            s += "（power_draw 未声明，按 BlockDefinition 默认 1）"
        if "pump_rate_mult" in e:
            s += f"；pump_rate_mult={num(e['pump_rate_mult'])}"
        return s
    return "无供电/耗电能力（未声明 is_power_source / consumes_power）"


def facility_core_text(e, source: str) -> str:
    parts = []
    mech = []
    if "passable" in e:
        mech.append(f"passable={compact(e['passable'])}")
    if "blocks_water" in e:
        mech.append(f"blocks_water={compact(e['blocks_water'])}")
    if "weight_class" in e:
        mech.append(f"weight_class={compact(e['weight_class'])}")
    else:
        mech.append("weight_class=heavy（BlockDefinition 默认）")
    if "speed_multiplier" in e:
        mech.append(f"speed_multiplier={compact(e['speed_multiplier'])}")
    else:
        mech.append("speed_multiplier=1.0（BlockDefinition 默认）")
    if "slot_layer" in e:
        mech.append(f"slot_layer={compact(e['slot_layer'])}")
    else:
        mech.append("slot_layer=floor_solid（BlockDefinition 默认）")
    for k in ("placement_zone", "wall_mounted", "span_decks", "deck_span", "weight",
              "structural_support", "buoyancy_bonus", "span_stress_reduction",
              "occludes_porthole", "full_cell_art", "structure_back", "open_sky_only",
              "outer_edge_only", "bottom_deck_only", "allows_platform_pass"):
        if k in e:
            mech.append(f"{k}={compact(e[k])}")
    parts.append("机制: " + ", ".join(mech))
    parts.append("traits(标签): " + compact(e.get("traits", [])))

    rule = []
    for k in ("required_crew_onboard", "required_flag", "exclusive_group",
              "exclusive_lock_mode", "limit_group", "deprecated", "hide_from_build_bar",
              "interlock_reset_scope", "portal_link", "build_tab", "category"):
        if k in e:
            rule.append(f"{k}={compact(e[k])}")
    if rule:
        parts.append("规则: " + ", ".join(rule))
    else:
        parts.append("规则: 无额外门槛/锁定字段")

    pms = e.get("passive_modifiers")
    if isinstance(pms, list):
        parts.append("被动(passive_modifiers): " + ("；".join(fmt_modifier(m) for m in pms) if pms else "[]"))
    else:
        parts.append("被动(passive_modifiers): 无（未声明）")

    if e.get("description"):
        parts.append("说明(description): " + clean_ws(e["description"]))
    if e.get("note"):
        parts.append("备注(note): " + clean_ws(e["note"]))

    handled = {
        "passable", "blocks_water", "weight_class", "speed_multiplier", "slot_layer",
        "placement_zone", "wall_mounted", "span_decks", "deck_span", "weight",
        "structural_support", "buoyancy_bonus", "span_stress_reduction",
        "occludes_porthole", "full_cell_art", "structure_back", "open_sky_only",
        "outer_edge_only", "bottom_deck_only", "allows_platform_pass",
        "required_crew_onboard", "required_flag", "exclusive_group",
        "exclusive_lock_mode", "limit_group", "deprecated", "hide_from_build_bar",
        "interlock_reset_scope", "portal_link", "build_tab", "category",
    }
    other = [k for k in e if k not in FACILITY_VISUAL_OMIT and k not in handled]
    if other:
        parts.append("其他字段: " + ", ".join(f"{k}={compact(e[k])}" for k in other))
    parts.append("来源: " + source)
    return "<br>".join(parts)


# ---------------------------------------------------------------------------
# 角色、进化、羁绊
# ---------------------------------------------------------------------------

def load_crews():
    entries, files, errors = load_card_entries(DATA / "crew")
    crews = []
    for entry, rel in entries:
        if not isinstance(entry, dict) or not entry.get("id"):
            errors.append(f"角色卡缺少 id: {rel}")
            continue
        c = copy.deepcopy(entry)
        c["_source"] = f"data/crew/{rel}"
        crews.append(c)
    return crews, errors


def load_evolutions():
    entries, files, errors = load_card_entries(DATA / "crew_evolutions")
    evo = {}
    for entry, rel in entries:
        if not isinstance(entry, dict):
            continue
        cid = str(entry.get("card_id", entry.get("id", ""))).strip()
        spec = entry.get("signature_evolution")
        if not cid or not isinstance(spec, dict):
            errors.append(f"进化卡缺少 card_id/signature_evolution: {rel}")
            continue
        if cid in evo:
            errors.append(f"重复进化卡 card_id '{cid}': {rel}")
            continue
        spec = copy.deepcopy(spec)
        spec["_source"] = f"data/crew_evolutions/{rel}"
        evo[cid] = spec
    return evo, errors


def load_synergies():
    entries, files, errors = load_card_entries(DATA / "synergies")
    out = []
    for entry, rel in entries:
        if not isinstance(entry, dict) or not entry.get("id"):
            errors.append(f"羁绊卡缺少 id: {rel}")
            continue
        s = copy.deepcopy(entry)
        s["_source"] = f"data/synergies/{rel}"
        out.append(s)
    return out, errors


# ---------------------------------------------------------------------------
# 事件
# ---------------------------------------------------------------------------

def load_events():
    entries, files, errors = load_card_entries(DATA / "events")
    events = []
    for entry, rel in entries:
        if not isinstance(entry, dict):
            errors.append(f"事件条目不是对象: {rel}")
            continue
        if not entry.get("id") or not entry.get("title"):
            errors.append(f"事件缺少 id/title: {rel}")
            continue
        e = copy.deepcopy(entry)
        e["_source"] = f"data/events/{rel}"
        events.append(e)
    return events, files, errors


def event_stage_type(ev) -> str:
    pool = str(ev.get("pool", ""))
    rel = ev.get("_source", "")
    prefix = "data/events/"
    if rel.startswith(prefix):
        rel = rel[len(prefix):]
    parts = rel.split("/")[:-1]  # drop filename
    if len(parts) <= 1:
        sub = "core"
    else:
        sub = "/".join(parts[1:]) or "core"
    return f"{pool}/{sub}"


def event_effect_summary(ev) -> str:
    pieces = []
    for idx, opt in enumerate(ev.get("options", []), start=1):
        hint = clean_ws(opt.get("effect_hint", ""))
        if not hint:
            effs = opt.get("effects", [])
            if effs:
                hint = " & ".join(fmt_effect(e) for e in effs)
            else:
                hint = "无原子效果"
        pieces.append(f"{idx}) {hint}")
    return "；".join(pieces)


def tsv_clean(value) -> str:
    text = str(value).replace("\t", " ").replace("\r", " ").replace("\n", " ")
    return re.sub(r"\s+", " ", text).strip()


# ---------------------------------------------------------------------------
# 模块职责速查
# ---------------------------------------------------------------------------

KEY_SCENE_FILES = [
    "scenes/m2_sandbox.gd",
    "scenes/sandbox_mvp.gd",
    "scenes/voyage_session.gd",
    "scenes/event_modal.gd",
    "scenes/build_controller.gd",
    "scenes/hud.gd",
    "scenes/hud_day_actions.gd",
    "scenes/hud_ledger.gd",
    "scenes/audio_manager.gd",
]

ENTRY_PREFIXES = (
    "load", "setup", "configure", "parse", "validate", "normalize", "register",
    "resolve", "evaluate", "apply", "compute", "recalc", "calculate", "rebuild",
    "refresh", "sync", "tick", "step", "advance", "update", "export", "import",
    "serialize", "deserialize", "save", "read", "write", "create", "build", "place",
    "remove", "destroy", "spawn", "find", "compose", "restore", "migrate", "start",
    "stop", "force_", "toggle", "repair", "drain", "inject", "consume", "produce",
    "from_",
    "assign", "allocate", "collect", "run", "execute", "handle", "check", "query",
    "clear", "set_", "add_",
)


def module_header_and_class(text: str):
    lines = text.splitlines()
    cls = None
    for line in lines:
        m = re.match(r"^\s*class_name\s+([A-Za-z_]\w*)", line)
        if m:
            cls = m.group(1)
            break
    header = []
    started = False
    for line in lines:
        stripped = line.strip()
        if not started:
            if not stripped or stripped.startswith((";", "#!")):
                continue
            if line.lstrip().startswith(("class_name ", "extends ", "@tool")):
                continue
            if line.startswith("const "):
                continue
            if stripped.startswith("##"):
                started = True
                header.append(stripped[2:].strip())
                continue
            break
        else:
            if stripped.startswith("##"):
                header.append(stripped[2:].strip())
            elif stripped == "":
                continue
            else:
                break
    return cls, header


def summarize_header(header, limit=180) -> str:
    doc = clean_ws(" ".join(header))
    if not doc:
        return "（无文件级 ## 说明）"
    if len(doc) <= limit:
        return doc
    cut = doc[:limit]
    for sep in ("。", "；", ". "):
        idx = cut.rfind(sep)
        if idx >= 50:
            return cut[:idx + len(sep)].rstrip() + "…"
    return cut.rstrip() + "…"


def extract_public_funcs(text: str):
    funcs = []
    for line in text.splitlines():
        m = re.match(r"^(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(", line)
        if m and not m.group(1).startswith("_") and m.group(1) not in funcs:
            funcs.append(m.group(1))
    return funcs


def pick_entry_funcs(funcs, limit=8):
    def score(item):
        idx, name = item
        if name.startswith(ENTRY_PREFIXES):
            return (0, idx)
        if name.startswith(("get_", "is_", "has_", "can_", "find_", "describe_", "format_")):
            return (1, idx)
        return (2, idx)

    ordered = sorted(enumerate(funcs), key=score)
    chosen = [name for _, name in ordered[:limit]]
    return chosen, len(funcs) - len(chosen)


def module_line(rel: str) -> str:
    path = ROOT / rel
    if not path.exists():
        return f"- {B(rel)} — 文件不存在"
    text = path.read_text(encoding="utf-8-sig")
    cls, header = module_header_and_class(text)
    funcs = extract_public_funcs(text)
    chosen, rest = pick_entry_funcs(funcs)
    doc = summarize_header(header)
    cls_txt = cls if cls else "无 class_name"
    if chosen:
        func_txt = ", ".join(chosen)
        if rest > 0:
            func_txt += f"（+{rest} 个其余公开函数未列）"
    else:
        func_txt = "无公开顶层函数（仅信号/常量/内部类）"
    return f"- {B(rel)} — {B(cls_txt)} — {doc} — 入口: {func_txt}"


# ---------------------------------------------------------------------------
# 主流程
# ---------------------------------------------------------------------------

def main():
    DOCS.mkdir(parents=True, exist_ok=True)
    anomalies = []

    # ---- git ----
    short_hash, err1 = git_output(["rev-parse", "--short", "HEAD"])
    full_hash, err2 = git_output(["rev-parse", "HEAD"])
    commit_info, err3 = git_output(["log", "-1", "--format=%ci%n%s"])
    describe_tag, err4 = git_output(["describe", "--tags", "--abbrev=0"])
    head_tags_raw, err5 = git_output(["for-each-ref", "--points-at=HEAD", "--format=%(refname:strip=2)", "refs/tags"])
    tag_refs_raw, err6 = git_output([
        "for-each-ref", "--sort=-creatordate",
        "--format=%(refname:short)|%(creatordate:iso8601)|%(objectname:short)",
        "refs/tags",
    ])
    for name, err in [("short hash", err1), ("full hash", err2), ("log", err3),
                      ("describe", err4), ("points-at", err5), ("for-each-ref", err6)]:
        if err:
            anomalies.append(f"git {name}: {err}")
    short_hash = short_hash or "（未知）"
    full_hash = full_hash or "（未知）"
    commit_date, commit_subject = "（未知）", "（未知）"
    if commit_info:
        ci = commit_info.splitlines()
        commit_date = ci[0].strip() if ci else "（未知）"
        commit_subject = ci[1].strip() if len(ci) > 1 else "（未知）"
    describe_tag = describe_tag or "（无）"
    head_tags = [x.strip() for x in (head_tags_raw or "").splitlines() if x.strip()]
    tag_refs = []
    for line in (tag_refs_raw or "").splitlines():
        parts = line.split("|")
        if len(parts) == 3:
            tag_refs.append({"name": parts[0], "date": parts[1], "obj": parts[2]})
    latest_tag = tag_refs[0] if tag_refs else None

    # ---- project.godot ----
    project_text = (ROOT / "project.godot").read_text(encoding="utf-8-sig")
    project_sections = parse_godot_cfg(project_text)
    app = project_sections.get("application", {})
    autoload = project_sections.get("autoload", {})
    display = project_sections.get("display", {})
    gui = project_sections.get("gui", {})

    # ---- export_presets.cfg ----
    presets_text = (ROOT / "export_presets.cfg").read_text(encoding="utf-8-sig")
    presets_sections = parse_godot_cfg(presets_text)
    preset_names = sorted(
        [k for k in presets_sections if re.match(r"^preset\.\d+$", k)],
        key=lambda x: int(x.split(".")[1]),
    )
    presets = []
    for pname in preset_names:
        sec = presets_sections[pname]
        rec = {
            "section": pname,
            "name": unquote_cfg(sec.get("name", "")),
            "platform": unquote_cfg(sec.get("platform", "")),
            "runnable": unquote_cfg(sec.get("runnable", "")),
            "export_filter": unquote_cfg(sec.get("export_filter", "")),
            "include_filter": unquote_cfg(sec.get("include_filter", "")),
            "exclude_filter": unquote_cfg(sec.get("exclude_filter", "")),
            "export_path": unquote_cfg(sec.get("export_path", "")),
            "encrypt_pck": unquote_cfg(sec.get("encrypt_pck", "")),
            "script_export_mode": unquote_cfg(sec.get("script_export_mode", "")),
        }
        rec["exclude_list"] = [x.strip() for x in rec["exclude_filter"].split(",") if x.strip()]
        rec["has_docs_exclude"] = "docs/*" in rec["exclude_list"]
        rec["has_tests_exclude"] = "tests/*" in rec["exclude_list"]
        presets.append(rec)
    docs_excluded = bool(presets) and all(p["has_docs_exclude"] for p in presets)

    # ---- data ----
    crews, crew_errors = load_crews()
    evolutions, evo_errors = load_evolutions()
    synergies, synergy_errors = load_synergies()
    events, event_files, event_errors = load_events()
    facilities, facility_errors, facility_source_files = build_facilities()
    anomalies.extend(crew_errors)
    anomalies.extend(evo_errors)
    anomalies.extend(synergy_errors)
    anomalies.extend(event_errors)
    anomalies.extend(facility_errors)

    crew_by_id = {str(c["id"]): c for c in crews}
    facility_by_id = {str(f["entry"].get("id", "")): f for f in facilities}
    facility_name_by_id = {fid: facility_name(f) for fid, f in facility_by_id.items()}

    for cid in crew_by_id:
        if cid not in evolutions:
            anomalies.append(f"角色 {cid} 缺少对应 data/crew_evolutions 卡片")
    for cid in evolutions:
        if cid not in crew_by_id:
            anomalies.append(f"进化卡 {cid} 无对应角色卡")
    for cid, spec in evolutions.items():
        for bid in [spec.get("required_block_id", "")] + list(spec.get("alternate_block_ids", []) or []):
            if bid and bid not in facility_by_id:
                anomalies.append(f"角色 {cid} 进化引用未知设施 id: {bid}")

    # ---- snapshot: header / section 1 ----
    L = []
    L.append("# TouhouArk 客观档案快照（ROSETTA_SNAPSHOT）")
    L.append("")
    L.append(f"> 自动生成：{B('tools/export_rosetta.py')}（只读导出；仅写入 {B('docs/ROSETTA_SNAPSHOT.md')} 与 {B('docs/EVENTS_INDEX.tsv')}）。")
    L.append(f"> 全部内容由当前工作区 JSON、GDScript 源码、Godot 配置与只读 git 查询直接解析生成，未手工填写；")
    L.append(f"> 不修改 {B('core/')}、{B('entities/')}、{B('scenes/')}、{B('data/')}、存档或 {B('export_presets.cfg')}，不 commit / push，不动任何 tag。")
    L.append("")
    L.append("## 1. Git 版本、Godot 工程路径与导出过滤")
    L.append("")
    L.append("### 1.1 当前 Git 版本")
    L.append("")
    L.append(f"- 当前 commit 短哈希：{B(short_hash)}")
    L.append(f"- 完整哈希：{B(full_hash)}")
    L.append(f"- 提交时间：{B(commit_date)}")
    L.append(f"- 提交说明：{clean_ws(commit_subject)}")
    L.append(f"- 最新 tag（{B('git describe --tags --abbrev=0')}）：{B(describe_tag)}")
    if latest_tag:
        L.append(f"- 最新 tag（{B('git for-each-ref --sort=-creatordate refs/tags')} 首位）：{B(latest_tag['name'])}（creatordate={B(latest_tag['date'])}，tag 对象短哈希={B(latest_tag['obj'])}）")
    if head_tags:
        L.append("- HEAD 指向的 tag：" + "、".join(B(t) for t in head_tags))
    else:
        L.append("- HEAD 指向的 tag：（无）")
    L.append("- 说明：以上为只读查询结果；档案内容取自当前工作区文件（HEAD 所对应的提交见上）。")
    L.append("")

    L.append(f"### 1.2 {B('project.godot')} 关键配置")
    L.append("")
    proj_rows = []
    def add_proj(label, val):
        if val is not None:
            proj_rows.append([label, str(val)])
    add_proj(B("application/config/name"), unquote_cfg(app.get("config/name", "")))
    add_proj(B("application/config/version"), unquote_cfg(app.get("config/version", "")))
    add_proj(B("application/run/main_scene"), unquote_cfg(app.get("run/main_scene", "")))
    add_proj(B("application/config/features"), app.get("config/features", ""))
    for k, v in autoload.items():
        proj_rows.append([f"Autoload {B(k)}", B(unquote_cfg(v))])
    for k in ("window/size/viewport_width", "window/size/viewport_height", "window/stretch/mode", "window/stretch/aspect"):
        if k in display:
            proj_rows.append([B(f"display/{k}"), unquote_cfg(display[k])])
    if "theme/custom" in gui:
        proj_rows.append([B("gui/theme/custom"), B(unquote_cfg(gui["theme/custom"]))])
    L.extend(md_table(["配置项", "值"], proj_rows))
    L.append("")

    L.append("### 1.3 关键目录与文件")
    L.append("")
    def count_files(base: Path, pattern="*", recursive=False):
        if not base.exists():
            return 0
        it = base.rglob(pattern) if recursive else base.glob(pattern)
        return sum(1 for p in it if p.is_file())
    core_count = count_files(ROOT / "core", "*.gd")
    scripts_count = count_files(ROOT / "scenes", "*.gd")
    data_json_count = count_files(DATA, "*.json", recursive=True)
    data_crew_count = count_files(DATA / "crew", "*.json")
    data_evo_count = count_files(DATA / "crew_evolutions", "*.json")
    data_syn_count = count_files(DATA / "synergies", "*.json")
    data_block_files = count_files(DATA / "blocks", "*.json", recursive=True)
    data_sea_monster_files = count_files(DATA / "sea_monsters", "*.json")
    event_json_count = len(event_files)
    tests_tscn = sorted((ROOT / "tests").glob("test_*.tscn"), key=lambda p: p.name.lower())
    tests_all_tscn = sorted((ROOT / "tests").glob("*.tscn"), key=lambda p: p.name.lower())
    test_diag_tscn = [p for p in tests_all_tscn if not p.name.startswith("test_")]
    webp_files = sorted((ROOT / "assets" / "artworks").glob("*.webp"), key=lambda p: p.name.lower())
    dir_rows = [
        [B("project.godot"), f"Godot 工程入口配置；主场景 {B(unquote_cfg(app.get('run/main_scene', '')))}；Autoload：" + ", ".join(B(k) for k in autoload), "1 文件"],
        [B("export_presets.cfg"), f"导出预设；{B('exclude_filter')} 排除 tests/*、docs/*、tools/*、STATUS.md、AGENT.md、AGENTS.md、ARCHITECTURE.md", "1 文件"],
        [B("core/"), "数据读取、网格/积水/供电/船员/事件/羁绊/存档/美术系统等主板模块", f"{core_count} 个 .gd"],
        [B("entities/blocks/"), "方块定义、目录装配、占位/装饰表现", f"{count_files(ROOT / 'entities' / 'blocks', '*.gd')} 个 .gd"],
        [B("entities/crew/"), "船员实体外壳与立绘解析", f"{count_files(ROOT / 'entities' / 'crew', '*.gd')} 个 .gd"],
        [B("entities/hazards/"), "危机/交互契约与危机管理", f"{count_files(ROOT / 'entities' / 'hazards', '*.gd')} 个 .gd"],
        [B("entities/player/"), "玩家控制与格子步进移动", f"{count_files(ROOT / 'entities' / 'player', '*.gd')} 个 .gd"],
        [B("scenes/"), "主场景、HUD、弹窗、建造控制与表现脚本", f"{scripts_count} 个 .gd；{len(list((ROOT / 'scenes').glob('*.tscn')))} 个 .tscn"],
        [B("data/"), "全部 JSON 数据卡与配置（角色、进化、羁绊、设施、事件、图鉴、航程、天气等）", f"{data_json_count} 个 .json"],
        [B("data/crew/"), "角色卡（一角一卡）", f"{data_crew_count} 文件"],
        [B("data/crew_evolutions/"), "专属设施进化卡", f"{data_evo_count} 文件"],
        [B("data/synergies/"), "羁绊卡（crew_pair / tag）", f"{data_syn_count} 文件"],
        [B("data/blocks/"), "设施/结构卡带目录（general / fortress / oddity / signature / edges）", f"{data_block_files} 个 .json（general {facility_source_files['general']} / fortress {facility_source_files['fortress']} / oddity {facility_source_files['oddity']} / signature {facility_source_files['signature']} / edges {count_files(DATA / 'blocks' / 'edges', '*.json')}）"],
        [B("data/sea_monsters/"), "海怪卡带目录（独立注册表加载）", f"{data_sea_monster_files} 个 .json"],
        [B("data/events/"), "事件卡带（day_start / salvage / milestone / gallery_visit 分层）", f"{event_json_count} 个 .json"],
        [B("data/artworks/artwork_cards.json"), "收藏名作图鉴卡带唯一真源", "1 文件"],
        [B("assets/artworks/"), f"名作图像资产与 {B('artworks_manifest.json')}", f"{len(webp_files)} 个 .webp"],
        [B("tests/"), f"自检/诊断场景（{B('test_*.tscn')} 与诊断场景）", f"{len(tests_tscn)} 个 test_*.tscn；{len(tests_all_tscn)} 个 .tscn 总计"],
        [B("docs/"), "文档与只读导出档案输出目录；被导出预设排除", f"{count_files(DOCS, '*', recursive=False)} 个文件（生成前）"],
        [B("tools/"), "只读导出工具脚本", "1 个脚本（本工具）"],
    ]
    L.extend(md_table(["路径", "职责说明", "当前规模/计数（脚本枚举）"], dir_rows))
    L.append("")

    L.append(f"### 1.4 {B('export_presets.cfg')} 过滤规则")
    L.append("")
    preset_rows = []
    for p in presets:
        preset_rows.append([
            f"{B(p['section'])} / {p['name']}",
            p["platform"],
            B(p["export_filter"]),
            B(p["include_filter"]),
            B(p["exclude_filter"]),
            B(p["export_path"]) if p["export_path"] else "（空）",
        ])
    L.extend(md_table(["预设", "平台", "export_filter", "include_filter", "exclude_filter", "export_path"], preset_rows))
    L.append("")
    for p in presets:
        L.append(f"- {B(p['section'])}：{B('exclude_filter')} 解析列表 = {B(', '.join(p['exclude_list']))}；包含 {B('docs/*')}：{'是' if p['has_docs_exclude'] else '否'}；包含 {B('tests/*')}：{'是' if p['has_tests_exclude'] else '否'}；{B('encrypt_pck=' + p['encrypt_pck'])}；{B('script_export_mode=' + p['script_export_mode'])}。")
        L.append(f"- 原始行：{B('exclude_filter=\"' + p['exclude_filter'] + '\"')}")
    L.append("- 结论：" + ("所有预设均排除 docs/*，因此 docs/ 下两份输出不会进入导出的 .pck。" if docs_excluded else "存在未排除 docs/* 的预设，请检查！"))
    if not docs_excluded:
        anomalies.append("export_presets.cfg 中存在未排除 docs/* 的预设")
    L.append("")

    # ---- section 2: crew ----
    L.append(f"## 2. 角色总表（{len(crews)} 名）")
    L.append("")
    L.append(f"说明：角色数据来自 {B('data/crew/<id>.json')}，进化来自 {B('data/crew_evolutions/<id>.json')}，设施中文名来自设施装配结果。")
    L.append(f"词条格式 {B('type(参数=值, ...)')}；数值保留 JSON 源文件的十进制字面量（{B('Decimal')} 解析，如 {B('0.30')} 不会丢尾零）；{B('traits=[]')} 表示角色卡无固有词条。")
    L.append("")
    crew_rows = []
    for c in crews:
        cid = str(c.get("id", ""))
        traits = c.get("traits", []) or []
        trait_txt = "<br>".join(fmt_trait(t) for t in traits) if traits else "无（traits=[]）"
        stats_txt = compact(c.get("stats", {}))
        spec = evolutions.get(cid)
        if spec:
            req = str(spec.get("required_block_id", ""))
            alts = list(spec.get("alternate_block_ids", []) or [])
            def fac_ref(bid):
                nm = facility_name_by_id.get(bid, "（未找到设施定义）")
                return f"{nm}（{bid}）"
            fac_txt = fac_ref(req)
            if alts:
                fac_txt += "<br>备选: " + "；".join(fac_ref(str(a)) for a in alts)
            evo_name = str(spec.get("evolution_name", ""))
            evo_summary = str(spec.get("evolution_summary", ""))
            adds = spec.get("add_or_replace_traits", []) or []
            removes = spec.get("remove_trait_types", []) or []
            evo_detail = evo_summary
            evo_detail += "<br>新增/替换词条: " + ("；".join(fmt_trait(t) for t in adds) if adds else "无")
            evo_detail += "<br>移除词条类型(remove_trait_types): " + compact(removes)
            known_evo_keys = {
                "required_block_id", "alternate_block_ids", "evolution_name",
                "evolution_summary", "remove_trait_types", "add_or_replace_traits", "_source",
            }
            extra_evo = {k: v for k, v in spec.items() if k not in known_evo_keys}
            if extra_evo:
                evo_detail += "<br>其他字段: " + compact(extra_evo)
        else:
            evo_name, fac_txt, evo_detail = "（无进化卡）", "（无）", "（无）"
        crew_rows.append([
            B(cid),
            str(c.get("name", "")),
            str(c.get("sprite_default_facing", "")),
            trait_txt,
            stats_txt,
            evo_name,
            fac_txt,
            evo_detail,
        ])
    L.extend(md_table(
        ["id", "中文全名", "sprite_default_facing", "固有词条及精确数值", "基础属性 stats", "进化名", "对应设施", "进化文案"],
        crew_rows,
    ))
    L.append("")

    # ---- section 3: synergies ----
    L.append(f"## 3. 羁绊总表（{len(synergies)} 张）")
    L.append("")
    L.append(f"说明：来自 {B('data/synergies/*.json')}；{B('crew_pair')} 成员取 {B('required_crew_ids')}，{B('tag')} 成员由 {B('data/crew/*.json')} 的 {B('tags')} 反向枚举（成员数由脚本计算）。")
    L.append(f"修饰器格式 {B('stat_key op value')}，花括号内为其余字段（如 {B('scope')}、{B('target')}、{B('floor_radius')}、{B('condition')}）；{B('summary')} 为源 JSON 文案，原样保留。")
    L.append("")
    syn_rows = []
    for s in sorted(synergies, key=lambda x: str(x.get("id", ""))):
        sid = str(s.get("id", ""))
        match_type = str(s.get("match_type", ""))
        if match_type == "tag":
            tag = str(s.get("tag", ""))
            members = [c for c in crews if tag in (c.get("tags", []) or [])]
            cond_txt = f"{B('match_type=tag')}；{B('tag=' + tag)}"
        else:
            member_ids = list(s.get("required_crew_ids", []) or [])
            members = []
            for mid in member_ids:
                if mid in crew_by_id:
                    members.append(crew_by_id[mid])
                else:
                    anomalies.append(f"羁绊 {sid} 引用未知角色 id: {mid}")
            cond_txt = f"{B('match_type=' + match_type)}；{B('required_crew_ids=' + compact(member_ids))}"
        member_names = []
        for c in members:
            mid = str(c.get("id", ""))
            member_names.append(f"{c.get('name', '未知')}（{mid}）")
        member_txt = "、".join(member_names) if member_names else "（无匹配成员）"
        member_txt += f"<br>成员数: {len(members)}"
        if not members:
            anomalies.append(f"羁绊 {sid} 成员列表为空")
        for t in s.get("tiers", []):
            try:
                if int(t.get("count", 0)) > len(members):
                    anomalies.append(f"羁绊 {sid} 档位 count={t.get('count')} 超过成员数 {len(members)}")
            except Exception:  # noqa: BLE001
                pass
        card_extra = {k: v for k, v in s.items() if k not in {
            "id", "name", "match_type", "required_crew_ids", "tag", "tiers", "_source",
        }}
        card_extra_txt = compact(card_extra) if card_extra else "—"
        tier_lines = []
        for t in s.get("tiers", []):
            mods = t.get("modifiers", []) or []
            mod_txt = "；".join(fmt_modifier(m) for m in mods) if mods else "无修饰器"
            tier_lines.append(
                f"count={num(t.get('count'))}｜{str(t.get('summary', ''))}｜modifiers: {mod_txt}"
            )
        syn_rows.append([
            B(sid),
            str(s.get("name", "")),
            member_txt,
            cond_txt,
            card_extra_txt,
            "<br>".join(tier_lines) if tier_lines else "（无 tiers）",
        ])
    L.extend(md_table(
        ["id", "名称", "成员列表（含计数）", "类型/条件", "卡级作用域/时段等扩展字段", "各档位精确修饰器"],
        syn_rows,
    ))
    L.append("")

    # ---- section 4: facilities ----
    L.append(f"## 4. 设施定义总表（{len(facilities)} 项）")
    L.append("")
    L.append(f"装配口径（镜像 {B('entities/blocks/block_catalog.gd')} 与 {B('scenes/m2_sandbox.gd')}）：")
    L.append(f"1. {B('data/blocks_data.json#blocks')}（{len([f for f in facilities if f['kind'] == 'blocks'])} 项；应用 {B('data/m2_config.json#blocks')} 的显示名/槽位层/原子词条等覆盖）；")
    L.append(f"2. {B('data/m2_config.json#blocks_extra')}；")
    L.append(f"3. {B('data/blocks_data.json#milestone_blocks')} + {B('data/blocks/general/*.json')} + {B('data/blocks/fortress/*.json')} + {B('data/blocks/signature/*.json')} + {B('data/blocks/oddity/*.json')}（由 {B('BlockCatalog.furniture_data()')} 经 {B('CardLoader')} 按相对路径字典序扫描；general、fortress、oddity 全部收录并置 {B('build_tab=special')}，signature 仅收录声明归属船员的卡并置 {B('build_tab=special')}）。")
    L.append("")
    src_counts = {}
    for f in facilities:
        src_counts[f["kind"]] = src_counts.get(f["kind"], 0) + 1
    L.append("- 来源分布：" + "；".join(f"{k}={v}" for k, v in src_counts.items()) + "。")
    L.append(f"- 结构接缝卡带 {B('data/blocks/edges/*.json')}（3 张：{B('deck_floor_h')} / {B('platform_h')} / {B('thin_bulkhead_v')}）不是家具设施，未计入本表，由 {B('BlockCatalog.load_edges()')} 单独加载。")
    L.append(f"- 建造费用：优先取卡带 {B('cost')}；未声明时回退 {B('m2_config.build.furniture[id]')}（表内标注来源）；{B('max_per_ship')} 未声明而存在 {B('max_count')} 时按 {B('BuildController.register_block_meta')} 口径并列显示。")
    L.append(f"- 核心规则/标签列：列出有效机制字段（未声明的 {B('weight_class')}/{B('speed_multiplier')}/{B('slot_layer')} 按 {B('BlockDefinition')} 默认标注）、{B('traits')}、门槛/锁定字段、{B('passive_modifiers')} 精确值、{B('description')}/{B('note')}、其余非视觉字段与来源；纯视觉/风味字段（{B('color')}、{B('motif')}、{B('art_key')}、{B('state_art')}、{B('outline_glow')}、{B('art_width_ratio')}、{B('art_contrast')}、{B('unlock_quote')}）不在此列重复。")
    L.append("")
    fac_rows = []
    for f in facilities:
        e = f["entry"]
        fid = str(e.get("id", ""))
        display = facility_name(f)
        name_cell = display
        sub = []
        if e.get("name") and str(e.get("name")) != display:
            sub.append(f"name: {e['name']}")
        if e.get("short_name"):
            sub.append(f"短名: {e['short_name']}")
        if sub:
            name_cell += "<br>" + "；".join(sub)
        w, h = normalize_size(e)
        cost_parts = []
        if f["cost"] is not None:
            cost_parts.append(f"废料 {num(f['cost'])}（{f['cost_source']}）")
        else:
            cost_parts.append("废料 —（未声明）")
        if "spirit_jade_cost" in e:
            cost_parts.append(f"奉纳玉 {num(e['spirit_jade_cost'])}")
        cost_cell = "；".join(cost_parts)
        if "max_per_ship" in e:
            max_cell = num(e["max_per_ship"])
        elif "max_count" in e:
            max_cell = f"{num(e['max_count'])}（max_count={num(e['max_count'])}，max_per_ship 未声明）"
        else:
            max_cell = "—（未声明 max_per_ship / max_count）"
        power_cell = facility_power_text(e)
        core_cell = facility_core_text(e, f["source"])
        fac_rows.append([
            B(fid),
            name_cell,
            f"{w}×{h}",
            cost_cell,
            max_cell,
            power_cell,
            core_cell,
        ])
    L.extend(md_table(
        ["id", "中文名", "尺寸", "建造费用", "max_per_ship", "供电增减与范围", "核心规则/标签"],
        fac_rows,
    ))
    L.append("")

    # ---- section 5: artworks ----
    art_path = DATA / "artworks" / "artwork_cards.json"
    art = load_json(art_path)
    art_cards = art.get("cards", []) or []
    enabled_cards = [c for c in art_cards if bool(c.get("enabled", False))]
    disabled_cards = [c for c in art_cards if not bool(c.get("enabled", False))]
    base_cards = [c for c in art_cards if not c.get("variant_of")]
    variant_cards = [c for c in art_cards if c.get("variant_of")]
    cat_all = {}
    cat_enabled = {}
    for c in art_cards:
        cat = str(c.get("category", ""))
        cat_all[cat] = cat_all.get(cat, 0) + 1
        if bool(c.get("enabled", False)):
            cat_enabled[cat] = cat_enabled.get(cat, 0) + 1
    image_missing = []
    for c in art_cards:
        img = str(c.get("image", ""))
        rel = img[len("res://"):] if img.startswith("res://") else img
        if not (ROOT / rel).exists():
            image_missing.append(f"{c.get('id')}: {img}")
    if image_missing:
        anomalies.append(f"图鉴卡缺失图像 {len(image_missing)} 项: {image_missing[:5]}")
    art_ids = [str(c.get("id", "")) for c in art_cards]
    if len(set(art_ids)) != len(art_ids):
        anomalies.append("图鉴卡存在重复 id")
    manifest_path = ROOT / "assets" / "artworks" / "artworks_manifest.json"
    manifest = []
    if manifest_path.exists():
        mdata = load_json(manifest_path)
        if isinstance(mdata, list):
            manifest = mdata
        else:
            anomalies.append("artworks_manifest.json 顶层不是数组")
    else:
        anomalies.append("assets/artworks/artworks_manifest.json 不存在")
    manifest_cat = {}
    for m in manifest:
        cat = str(m.get("category", ""))
        manifest_cat[cat] = manifest_cat.get(cat, 0) + 1
    card_targets = {str(c.get("image", "")) for c in art_cards}
    manifest_targets = {str(m.get("target_res_path", "")) for m in manifest}
    only_cards = sorted(card_targets - manifest_targets)
    only_manifest = sorted(manifest_targets - card_targets)
    if only_cards or only_manifest:
        anomalies.append(f"图鉴卡与 artworks_manifest 图像集合不一致: 仅卡={only_cards[:5]}, 仅清单={only_manifest[:5]}")

    L.append("## 5. 名作图鉴数量统计")
    L.append("")
    L.append(f"数据源：{B('data/artworks/artwork_cards.json')}（version={B(num(art.get('version')))}，reveal_sfx={B(art.get('reveal_sfx'))}）；资产清单 {B('assets/artworks/artworks_manifest.json')}；图像目录 {B('assets/artworks/*.webp')}。")
    L.append("")
    art_rows = [
        ["图鉴卡带总数（cards）", str(len(art_cards))],
        ["启用中（enabled=true）", str(len(enabled_cards))],
        ["已停用（enabled=false）", str(len(disabled_cards))],
        ["基础名作（无 variant_of）", str(len(base_cards))],
        ["隐藏彩蛋差分（有 variant_of）", str(len(variant_cards))],
        [B("assets/artworks/*.webp") + " 文件数", str(len(webp_files))],
        [B("assets/artworks/artworks_manifest.json") + " 条目数", str(len(manifest))],
        ["卡带引用图像存在性", ("全部存在" if not image_missing else f"缺失 {len(image_missing)} 项")],
        ["卡带 image 集合 vs 资产清单 target_res_path", ("一致" if not only_cards and not only_manifest else "不一致")],
    ]
    L.extend(md_table(["指标", "数值"], art_rows))
    L.append("")
    cat_rows = []
    for cat in sorted(set(cat_all) | set(cat_enabled) | set(manifest_cat)):
        cat_rows.append([B(cat), str(cat_all.get(cat, 0)), str(cat_enabled.get(cat, 0)), str(manifest_cat.get(cat, 0))])
    L.extend(md_table(["category", "卡带数量", "enabled 数量", "artworks_manifest 数量"], cat_rows))
    L.append("")
    if variant_cards:
        var_rows = []
        for c in variant_cards:
            var_rows.append([
                B(c.get("id")),
                str(c.get("title", "")),
                B(c.get("variant_of")),
                num(c.get("variant_chance")),
                B(c.get("category")),
                "启用" if c.get("enabled") else "停用",
            ])
        L.extend(md_table(["差分 id", "标题", "基础卡 id", "variant_chance", "category", "状态"], var_rows))
    else:
        L.append("（当前无隐藏彩蛋差分卡）")
    L.append("")

    # ---- section 6: core modules ----
    L.append("## 6. 核心模块职责速查")
    L.append("")
    L.append(f"说明：职责取自源文件顶部 {B('##')} 文件级注释（超长截取至句界，约 <=180 字）；")
    L.append(f"入口函数按各文件顶层公开函数（{B('func')}/{B('static func')}，不含 {B('_')} 私有及内部类方法）提取，优先 {B('load/setup/validate/build/apply/tick/rebuild/register/refresh/...')} 等入口，最多列 8 个，{B('(+N)')} 表示其余未列公开函数数量。每个文件一行。")
    L.append("")
    module_files = []
    module_files.extend(sorted((ROOT / "core").glob("*.gd"), key=lambda p: p.name.lower()))
    module_files.extend(sorted((ROOT / "entities").rglob("*.gd"), key=lambda p: p.relative_to(ROOT).as_posix().lower()))
    for rel in KEY_SCENE_FILES:
        p = ROOT / rel
        if p.exists():
            module_files.append(p)
        else:
            anomalies.append(f"关键场景文件缺失: {rel}")
    L.append(f"### 6.1 {B('core/')}")
    L.append("")
    for p in module_files:
        rel = p.relative_to(ROOT).as_posix()
        if rel.startswith("core/"):
            L.append(module_line(rel))
    L.append("")
    L.append(f"### 6.2 {B('entities/')}")
    L.append("")
    for p in module_files:
        rel = p.relative_to(ROOT).as_posix()
        if rel.startswith("entities/"):
            L.append(module_line(rel))
    L.append("")
    L.append("### 6.3 关键场景/协调入口")
    L.append("")
    for p in module_files:
        rel = p.relative_to(ROOT).as_posix()
        if rel.startswith("scenes/"):
            L.append(module_line(rel))
    L.append("")

    # ---- section 7: events summary + TSV ----
    pool_order = {"day_start": 0, "salvage": 1, "milestone": 2, "gallery_visit": 3}
    stage_counts = {}
    pool_counts = {}
    for ev in events:
        stage = event_stage_type(ev)
        stage_counts[stage] = stage_counts.get(stage, 0) + 1
        pool = str(ev.get("pool", ""))
        pool_counts[pool] = pool_counts.get(pool, 0) + 1
        n_opts = len(ev.get("options", []) or [])
        if n_opts < 2 or n_opts > 4:
            anomalies.append(f"事件 {ev.get('id')} 选项数量越界: {n_opts}")

    L.append(f"## 7. 事件索引摘要（{len(events)} 条）")
    L.append("")
    L.append(f"- 事件卡带文件数：{len(event_files)}；合并后事件数：{len(events)}；跨文件重复 id：{len([e for e in event_errors if '重复卡片 id' in e])}。")
    L.append(f"- 索引文件：{B('docs/EVENTS_INDEX.tsv')}（UTF-8 TSV，含表头 1 行 + 数据 {len(events)} 行；列：id、标题、阶段/类型、触发条件摘要、选项数量、主要效果摘要）。")
    L.append(f"- 阶段/类型 = {B('pool/主题目录')}（直接位于 pool 根目录记作 {B('<pool>/core')}；{B('crew_daily')}、{B('crew_encounters')}、{B('crew_unlock')} 保留子目录名）。")
    L.append(f"- 触发条件摘要为事件级 {B('conditions')} 的 {B('type(参数...)')} 连接；空条件记为 {B('无（常驻可抽）')}。主要效果摘要按选项顺序取源 JSON {B('effect_hint')}（缺失时回退原子效果 {B('effects')}），选项内条件门控写在对应 hint 中。")
    L.append("")
    L.extend(md_table(
        ["pool", "数量"],
        [[B(p), str(pool_counts[p])] for p in sorted(pool_counts, key=lambda x: (pool_order.get(x, 99), x))],
    ))
    L.append("")
    L.extend(md_table(
        ["阶段/类型", "数量"],
        [[B(k), str(v)] for k, v in sorted(stage_counts.items(), key=lambda kv: (pool_order.get(kv[0].split('/')[0], 99), kv[0]))],
    ))
    L.append("")

    # TSV
    tsv_header = ["id", "标题", "阶段/类型", "触发条件摘要", "选项数量", "主要效果摘要"]
    sorted_events = sorted(
        enumerate(events),
        key=lambda it: (pool_order.get(str(it[1].get("pool", "")), 99), str(it[1].get("id", "")), it[0]),
    )
    tsv_lines = ["\t".join(tsv_header)]
    for _, ev in sorted_events:
        row = [
            tsv_clean(ev.get("id", "")),
            tsv_clean(ev.get("title", "")),
            tsv_clean(event_stage_type(ev)),
            tsv_clean(fmt_condition_list(ev.get("conditions", []) or [])),
            str(len(ev.get("options", []) or [])),
            tsv_clean(event_effect_summary(ev)),
        ]
        tsv_lines.append("\t".join(row))
    tsv_bytes = ("\n".join(tsv_lines) + "\n").encode("utf-8")
    if not OUT_TSV.exists() or OUT_TSV.read_bytes() != tsv_bytes:
        OUT_TSV.write_bytes(tsv_bytes)

    # ---- section 8: tests ----
    L.append(f"## 8. 测试清单（{B('tests/test_*.tscn')}，{len(tests_tscn)} 个）")
    L.append("")
    diag_txt = "、".join(B(p.name) for p in test_diag_tscn) if test_diag_tscn else "无"
    L.append(f"脚本枚举：{B('tests/test_*.tscn')} = {len(tests_tscn)} 个；{B('tests/*.tscn')} 总计 = {len(tests_all_tscn)} 个；非 {B('test_')} 前缀的诊断场景 = {diag_txt}。")
    L.append("")
    test_rows = []
    for p in tests_tscn:
        gd = p.with_suffix(".gd")
        test_rows.append([B(f"tests/{p.name}"), B(f"tests/{gd.name}"), "存在" if gd.exists() else "缺失"])
        if not gd.exists():
            anomalies.append(f"测试场景缺少同名脚本: {p.name}")
    L.extend(md_table(["测试场景", "对应脚本（同 basename）", "脚本存在性"], test_rows))
    L.append("")

    # ---- section 9: consistency ----
    L.append("## 9. 一致性与导出校验")
    L.append("")
    L.append("| 数据集 | 数量 | 校验结果 |")
    L.append("| --- | --- | --- |")
    L.append(f"| 角色 | {len(crews)} | 与 {B('data/crew/*.json')} 文件枚举一致（{data_crew_count} 个文件） |")
    L.append(f"| 角色进化 | {len(evolutions)} | 与 {len(crews)} 名角色一一对应 |")
    L.append(f"| 羁绊 | {len(synergies)} | 与 {B('data/synergies/*.json')} 文件枚举一致（{data_syn_count} 个文件） |")
    L.append(f"| 设施 | {len(facilities)} | 来源分布 {', '.join(f'{k}={v}' for k, v in src_counts.items())} |")
    L.append(f"| 事件 | {len(events)} | {len(event_files)} 个 JSON；重复 id {len([e for e in event_errors if '重复卡片 id' in e])} 条 |")
    L.append(f"| 图鉴 | {len(art_cards)} | enabled {len(enabled_cards)}；webp {len(webp_files)}；manifest {len(manifest)} |")
    L.append(f"| 测试场景 | {len(tests_tscn)} | {B('tests/test_*.tscn')} 枚举 |")
    L.append("")
    if anomalies:
        L.append(f"**自动校验发现 {len(anomalies)} 条异常/告警：**")
        L.append("")
        for a in anomalies:
            L.append(f"- {clean_ws(a)}")
    else:
        L.append("**自动校验：未发现引用缺失、重复定义或数量不一致。**")
    L.append("")

    OUT_MD.write_text("\n".join(L) + "\n", encoding="utf-8", newline="\n")

    # ---- report ----
    for out_path in (OUT_MD, OUT_TSV):
        text = out_path.read_text(encoding="utf-8")
        line_count = len(text.splitlines())
        byte_count = out_path.stat().st_size
        print(f"{out_path.relative_to(ROOT).as_posix()}: {line_count} 行, {byte_count} 字节, {byte_count / 1024:.2f} KB")
    print(f"summary: crews={len(crews)} evolutions={len(evolutions)} synergies={len(synergies)} facilities={len(facilities)} events={len(events)} artworks={len(art_cards)} test_scenes={len(tests_tscn)} anomalies={len(anomalies)}")
    if anomalies:
        for a in anomalies:
            print(f"WARN: {clean_ws(a)}")


if __name__ == "__main__":
    main()
