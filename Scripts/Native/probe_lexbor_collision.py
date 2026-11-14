#!/usr/bin/env python3
"""Check side-by-side link of diagnostic Lexbor symbol families; not a native lock."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import re
import sys

from probe_lexbor import ROOT, capture, snapshot


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--source", type=Path, required=True)
    ap.add_argument("--probe", type=Path, required=True)
    ap.add_argument("--output", type=Path, required=True)
    args = ap.parse_args()
    source, prior, out = args.source.resolve(), args.probe.resolve(), args.output.resolve()
    if not source.is_dir() or not prior.is_dir() or out.exists() or source in out.parents or prior in out.parents:
        raise ValueError("source, completed probe and fresh independent output required")
    before = snapshot(source)
    expected = json.loads((prior / "source-before.json").read_text())
    result = json.loads((prior / "result.json").read_text())
    if (before != expected or not result.get("sourceUnchanged") or
        not result.get("prefixedSymbols",{}).get("matchesOriginalSet") or
        result.get("prefixedSymbols",{}).get("unexpectedGlobals") != []):
        raise ValueError("source or prior namespace diagnostic does not match")
    names = sorted(set(re.findall(r"\b_((?:lexbor|lxb)_[A-Za-z0-9_]+)$",(prior / "symbols.log").read_text(),re.M)))
    expected_header = "".join("#define " + name + " scc_" + name + "\n" for name in names)
    prefix = prior / "probe-prefix.h"
    if not names or prefix.read_text() != expected_header:
        raise ValueError("prefix header does not match actual upstream symbols")
    out.mkdir(parents=True)
    env = os.environ.copy(); env.pop("SWIFTCI_USE_LOCAL_DEPS",None)
    env["DEVELOPER_DIR"] = "/Applications/Xcode.app/Contents/Developer"
    sdk = env["DEVELOPER_DIR"] + "/Platforms/MacOSX.platform/Developer/SDKs/MacOSX27.2.sdk"
    base = ["xcrun","clang","-std=c11","-O0","-target","arm64-apple-macos27.0","-isysroot",sdk,
            "-DLEXBOR_STATIC","-DLEXBOR_WITHOUT_THREADS","-D_POSIX_C_SOURCE=199309L","-D_DEFAULT_SOURCE","-D_BSD_SOURCE",
            "-I",str(source / "source")]
    jobs = []
    for family in ("original","prefixed"):
        directory = out / family; directory.mkdir()
        for unit in before["sourceUnits"]:
            key = hashlib.sha256(unit.encode()).hexdigest()[:24]
            argv = base + (["-include",str(prefix)] if family == "prefixed" else [])
            argv += ["-c",str(source / unit),"-o",str(directory / (key+".o"))]
            jobs.append((family,unit,argv))
    def compile_one(job):
        family, unit, argv = job
        p = capture(argv,cwd=ROOT,env=env)
        return {"family":family,"unit":unit,"argv":argv,"exit":p.returncode,"output":p.stdout}
    with ThreadPoolExecutor(max_workers=4) as pool:
        compiled = list(pool.map(compile_one,jobs))
    (out / "compile.json").write_text(json.dumps(compiled,indent=2)+"\n")
    if any(x["exit"] for x in compiled):
        raise ValueError("a source unit failed to compile; see compile.json")
    commands = []
    for family in ("original","prefixed"):
        objects = sorted(str(p) for p in (out / family).glob("*.o"))
        archive = out / (family+".a")
        argv = ["xcrun","ar","-rcs",str(archive)] + objects
        p = capture(argv,cwd=ROOT,env=env);commands.append({"argv":argv,"exit":p.returncode,"output":p.stdout})
        if p.returncode: raise ValueError("archive construction failed")
    binary = out / "lexbor-collision-probe"
    argv = base + [str(ROOT / "Tests/NativeHTML/LexborCollisionProbe.c"),"-Wl,-all_load",
                   str(out / "original.a"),str(out / "prefixed.a"),"-o",str(binary)]
    p = capture(argv,cwd=ROOT,env=env);commands.append({"argv":argv,"exit":p.returncode,"output":p.stdout})
    if p.returncode:
        (out / "commands.json").write_text(json.dumps(commands,indent=2)+"\n")
        raise ValueError("side-by-side link failed")
    run = capture([str(binary)],cwd=ROOT,env=env)
    symbols = capture(["xcrun","nm","-gU",str(binary)],cwd=ROOT,env=env)
    (out / "symbols.log").write_text(symbols.stdout)
    original = sorted(set(re.findall(r"\b_((?:lexbor|lxb)_[A-Za-z0-9_]+)$",symbols.stdout,re.M)))
    prefixed = sorted(set(re.findall(r"\b_scc_((?:lexbor|lxb)_[A-Za-z0-9_]+)$",symbols.stdout,re.M)))
    after = snapshot(source)
    summary = {"scope":"unshipped diagnostic, not a final namespace or external-consumer qualification",
               "unitCountPerFamily":len(before["sourceUnits"]),"mappedSymbols":len(names),
               "originalMatches":original == names,"prefixedMatches":prefixed == names,
               "sourceUnchanged":before == after,"run":{"argv":[str(binary)],"exit":run.returncode,"output":run.stdout},
               "symbols":{"argv":["xcrun","nm","-gU",str(binary)],"exit":symbols.returncode},
               "prefixSHA256":hashlib.sha256(prefix.read_bytes()).hexdigest()}
    (out / "commands.json").write_text(json.dumps(commands,indent=2)+"\n")
    (out / "result.json").write_text(json.dumps(summary,indent=2)+"\n")
    print(json.dumps(summary))
    return 0 if run.returncode == 0 and symbols.returncode == 0 and original == names and prefixed == names and before == after else 1


if __name__ == "__main__":
    try: sys.exit(main())
    except (OSError, ValueError) as error:
        print(str(error),file=sys.stderr); sys.exit(1)
