#!/usr/bin/env python3
"""Prepare a source-verified Lexbor candidate; this does not produce Native.lock."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import sys

from probe_lexbor import capture, snapshot


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--source", type=Path, required=True)
    ap.add_argument("--probe", type=Path, required=True)
    ap.add_argument("--output", type=Path, required=True)
    args = ap.parse_args()
    source, probe, out = args.source.resolve(), args.probe.resolve(), args.output.resolve()
    if not source.is_dir() or not probe.is_dir() or out.exists() or source in out.parents or probe in out.parents:
        raise ValueError("source, completed probe and fresh independent output required")
    before = snapshot(source)
    if before != json.loads((probe / "source-before.json").read_text()):
        raise ValueError("source does not match the completed diagnostic")
    report = json.loads((probe / "result.json").read_text())
    if (not report.get("sourceUnchanged") or (report.get("build") or {}).get("exit") != 0 or
        (report.get("run") or {}).get("exit") != 0 or (report.get("prefixedBuild") or {}).get("exit") != 0 or
        (report.get("prefixedRun") or {}).get("exit") != 0 or
        not (report.get("prefixedSymbols") or {}).get("matchesOriginalSet") or
        (report.get("prefixedSymbols") or {}).get("unexpectedGlobals") != []):
        raise ValueError("source/prefix diagnostic has not completed")
    names = sorted(set(re.findall(r"\b_((?:lexbor|lxb)_[A-Za-z0-9_]+)$",(probe / "symbols.log").read_text(),re.M)))
    expected = "".join("#define " + name + " scc_" + name + "\n" for name in names)
    if not names or (probe / "probe-prefix.h").read_text() != expected:
        raise ValueError("prefix mapping differs from actual diagnostic symbols")
    env = os.environ.copy()
    env["DEVELOPER_DIR"] = "/Applications/Xcode.app/Contents/Developer"
    for binary, log in [("lexbor-source-probe","symbols.log"),
                        ("lexbor-prefixed-probe","prefixed-symbols.log")]:
        actual = capture(["xcrun","nm","-gU",str(probe / binary)],env=env)
        if actual.returncode or actual.stdout != (probe / log).read_text():
            raise ValueError("diagnostic binary no longer matches its symbol observation")
        if binary == "lexbor-prefixed-probe":
            prefixed = sorted(set(re.findall(r"\b_scc_((?:lexbor|lxb)_[A-Za-z0-9_]+)$",actual.stdout,re.M)))
            exports = [line.split()[-1] for line in actual.stdout.splitlines() if line.split()]
            unexpected = [name for name in exports if name not in ("_main","__mh_execute_header") and
                          not name.startswith(("_scc_lexbor_","_scc_lxb_"))]
            if prefixed != names or unexpected:
                raise ValueError("actual prefixed diagnostic symbol set differs")
    out.mkdir(parents=True)
    prefix = out / "source/scc_lexbor_prefix.h"
    prefix.parent.mkdir(parents=True)
    prefix.write_text(expected)
    generated = []
    for row in before["files"]:
        relative = row["path"]
        dest = out / relative
        dest.parent.mkdir(parents=True, exist_ok=True)
        data = (source / relative).read_bytes()
        modified = relative.endswith(".c")
        if modified:
            data = (b"/* Content Collections: generated symbol-prefix include; see preparation.json. */\n"
                    b"#include \"scc_lexbor_prefix.h\"\n" + data)
        dest.write_bytes(data)
        generated.append({"path":relative,"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest(),
                          "upstreamGitBlob":row["gitBlob"],"prefixIncludeAdded":modified})
    generated.append({"path":"source/scc_lexbor_prefix.h","bytes":prefix.stat().st_size,
                      "sha256":hashlib.sha256(prefix.read_bytes()).hexdigest(),
                      "upstreamGitBlob":None,"prefixIncludeAdded":False})
    after = snapshot(source)
    if before != after:
        raise ValueError("source changed during preparation; candidate is not usable")
    manifest = {"format":"scc-lexbor-prepared-candidate-v1","qualified":False,
                "sourceRevision":before["revision"],"sourceTree":before["tree"],
                "sourceUnits":before["sourceUnits"],"sourceUnchanged":True,
                "symbolCount":len(names),"prefixSHA256":hashlib.sha256(prefix.read_bytes()).hexdigest(),
                "scope":"source preparation candidate only; no wrapper, Native.lock or accepted HTML",
                "files":sorted(generated,key=lambda x:x["path"])}
    (out / "preparation.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print(json.dumps({"sourceUnits":len(before["sourceUnits"]),"files":len(generated),
                      "symbols":len(names),"qualified":False}))
    return 0


if __name__ == "__main__":
    try: sys.exit(main())
    except (OSError,ValueError) as error:
        print(str(error),file=sys.stderr); sys.exit(1)
