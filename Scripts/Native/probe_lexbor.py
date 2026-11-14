#!/usr/bin/env python3
"""Compile an unvendored pinned Lexbor diagnostic; never generate Native.lock."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
REVISION = "f4cbbcd91359a0ec9499e3ce7e263de629482d61"
MODULES = ("core", "dom", "ns", "tag", "html")


def capture(argv, cwd=None, env=None):
    return subprocess.run(argv, cwd=cwd, env=env, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, text=True, check=False)


def snapshot(source):
    p = capture(["git", "rev-parse", "HEAD"], cwd=source)
    if p.returncode or p.stdout.strip() != REVISION:
        raise ValueError("source checkout does not match the selected Lexbor revision")
    status = capture(["git", "status", "--porcelain", "--untracked-files=all"], cwd=source)
    if status.returncode or status.stdout:
        raise ValueError("Lexbor checkout is not clean")
    tree = capture(["git", "rev-parse", "HEAD^{tree}"], cwd=source)
    if tree.returncode:
        raise ValueError("cannot read Lexbor tree identity")
    prefixes = ["source/lexbor/" + module for module in MODULES]
    prefixes += ["source/lexbor/ports/posix/lexbor/core", "LICENSE", "NOTICE"]
    listed = capture(["git","ls-tree","-r","-z","--full-tree","HEAD","--"] + prefixes, cwd=source)
    if listed.returncode:
        raise ValueError("cannot inspect pinned Lexbor tree")
    files = []
    for entry in sorted(x for x in listed.stdout.split("\0") if x):
        metadata, relative = entry.split("\t",1)
        mode, kind, blob = metadata.split(" ")
        if kind != "blob" or mode not in ("100644","100755"):
            raise ValueError("non-regular source in pinned Lexbor tree")
        path = source / relative
        for part in (path, *path.parents):
            if part == source: break
            if part.is_symlink(): raise ValueError("symlink in candidate input")
        if source not in path.resolve().parents or not path.is_file():
            raise ValueError("missing or escaped pinned Lexbor source")
        data = path.read_bytes()
        git_blob = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        if git_blob != blob:
            raise ValueError("source bytes do not match pinned Git blob: " + relative)
        files.append({"path":relative, "bytes":len(data), "gitBlob":blob,
                      "sha256":hashlib.sha256(data).hexdigest()})
    units = [x["path"] for x in files if x["path"].endswith(".c")]
    if not units:
        raise ValueError("empty Lexbor source candidate")
    return {"revision":REVISION, "tree":tree.stdout.strip(), "modules":list(MODULES),
            "qualified":False, "files":files, "sourceUnits":units}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--source", type=Path, required=True)
    ap.add_argument("--output", type=Path, required=True)
    args = ap.parse_args()
    source, out = args.source.resolve(), args.output.resolve()
    if not source.is_dir() or out.exists() or source == out or source in out.parents:
        raise ValueError("clean source and fresh output outside the source tree required")
    before = snapshot(source)
    out.mkdir(parents=True)
    (out / "source-before.json").write_text(json.dumps(before,indent=2)+"\n")
    env = os.environ.copy()
    env.pop("SWIFTCI_USE_LOCAL_DEPS", None)
    env["DEVELOPER_DIR"] = "/Applications/Xcode.app/Contents/Developer"
    sdk = env["DEVELOPER_DIR"] + "/Platforms/MacOSX.platform/Developer/SDKs/MacOSX27.2.sdk"
    binary = out / "lexbor-source-probe"
    argv = ["xcrun", "clang", "-std=c11", "-O0", "-g", "-target", "arm64-apple-macos27.0",
            "-isysroot", sdk, "-DLEXBOR_STATIC", "-DLEXBOR_WITHOUT_THREADS", "-D_POSIX_C_SOURCE=199309L",
            "-D_DEFAULT_SOURCE", "-D_BSD_SOURCE", "-I", str(source / "source")]
    argv += [str(source / unit) for unit in before["sourceUnits"]]
    argv += [str(ROOT / "Tests/NativeHTML/LexborSourceProbe.c"), "-o", str(binary)]
    build = capture(argv, cwd=ROOT, env=env)
    (out / "build.log").write_text(build.stdout)
    result = {"scope":"unprefixed upstream source diagnostic; not vendoring or qualification",
              "build":{"argv":argv,"exit":build.returncode}, "run":None}
    if build.returncode == 0:
        run = capture([str(binary)], cwd=ROOT, env=env)
        (out / "run.log").write_text(run.stdout)
        result["run"] = {"argv":[str(binary)], "exit":run.returncode}
        symbols = capture(["xcrun", "nm", "-gU", str(binary)], cwd=ROOT, env=env)
        (out / "symbols.log").write_text(symbols.stdout)
        result["symbols"] = {"argv":["xcrun","nm","-gU",str(binary)],"exit":symbols.returncode}
        # Diagnostic namespace feasibility only. This map comes from the
        # actual unprefixed binary and is applied to the same source units and
        # public C declarations. The final target needs its own complete
        # object/archive and external-link audit, not this probe's inference.
        names = sorted(set(re.findall(r"\b_((?:lexbor|lxb)_[A-Za-z0-9_]+)$", symbols.stdout, re.M)))
        exported = [line.split()[-1] for line in symbols.stdout.splitlines() if line.split()]
        unexpected = [name for name in exported if name not in ("_main","__mh_execute_header") and
                      not name.startswith(("_lexbor_","_lxb_"))]
        if not names or symbols.returncode or unexpected:
            raise ValueError("missing or unexpected actual global symbols in namespace diagnostic")
        prefix = out / "probe-prefix.h"
        prefix.write_text("".join("#define " + name + " scc_" + name + "\n" for name in names))
        prefixed_binary = out / "lexbor-prefixed-probe"
        prefix_argv = argv[:2] + ["-include",str(prefix)] + argv[2:-1] + [str(prefixed_binary)]
        prefixed_build = capture(prefix_argv,cwd=ROOT,env=env)
        (out / "prefixed-build.log").write_text(prefixed_build.stdout)
        result["prefixedBuild"] = {"argv":prefix_argv,"exit":prefixed_build.returncode,
                                   "mappedSymbols":len(names)}
        if prefixed_build.returncode == 0:
            prefixed_run = capture([str(prefixed_binary)],cwd=ROOT,env=env)
            (out / "prefixed-run.log").write_text(prefixed_run.stdout)
            prefixed_symbols = capture(["xcrun","nm","-gU",str(prefixed_binary)],cwd=ROOT,env=env)
            (out / "prefixed-symbols.log").write_text(prefixed_symbols.stdout)
            remaining = sorted(set(re.findall(r"\b_((?:lexbor|lxb)_[A-Za-z0-9_]+)$",prefixed_symbols.stdout,re.M)))
            mapped = sorted(set(re.findall(r"\b_scc_((?:lexbor|lxb)_[A-Za-z0-9_]+)$",prefixed_symbols.stdout,re.M)))
            prefixed_exports = [line.split()[-1] for line in prefixed_symbols.stdout.splitlines() if line.split()]
            unexpected_prefixed = [name for name in prefixed_exports if name not in ("_main","__mh_execute_header") and
                                   not name.startswith(("_scc_lexbor_","_scc_lxb_"))]
            result["prefixedRun"] = {"argv":[str(prefixed_binary)],"exit":prefixed_run.returncode}
            result["prefixedSymbols"] = {"argv":["xcrun","nm","-gU",str(prefixed_binary)],
                "exit":prefixed_symbols.returncode,"remainingUnprefixed":remaining,
                "unexpectedGlobals":unexpected_prefixed,"mappedCount":len(mapped),"matchesOriginalSet":mapped == names}
    after = snapshot(source)
    (out / "source-after.json").write_text(json.dumps(after,indent=2)+"\n")
    result["sourceUnchanged"] = before == after
    (out / "result.json").write_text(json.dumps(result,indent=2)+"\n")
    print(json.dumps({"sourceUnits":len(before["sourceUnits"]),"buildExit":build.returncode,
                      "runExit":result["run"]["exit"] if result["run"] else None,
                      "sourceUnchanged":result["sourceUnchanged"],"qualified":False}))
    prefixed_ok = (result.get("prefixedBuild",{}).get("exit") == 0 and
                   result.get("prefixedRun",{}).get("exit") == 0 and
                   result.get("prefixedSymbols",{}).get("exit") == 0 and
                   not result.get("prefixedSymbols",{}).get("remainingUnprefixed") and
                   not result.get("prefixedSymbols",{}).get("unexpectedGlobals") and
                   result.get("prefixedSymbols",{}).get("matchesOriginalSet"))
    return 0 if build.returncode == 0 and result["run"]["exit"] == 0 and result["sourceUnchanged"] and prefixed_ok else 1


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
