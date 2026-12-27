"""Offline repository gate and isolated Godot test runner. Requires Python 3.10+ and fontTools."""
import argparse
import collections
import concurrent.futures as futures
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = "tests/baseline_manifest.json"
PRODUCTION = ("core/", "entities/", "scenes/")
TOKENS = re.compile(r"TODO|FIXME|DEBUG|占位|待补|测试|Baton|v0\.5|placeholder|WIP")
LITERALS = re.compile(r"""#[^\n]*|("""+r'"""'+r"""|'''|"|')((?:\\.|(?!\1)[^\\])*?)\1""", re.S)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def git(*args):
    data = subprocess.check_output(["git", "--no-optional-locks", *args], cwd=ROOT)
    return set(data.decode().strip("\0").split("\0")) - {""}


def unique(pairs):
    result = dict(pairs)
    require(len(result) == len(pairs), "duplicate JSON object key")
    return result


def invalid_number(token):
    raise ValueError(f"invalid JSON number {token}")


def static(receipt):
    from fontTools.ttLib import TTFont

    tracked = git("ls-files", "-z")
    new = git("ls-files", "-oz", "--exclude-standard", "--", ".", ":!.mavis")
    changed = new | git("diff", "--diff-filter=ACMRT", "--name-only", "-z", "HEAD")
    files = tracked | new
    for name in changed:
        p = ROOT / name
        require(not (name in new and name.endswith(".uid")), f"untracked UID: {name}")
        if not p.is_file() or p.suffix.lower() in {
            ".png", ".jpg", ".jpeg", ".webp", ".mp3", ".wav", ".ogg", ".ttf", ".otf", ".woff2"
        }:
            continue
        raw = p.read_bytes()
        if b"\0" in raw and p.suffix.lower() not in {
            ".gd", ".tscn", ".json", ".md", ".py", ".cfg", ".godot", ".tres", ".import", ".txt"
        }:
            continue
        require(b"\r" not in raw and not raw.startswith(b"\xef\xbb\xbf") and b"\0" not in raw,
                f"expected LF / no BOM: {name}")
        raw.decode("utf-8")

    source, docs, chars = {}, {}, set()
    for name in sorted(files):
        if name.endswith(".json"):
            text = (ROOT / name).read_bytes().decode()
            try:
                docs[name] = json.loads(text, object_pairs_hook=unique, parse_constant=invalid_number)
            except ValueError as exc:
                raise ValueError(f"{name}: {exc}") from exc
            if name.startswith("data/events/"):
                require(len(text.splitlines()) <= 500, f"event >500 lines: {name}")
            if name.startswith("data/"):
                bad = TOKENS.search(text)
                require(not bad, f"development text {bad} in {name}")
            chars.update(text)
            chars.update(json.dumps(docs[name], ensure_ascii=False))
        elif name.endswith(".gd") and name.startswith(PRODUCTION):
            source[name] = text = (ROOT / name).read_bytes().decode()
            for match in LITERALS.finditer(text):
                if match[1]:
                    chars.update(match[2])
                    if (name, match[2]) != ("scenes/debug_panel.gd", "F1   测试面板"):
                        require(not TOKENS.search(match[2]), f"development literal {match[2]!r} in {name}")
                    for code in re.findall(r"\\u([0-9a-fA-F]{4})", match[2]):
                        chars.add(chr(int(code, 16)))

    m = docs[MANIFEST]
    require(len(m["frozen_files"]) == 10 and len(m["fonts"]) == 4, "incomplete baseline")
    for name, digest in m["frozen_files"].items():
        require(name in files, f"unknown frozen path: {name}")
        raw = (ROOT / name).read_bytes()
        require(b"\r" not in raw and hashlib.sha256(raw).hexdigest() == digest, f"frozen drift: {name}")
    receipt["frozen_ok"] = True
    missing = []
    needed = {ord(c) for c in chars if ord(c) >= 32 and ord(c) != 127}
    for name, spec in m["fonts"].items():
        require(name in files, f"unknown font: {name}")
        path = ROOT / name
        require(hashlib.sha256(path.read_bytes()).hexdigest() == spec["sha256"], f"font drift: {name}")
        with TTFont(path) as font:
            cmap = font.getBestCmap()
            require(len(cmap) == spec["cmap"], f"cmap drift: {name}")
            missing.extend(f"{name}:U+{cp:04X}" for cp in sorted(needed - cmap.keys()))
    receipt["fonts_missing"] = len(missing)
    require(not missing, f"missing glyphs: {missing[:20]}")
    check_counts(docs, source, files, m["counts"])
    require(m["crew_ids"] == sorted(d["id"] for n, d in docs.items() if n.startswith("data/crew/")), "crew ID drift")
    fast = m["fast_suite"]
    require(10 <= len(fast) <= 12 and len(set(fast)) == len(fast)
            and "res://tests/test_global_integrity_selfcheck.tscn" in fast, "invalid fast_suite")
    for scene in fast:
        require(scene.startswith("res://tests/test_") and scene.endswith(".tscn")
                and scene[6:] in files, f"unknown fast scene: {scene}")
    receipt["static_ok"] = True
    return m, files, source


def check_counts(docs, source, files, expected):
    def group(folder):
        return [d for name, d in docs.items() if name.startswith("data/" + folder + "/")]

    def count(rows, field="id"):
        ids = [row[field] for row in rows]
        require(all(ids) and len(set(ids)) == len(ids), f"empty or duplicate {field}: "
                f"{[k for k,v in collections.Counter(ids).items() if v > 1]}")
        return len(ids)

    packs = group("events")
    cards = [c for p in packs for c in p["cards"]]
    synergies = group("synergies")
    arts = docs["data/artworks/artwork_cards.json"]["cards"]
    base = [c for c in arts if not c.get("variant_of") and not c.get("is_hidden_completion_reward")]
    counts = dict(crews=count(group("crew")),
                  evolutions=count([c for p in group("crew_evolutions") for c in p["cards"]], "card_id"),
                  synergies=count(synergies), artworks=count(arts), base_artworks=len(base),
                  events_files=len(packs), events_cards=count(cards),
                  non_gallery_files=sum(all(c["pool"] != "gallery_visit" for c in p["cards"]) for p in packs),
                  non_gallery_cards=sum(c["pool"] != "gallery_visit" for c in cards))
    counts["need_hints"] = sum("[需" in opt.get("effect_hint", "") for card in cards
                               for opt in card.get("options", []))
    counts.update(collections.Counter(s["match_type"] for s in synergies))
    counts.update(collections.Counter(c["category"] for c in base))
    counts.update(collections.Counter(c["pool"] for c in cards))
    art = docs["data/art_manifest.json"]
    for k in ("sprites", "event_illustrations", "guest_portraits"):
        counts["manifest_" + k] = len(art[k])
    refs = {c.get("illustration_key", "") for c in cards} - {""}
    refs.update(key for c in cards for key in c.get("illustration_variants", []))
    images = art["event_illustrations"]
    require(refs == images.keys(), f"illustration mismatch: {refs ^ images.keys()}")
    require(len(set(images.values())) == len(images), "duplicate event image path")
    for path in images.values():
        require(path.startswith("res://") and path[6:] in files and path[6:] + ".import" in files
                and (ROOT / path[6:]).is_file(), f"missing illustration or sidecar: {path}")
    counts["save_schema_version"] = int(re.search(
        r"(?m)^const SCHEMA_VERSION\s*(?::\s*(?:int)?)?=\s*(\d+)", source["core/save_manager.gd"])[1])
    require(counts == expected, f"baseline drift (expected, actual): "
            f"{ {k:(expected.get(k), counts.get(k)) for k in counts.keys() | expected.keys() if counts.get(k) != expected.get(k)} }")


def godot_path():
    candidates = [os.getenv("GODOT_CONSOLE"), shutil.which("godot_console"), shutil.which("godot")]
    for drive in ("D:/", "C:/", "E:/"):
        candidates.extend(sorted(Path(drive).glob("Godot*/*_console.exe"), reverse=True))
    for path in candidates:
        if path and Path(path).is_file():
            return str(Path(path).resolve())
    raise FileNotFoundError("Set GODOT_CONSOLE to the Godot console executable")


def processes():
    # Snapshot process IDs without invoking WMI. Include console wrappers and child engines.
    if os.name != "nt":
        output = subprocess.check_output(["ps", "-eo", "pid=,comm="], text=True)
        return {int(line.split()[0]) for line in output.splitlines() if "godot" in line.lower()}
    from ctypes import wintypes as w

    class Entry(ctypes.Structure):
        _fields_ = [("size", w.DWORD), ("usage", w.DWORD), ("pid", w.DWORD),
                    ("heap", ctypes.c_size_t), ("module", w.DWORD), ("threads", w.DWORD),
                    ("parent", w.DWORD), ("priority", w.LONG), ("flags", w.DWORD),
                    ("name", w.WCHAR * 260)]

    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.CreateToolhelp32Snapshot.restype = w.HANDLE
    handle = w.HANDLE(kernel.CreateToolhelp32Snapshot(2, 0))
    if handle.value == w.HANDLE(-1).value:
        raise ctypes.WinError(ctypes.get_last_error())
    result = set()
    try:
        item = Entry()
        item.size = ctypes.sizeof(item)
        more = kernel.Process32FirstW(handle, ctypes.byref(item))
        while more:
            if item.name.lower().startswith("godot"):
                result.add(item.pid)
            more = kernel.Process32NextW(handle, ctypes.byref(item))
        if ctypes.get_last_error() != 18:  # ERROR_NO_MORE_FILES
            raise ctypes.WinError(ctypes.get_last_error())
        return result
    finally:
        kernel.CloseHandle(handle)


def userdata_metadata():
    # No file contents opened, no creation or writes.
    path = Path(os.getenv("APPDATA", Path.home() / ".local/share")) / "Godot/app_userdata/TouhouArk"
    if not path.exists():
        return None
    def metadata(p):
        st = p.stat()
        return st.st_size, st.st_mtime_ns
    return {p: metadata(p) for p in [path, *path.rglob("*")]}


def write(path, text):
    path.write_bytes(text.encode("utf-8"))


def texture(raw):
    # GST2 v1 single level. Keep the exact source PNG/WebP stream, no transcoding.
    if raw.startswith(b"\x89PNG\r\n\x1a\n"):
        width, height = struct.unpack_from(">II", raw, 16)
        kind = 1
        raw = b"PNG " + raw
    elif raw[8:12] == b"WEBP":
        if raw[12:16] == b"VP8X":
            width, height = [int.from_bytes(raw[i:i+3], "little")+1 for i in (24, 27)]
        elif raw[12:16] == b"VP8L":
            bits, = struct.unpack_from("<I", raw, 21)
            width, height = (bits & 16383)+1, ((bits >> 14) & 16383)+1
        else:
            require(raw[12:16] == b"VP8 ", "unknown WebP codec")
            width, height = struct.unpack_from("<HH", raw, 26)
        kind = 2
    else:
        raise ValueError("unrecognized image")
    return struct.pack("<4s9IHH3I", b"GST2", 1, width, height, 0, 0xffffffff, 0, 0, 0,
                       kind, width, height, 0, 5, len(raw)) + raw


# A separate, empty project serializes native font/audio resources. It checks user://
# before the actual project's autoloads can run. No editor, import pass or repo cache.
BOOT = '''extends SceneTree
func _initialize() -> void:
    var actual := OS.get_user_data_dir().replace("\\\\", "/").to_lower()
    var isolated := OS.get_environment("APPDATA").replace("\\\\", "/").to_lower()
    if not actual.begins_with(isolated + "/"):
        printerr("user:// isolation failed: ", actual)
        quit(1)
        return
    var pairs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://pairs.json"))
    for pair: Array in pairs:
        var src: String = pair[0]
        var dst: String = pair[1]
        var resource: Resource
        match src.get_extension():
            "otf", "ttf":
                var font := FontFile.new()
                if font.load_dynamic_font(src) != OK:
                    quit(1)
                    return
                font.hinting = TextServer.HINTING_NORMAL
                resource = font
            "mp3":
                var song := AudioStreamMP3.load_from_file(src)
                song.loop = true
                resource = song
            "wav":
                resource = AudioStreamWAV.load_from_file(src, {"compress/mode": 2})
        if not resource or ResourceSaver.save(resource, dst + ".res") != OK:
            quit(1)
            return
        if DirAccess.rename_absolute(dst + ".res", dst) != OK:
            quit(1)
            return
    print("ISOLATED_RESOURCES_READY")
    quit(0)
'''


def materialize(project, entries):
    # DirAccess on a PCK cannot see directories that a running test creates under res://.
    # Give such tests a separate writable tree, without changing the scenarios or fixtures.
    target = project.parent / "writable"
    target.mkdir()
    for folder in {Path(name).parent for name in entries}:
        (target / folder).mkdir(parents=True, exist_ok=True)

    def copy(name):
        (target / name).write_bytes(entries[name])

    with futures.ThreadPoolExecutor(12) as workers:
        list(workers.map(copy, entries))
    return target


def pack_project(project, entries):
    """Godot PCK v2, uncompressed. Same resource tree with fewer small-file opens."""
    index = bytearray()
    index.extend(struct.pack("<4s5IQ64xI", b"GDPC", 2, 4, 0, 0, 0, 0, len(entries)))
    offset = 0
    for path, raw in entries.items():
        name = path.encode()
        name += bytes(-len(name) % 4)
        index.extend(struct.pack("<I", len(name)))
        index.extend(name)
        index.extend(struct.pack("<QQ16sI", offset, len(raw), hashlib.md5(raw).digest(), 0))
        offset += len(raw)
    struct.pack_into("<Q", index, 24, len(index))
    with (project / "shadow.pck").open("wb", buffering=8*1024*1024) as out:
        out.write(index)
        out.writelines(entries.values())


def shadow(root, files, source):
    project, boot = root / "project", root / "boot"
    cache = project / ".godot"
    (cache / "imported").mkdir(parents=True)
    boot.mkdir()
    write(boot / "project.godot", 'config_version=5\n[application]\nconfig/name="BatonIsolationProbe"\n')
    write(boot / "prepare.gd", BOOT)
    classes = []
    for name, text in source.items():
        cls = re.search(r"(?m)^class_name\s+(\w+)", text)
        if cls:
            base = re.search(r"(?m)^extends\s+(\w+)", text)[1]
            classes.append(dict(base=base, **{"class": cls[1]}, icon="", is_abstract=False,
                                is_tool="@tool" in text, language="GDScript", path="res://" + name))
    entries = {".godot/global_script_class_cache.cfg": ("list=" + json.dumps(classes) + "\n").encode()}
    paths = [p for p in files if p in {"project.godot", "export_presets.cfg"} or p.startswith((*PRODUCTION, "data/", "assets/", "tests/"))]
    for directory in {Path(p).parent for p in paths}:
        (project / directory).mkdir(exist_ok=True, parents=True)

    def copy(name):
        # Copy each imported file together with its original sidecar. No writable hard links.
        if name + ".import" in files:
            return
        dest = project / name
        if not name.endswith(".import"):
            entries[name] = (ROOT / name).read_bytes()
            if name == "project.godot":
                dest.write_bytes(entries[name])
            return
        meta = (ROOT / name).read_bytes()
        entries[name] = meta
        src = name[:-7]
        text = meta.decode()
        require(f'source_file="res://{src}"' in text, f"sidecar source mismatch: {name}")
        match = re.search(r'(?m)^path="res://\.godot/imported/([^"/\\]+)"', text)
        require(match, f"unsupported sidecar: {name}")
        target = cache / "imported" / match[1]
        raw = (ROOT / src).read_bytes()
        entries[src] = raw
        if target.suffix == ".ctex":
            require('mipmaps/generate=true' not in text, f"unsupported mipmaps: {name}")
            entries[target.relative_to(project).as_posix()] = texture(raw)
        else:
            require(target.suffix in {".sample", ".mp3str", ".fontdata"}, f"unsupported asset: {name}")
            (project / src).write_bytes(raw)
            return [(project / src).as_posix(), target.as_posix()]

    with futures.ThreadPoolExecutor(12) as pool:
        pairs = [pair for pair in pool.map(copy, paths) if pair]
    write(boot / "pairs.json", json.dumps(pairs, ensure_ascii=False))
    return project, boot, entries


def execute(binary, project, profile, args, timeout=1800):
    profile.mkdir()
    env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile),
               XDG_DATA_HOME=str(profile), XDG_CONFIG_HOME=str(profile), XDG_CACHE_HOME=str(profile))
    cmd = [binary, "--headless", "--path", str(project), "--log-file", str(profile / "test.log"), *args]
    with subprocess.Popen(cmd, cwd=project, env=env, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, start_new_session=os.name != "nt") as proc:
        try:
            deadline = time.monotonic() + timeout
            while True:
                try:
                    out = proc.communicate(timeout=min(10, max(0, deadline-time.monotonic())))[0]
                    return proc.returncode, out.decode("utf-8", "replace")
                except subprocess.TimeoutExpired as exc:
                    # A script that cannot compile might never call quit().
                    if b"SCRIPT ERROR: Parse Error" in (exc.output or b""):
                        proc.kill()
                        return 1, proc.communicate()[0].decode("utf-8", "replace")
                    if time.monotonic() >= deadline:
                        raise
        except (subprocess.TimeoutExpired, KeyboardInterrupt) as exc:
            if os.name == "nt":
                subprocess.run(["taskkill", "/PID", str(proc.pid), "/T", "/F"], capture_output=True)
            else:
                os.killpg(proc.pid, 9)
            proc.kill()
            if isinstance(exc, KeyboardInterrupt):
                raise
            return 124, proc.communicate()[0].decode("utf-8", "replace")


def run(args, receipt, manifest, files, source):
    scenes = (manifest["fast_suite"].copy() if args.mode == "fast" else
              sorted("res://" + p for p in files if re.fullmatch(r"tests/test_[^/]+\.tscn", p)))
    for path in args.extra:
        name = path.replace("\\", "/").removeprefix("res://")
        name = (ROOT / name).resolve().relative_to(ROOT).as_posix()
        require(name.startswith("tests/") and name.endswith(".tscn") and name in files, f"invalid scene {path}")
        if "res://" + name not in scenes:
            scenes.append("res://" + name)
    # Start expensive integration scenarios first, keeping every selected scene.
    scenes.sort(key=lambda path: ("test_m3_events_" not in path, "test_baton23" not in path,
                                  "test_baton22_" not in path, "test_formal_save_" not in path))
    receipt["total"] = len(scenes)
    binary = godot_path()
    root = Path(tempfile.gettempdir()).resolve() / f"touhouark_verify_{os.getpid()}"
    before, previous = userdata_metadata(), processes()
    root.mkdir()
    try:
        project, boot, entries = shadow(root, files, source)
        status, log = execute(binary, boot, root / "probe", ["--script", "res://prepare.gd"], 60)
        receipt["script_errors"] += log.count("SCRIPT ERROR")
        receipt["timeout"] += int(status == 124)
        require(not status and "ISOLATED_RESOURCES_READY" in log and "ERROR:" not in log, log[-2500:])
        for asset in (project / ".godot/imported").iterdir():
            entries[asset.relative_to(project).as_posix()] = asset.read_bytes()
        writable = {scene for scene in scenes if b"res://.tmp" in entries.get(scene[6:-5] + ".gd", b"")}
        if writable:
            disk = materialize(project, entries)
        pack_project(project, entries)
        del entries
        print(f"Shadow ready. Running {len(scenes)} scenes with {args.workers} workers", flush=True)

        def test(pair):
            index, scene = pair
            t = time.monotonic()
            if scene in writable:
                status, log = execute(binary, disk, root / str(index), [scene])
            else:
                status, log = execute(binary, project, root / str(index),
                                      ["--main-pack", str(project / "shadow.pck"), scene])
            return scene, status, log, time.monotonic() - t

        with futures.ThreadPoolExecutor(args.workers) as pool:
            jobs = [pool.submit(test, pair) for pair in enumerate(scenes)]
            for job in futures.as_completed(jobs):
                scene, status, log, duration = job.result()
                errors = log.count("SCRIPT ERROR")
                receipt["script_errors"] += errors
                timed = status == 124 or bool(re.search(r"(?im)^.*WATCHDOG.*timeout", log))
                if timed:
                    receipt["timeout"] += 1
                elif status or errors or re.search(r"\bfailed\s*[:=]\s*[1-9]|\b[1-9]\d* failed\b(?!\s*[:=])", log, re.I):
                    receipt["failed"] += 1
                else:
                    receipt["tests_passed"] += 1
                    print(f"PASS {duration:.2f}s {scene}", flush=True)
                    continue
                lines = [l for l in log.splitlines() if re.search("SCRIPT ERROR|FAIL|timeout|Parse Error", l, re.I)]
                print(f"FAIL {duration:.2f}s {scene} exit={status}", *lines[:15], log[-500:], sep="\n", flush=True)
    finally:
        try:
            for attempt in range(5):
                try:
                    shutil.rmtree(root)
                    break
                except OSError:
                    if attempt == 4:
                        raise
                    time.sleep(.3)
        finally:
            receipt["leftover_temp_dirs"] = int(root.exists())
            receipt["leftover_headless_godot"] = len(processes() - previous)
            receipt["real_userdata_untouched"] = before == userdata_metadata()


def main():
    start = time.monotonic()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=["static", "fast", "release"], default="static")
    parser.add_argument("--extra", nargs="+", default=[])
    parser.add_argument("--workers", type=int, default=4)
    args = parser.parse_args()
    if args.workers < 1 or (args.extra and args.mode == "static"):
        parser.error("use positive workers and supply --extra only with fast/release")
    r = dict(mode=args.mode, static_ok=False, tests_passed=0, total=0, failed=0, timeout=0,
             script_errors=0, elapsed_sec=0, frozen_ok=False, fonts_missing=None,
             real_userdata_untouched=True, leftover_temp_dirs=0, leftover_headless_godot=0)
    try:
        data = static(r)
        print(f"Static OK in {time.monotonic()-start:.2f}s", flush=True)
        if args.mode != "static":
            run(args, r, *data)
    except (Exception, KeyboardInterrupt) as exc:
        print(f"ERROR: {type(exc).__name__}: {exc}", flush=True)
        r["failed"] += 1
    r["elapsed_sec"] = round(time.monotonic()-start, 2)
    print("=== VERIFY_BATON RECEIPT ===")
    for key, value in r.items():
        print(f"{key}={json.dumps(value) if not isinstance(value, str) else value}")
    return int(not r["static_ok"] or not r["real_userdata_untouched"] or r["tests_passed"] != r["total"]
               or any(r[k] for k in ("failed", "timeout", "script_errors", "leftover_temp_dirs", "leftover_headless_godot")))


if __name__ == "__main__":
    sys.exit(main())
