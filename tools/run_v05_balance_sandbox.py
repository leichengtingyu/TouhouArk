"""Run from the repository root. Only stdout and an isolated temporary tree are used."""
import argparse
import ctypes
import os
import subprocess
import threading
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
from statistics import mean
import sys
import tempfile
import time

sys.dont_write_bytecode = True
import verify_baton as gate

STYLES = ("S1_normal", "S2_fortress", "S3_full_synergy")
SEEDS = (3030, 3031, 3032)
LEVELS = ("easy", "normal", "hard", "lunatic")
SCENE = "res://tests/diag_v05_balance_sandbox.tscn"


def audit_options():
    lines = (gate.ROOT / "docs/v05_legacy_debt_audit.md").read_text(encoding="utf8").splitlines()
    start = next(i for i, line in enumerate(lines) if line.startswith("| 事件 | 选项 | 废料 | 玉 |")) + 2
    keys = set()
    for line in lines[start:]:
        if not line.startswith("|"):
            break
        keys.add(tuple(x.strip() for x in line.split("|")[1:3]))
    gate.require(len(keys) == 96, "Unexpected audit table")
    return keys


def matrix(full, seeds=None):
    selected = seeds if seeds is not None else SEEDS[:3 if full else 1]
    return [(s, d, n) for n in selected for d in LEVELS
            for s in STYLES if d != "lunatic" or (s != STYLES[2] and n != SEEDS[2])]


def stable(row, through=None):
    """Wall deadlines may split a step. Compare only common completed days in that case."""
    skip = {"timing", "peak_step_ms", "slow", "cpu_ms"}
    days = [{k: v for k, v in d.items() if k not in skip} for d in row["days"][:through]]
    if through is not None:
        return days, [x for x in row["choices"] if x[0] <= through]
    return dict(row, days=days, ms_per_night=None)


def perf(days):
    bins = defaultdict(list)
    for day in days:
        if day["complete"]:
            bins[day["crew"]].append(day["timing"])
    return {k: [len(v), *[[round(mean(x), 3), round(max(x), 3)] for x in zip(*v)]]
            for k, v in sorted(bins.items())}


def aggregate(rows, label):
    days = [d for r in rows for d in r["days"] if d["complete"]]
    flows = defaultdict(lambda: [0]*4)
    counts, events, caps, built = Counter(), Counter(), Counter(), Counter()
    ranges = defaultdict(list)
    for row in rows:
        counts.update(row["counts"])
        events.update(row["events"])
        built.update(row["built"])
        caps.update({k: len(v) for k, v in row["caps"].items()})
        for k, v in row["ranges"].items():
            ranges[k].extend(v)
        for k, v in row["flows"].items():
            flows[k] = [a+b for a, b in zip(flows[k], v)]
    curve = {}
    for i in range(1, 16):
        group = [d for d in days if d["day"] == i]
        if group:
            curve[i] = [len(group)] + [round(mean(d[k] for d in group), 2)
                for k in "scrap jade net hp max_hp tier cols rooms crew signatures items consumed active art".split()]
    cpu = defaultdict(list)
    for day in days:
        if "cpu_ms" in day:
            cpu[day["crew"]].append(day["cpu_ms"])
    high = [choice for r in rows for choice in r["high"]]
    fish = events["salvage_big_fat_fish"]
    counts["fish"] = fish
    print(label, json.dumps(dict(
        cpu_ms={k: [len(v), mean(v), max(v)] for k, v in cpu.items()},
        high=[len(high), len({tuple(x[2:4]) for x in high}), sum(x[5] for x in high), sum(x[6] for x in high)],
        survival={d: [[r["style"], r["seed"], r["survived"], r["won"], r["truncated"]]
                      for r in rows if r["difficulty"] == d] for d in LEVELS},
        curve=curve, flows=flows, counts=counts, top=events.most_common(10),
        caps=caps, ranges={k: [min(v), max(v)] for k, v in ranges.items()}, built=built,
        perf=perf(days)), ensure_ascii=False))


def main_thread(pid):
    """Earliest live thread in this child only. No process writes or suspension."""
    from ctypes import wintypes as w
    api = ctypes.WinDLL("kernel32", use_last_error=True)
    api.CreateToolhelp32Snapshot.restype = api.OpenThread.restype = w.HANDLE
    snapshot = w.HANDLE(api.CreateToolhelp32Snapshot(4, 0))
    if snapshot.value == w.HANDLE(-1).value:
        return None
    entry = (w.DWORD * 7)()
    entry[0] = ctypes.sizeof(entry)
    best = None
    try:
        more = api.Thread32First(snapshot, entry)
        while more:
            if entry[3] == pid:
                handle = w.HANDLE(api.OpenThread(0x800, False, entry[2]))
                if handle:
                    info = (ctypes.c_ulonglong * 4)()
                    if api.GetThreadTimes(handle, *(ctypes.byref(info, j*8) for j in range(4))) and (
                            not best or info[0] < best[0]):
                        if best:
                            api.CloseHandle(best[1])
                        best = (info[0], handle)
                    else:
                        api.CloseHandle(handle)
            more = api.Thread32Next(snapshot, entry)
    finally:
        api.CloseHandle(snapshot)
    return best[1] if best else None


def launch(binary, project, profile, args):
    profile.mkdir(exist_ok=True)
    env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile),
               XDG_DATA_HOME=str(profile), XDG_CONFIG_HOME=str(profile), XDG_CACHE_HOME=str(profile))
    cmd = [str(binary), "--headless", "--log-file", str(profile / "test.log"), *args]
    cpu = {}
    handle = None
    output = []
    with subprocess.Popen(cmd, cwd=project, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as proc:
        def timeout():
            if proc.poll() is None:
                if os.name == "nt":
                    subprocess.run(["taskkill", "/PID", str(proc.pid), "/T", "/F"], capture_output=True)
                else:
                    proc.kill()

        watchdog = threading.Timer(180, timeout)
        watchdog.start()
        try:
            for raw in proc.stdout:
                line = raw.decode("utf8", "replace").rstrip()
                output.append(line)
                if os.name == "nt" and line.startswith("CLOCK "):
                    _, pid, day, phase = line.split()
                    if not handle:
                        handle = main_thread(int(pid))
                    info = (ctypes.c_ulonglong * 4)()
                    if handle and ctypes.windll.kernel32.GetThreadTimes(
                            handle, *(ctypes.byref(info, j*8) for j in range(4))):
                        cpu.setdefault(int(day), {})[phase] = (info[2]+info[3])/10000
            return proc.wait(), "\n".join(output), cpu
        finally:
            watchdog.cancel()
            if handle:
                ctypes.windll.kernel32.CloseHandle(handle)
            timeout()


def run(mode, root, files, source, seeds=None, selection=None):
    binary = gate.godot_path()
    project, boot, entries = gate.shadow(root, files, source)
    status, log = gate.execute(binary, boot, root / "probe", ["--script", "res://prepare.gd"], 60)
    gate.require(not status and "ISOLATED_RESOURCES_READY" in log and "ERROR:" not in log, log[-2500:])
    for asset in (project / ".godot/imported").iterdir():
        entries[asset.relative_to(project).as_posix()] = asset.read_bytes()
    print("runtime", binary, flush=True)
    gate.pack_project(project, entries)
    del entries
    high = audit_options()

    def one(job):
        serial, (s, d, n) = job
        profile = root / str(serial)
        t = time.monotonic()
        base_args = ["--quit-after", "2", "--path", str(project), "--main-pack",
                     str(project / "shadow.pck"), SCENE, "--", s, d, str(n)]
        if selection and selection.through_nine:
            base_args.append("through_nine")
        if selection and selection.end_day:
            base_args.append(f"end_day={selection.end_day}")
        ckpt_file = root / f"checkpoint_{serial}"
        initial_resume = False
        if selection and selection.fortress_replay:
            base_args.append("fortress_replay")
            if selection.from_nine:
                batch = json.loads(selection.from_nine.read_text(encoding="utf8"))
                match = next(x for x in batch if x["style"] == s and x["seed"] == n and x["difficulty"] == "normal")
                gate.require(match["survived"] == 9 and match["won"], "need completed D9")
                ckpt_file.write_text(json.dumps(match["checkpoint"]), encoding="ascii")
                initial_resume = True
        segmented = bool(selection and selection.segmented)
        target_surv = 9 if selection and selection.through_nine else (selection.end_day if selection and selection.end_day else 15)
        merged_days = {}
        merged_flows = {}
        merged_counts = {}
        merged_events = {}
        seg_count = 0
        prev_next = 0
        wall = 0.0
        while True:
            args = list(base_args)
            if initial_resume or seg_count > 0:
                args.append("resume")
            seg_t = time.monotonic()
            status, log, cpu = launch(binary, project, profile, args)
            wall += time.monotonic() - seg_t
            lines = [line for line in log.splitlines() if line.startswith("DIAG_V05\t")]
            if status or "ERROR:" in log or len(lines) != 1:
                print(log[:1400], flush=True)
                raise RuntimeError(f"{job} status={status} errors={log.count('SCRIPT ERROR')}\n{log[:2800]}\n{log[-600:]}")
            seg_row = json.loads(lines[0].split("\t", 1)[1])
            gate.require((seg_row["style"], seg_row["difficulty"], seg_row["seed"]) == (s, d, n), "wrong voyage")
            for i in range(2):
                delta = sum(v[i]+v[i+2] for v in seg_row["flows"].values())
                gate.require(seg_row["initial"][i]+delta == seg_row["final"][i], "balance mismatch")
            gate.require(seg_row["truncated"] or seg_row["death"] or seg_row["survived"] >= target_surv,
                         f"incomplete segment {seg_row['survived']}/{target_surv}")
            for sample in seg_row["days"]:
                stamps = cpu.get(sample["day"], {})
                if "start" in stamps and "end" in stamps:
                    sample["cpu_ms"] = stamps["end"]-stamps["start"]
                if not segmented or sample["complete"]:
                    merged_days[sample["day"]] = sample
            for k, v in seg_row["flows"].items():
                merged_flows[k] = [a+b for a, b in zip(merged_flows.get(k, [0, 0, 0, 0]), v)]
            for k, v in seg_row["counts"].items():
                merged_counts[k] = merged_counts.get(k, 0) + v
            for k, v in seg_row["events"].items():
                merged_events[k] = merged_events.get(k, 0) + v
            row = seg_row
            seg_count += 1
            gate.require(row["truncated"] or row["death"] or row["survived"] == target_surv or not segmented,
                         "unexpected partial target")
            if not segmented:
                break
            done = bool(row["death"]) or row["survived"] >= target_surv
            ckpt = row.get("checkpoint") or {}
            next_day = int(ckpt.get("next_day", 0))
            if done or next_day <= prev_next or seg_count >= 10:
                break
            prev_next = next_day
            ckpt_file.write_text(json.dumps(ckpt), encoding="ascii")
        if segmented:
            row["days"] = [merged_days[k] for k in sorted(merged_days)]
            row["flows"] = merged_flows
            row["counts"] = merged_counts
            row["events"] = merged_events
            row["truncated"] = not (bool(row["death"]) or row["survived"] >= target_surv)
            if row["death"]:
                row["outcome"] = "game_over"
            elif row["truncated"]:
                row["outcome"] = "truncated"
            elif row["survived"] == target_surv and target_surv > 9:
                row["outcome"] = f"survived_{target_surv}"
            elif row["won"]:
                row["outcome"] = "victory"
            else:
                row["outcome"] = "running"
        row["segments"] = seg_count
        gate.require(row["truncated"] or row["death"] or row["survived"] == target_surv, "incomplete voyage")
        row["counts"]["fish"] = row["events"].get("salvage_big_fat_fish", 0)
        row["high"] = [x for x in row["choices"] if tuple(x[2:4]) in high]
        row["ms_per_night"] = perf(row["days"])
        print(serial, s, d, n, round(wall, 2), row["survived"], row["death"], row["final"],
              "truncated", row["truncated"], "segments", seg_count, flush=True)
        return row, wall

    with ThreadPoolExecutor(4) as pool:
        if mode in ("smoke", "auto"):
            jobs = [(s, "normal", seeds[0] if seeds else SEEDS[0]) for s in STYLES]
            attempts = list(pool.map(one, enumerate(jobs*2)))
            for (a, _), (b, _) in zip(attempts[:3], attempts[3:]):
                if a["truncated"] or b["truncated"]:
                    overlap = min(a["survived"], b["survived"])
                    gate.require(overlap > 0 and stable(a, overlap) == stable(b, overlap), "prefix mismatch")
                    print(a["style"], "limited to common complete nights", overlap)
                else:
                    gate.require(stable(a) == stable(b), "non-deterministic " + a["style"])
            estimate = max(t for _, t in attempts)*8
            scope = "common_completed_days" if any(a["truncated"] for a, _ in attempts) else "whole_run"
            print(f"SMOKE deterministic=3/3 scope={scope} full_est_sec={estimate:.2f}", flush=True)
            if mode == "smoke":
                rows = [r for r, _ in attempts[:3]]
            else:
                mode = "full" if estimate <= 300 else "core"
        if mode != "smoke":
            begin = time.monotonic()
            rows = []
            jobs = matrix(mode == "full", seeds)
            if selection:
                jobs = [(s,d,n) for s,d,n in jobs if s in selection.styles and d in selection.levels]
                gate.require(jobs, "empty selection")
            for row, _ in pool.map(one, enumerate(jobs, 10)):
                print("DIAG_V05\t" + json.dumps(row, separators=(",", ":"), ensure_ascii=False), flush=True)
                rows.append(row)
            print("matrix_sec=%.2f" % (time.monotonic()-begin))
    for row in rows if mode == "smoke" else []:
        print("DIAG_V05\t" + json.dumps(row, separators=(",", ":"), ensure_ascii=False))
    aggregate(rows, "ALL")
    aggregate([r for r in rows if not r["injected"]], "NATURAL")
    print("mode=%s n=%d script_errors=0 truncated=%d" % (mode,len(rows),sum(r["truncated"] for r in rows)))
    return rows


def merge_batches(paths, seeds=None):
    rows = []
    for path in paths:
        batch = json.loads(path.read_text(encoding="utf-8"))
        gate.require(isinstance(batch, list), f"not a batch array: {path}")
        rows.extend(batch)
    keys = [(row["style"], row["difficulty"], row["seed"]) for row in rows]
    expected = matrix(True, seeds)
    gate.require(len(keys) == len(set(keys)), "duplicate voyage in batch files")
    gate.require(set(keys) == set(expected), f"matrix mismatch: missing {set(expected)-set(keys)}, extra {set(keys)-set(expected)}")
    order = {key: index for index, key in enumerate(expected)}
    rows.sort(key=lambda row: order[(row["style"], row["difficulty"], row["seed"])])
    aggregate(rows, "ALL")
    aggregate([r for r in rows if not r["injected"]], "NATURAL")
    print("mode=merge n=%d script_errors=0 truncated=%d" % (len(rows), sum(r["truncated"] for r in rows)))
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    for name in ("auto", "smoke", "core", "full"):
        modes.add_argument("--"+name, dest="mode", action="store_const", const=name)
    parser.add_argument("--seeds", type=int, nargs="+", choices=SEEDS)
    parser.add_argument("--save-json", type=Path)
    modes.add_argument("--merge-json", type=Path, nargs="+")
    parser.add_argument("--styles", nargs="+", choices=STYLES, default=STYLES)
    parser.add_argument("--levels", nargs="+", choices=LEVELS, default=LEVELS)
    diagnostic = parser.add_mutually_exclusive_group()
    diagnostic.add_argument("--through-nine", action="store_true")
    diagnostic.add_argument("--fortress-replay", action="store_true", help="S2 normal opening, requested difficulty after D9")
    parser.add_argument("--from-nine", type=Path, help="normal S2 --through-nine batch JSON")
    parser.add_argument("--segmented", action="store_true",
                        help="resume from last completed-night checkpoint across 120s soft-deadline segments")
    parser.add_argument("--end-day", type=int, help="last inclusive night day to simulate (default 15)")
    args = parser.parse_args()
    if args.end_day is not None and (args.end_day < 10 or args.end_day > 20):
        parser.error("--end-day must be in 10..20")
    if (args.segmented or args.end_day) and args.mode not in ("full", "core"):
        parser.error("--segmented and --end-day require --full or --core")
    if args.from_nine and not args.fortress_replay:
        parser.error("--from-nine requires --fortress-replay")
    if args.fortress_replay and args.styles != [STYLES[1]]:
        parser.error("fortress replay requires --styles S2_fortress")
    if (args.through_nine or args.fortress_replay or args.styles != STYLES or args.levels != LEVELS) and args.mode not in ("full","core"):
        parser.error("select --full or --core for a filtered batch")
    if args.seeds and len(set(args.seeds)) != len(args.seeds):
        parser.error("--seeds must be distinct")
    start = time.monotonic()
    receipt = {}
    _, files, source = gate.static(receipt)
    print("static", receipt, flush=True)
    before, pids = gate.userdata_metadata(), gate.processes()
    root = None
    try:
        if args.merge_json:
            rows = merge_batches(args.merge_json, args.seeds)
        else:
            with tempfile.TemporaryDirectory(prefix="touhouark_v05_") as tmp:
                root = Path(tmp).resolve()
                rows = run(args.mode or "auto", root, files, source, args.seeds, args)
        if args.save_json:
            args.save_json.write_bytes(json.dumps(rows, ensure_ascii=False, separators=(",", ":")).encode("utf-8"))
    finally:
        same = gate.userdata_metadata() == before
        left = gate.processes()-pids
        residue = bool(root and root.exists())
        print("real_userdata_untouched=%s leftover_temp_dirs=%d leftover_godot=%d" % (same,residue,len(left)))
        gate.require(same and not residue and not left, "isolation failure")
    print("elapsed_sec=%.2f" % (time.monotonic()-start))


if __name__ == "__main__":
    main()
