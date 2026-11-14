#!/usr/bin/env python3
"""Compile and collision-test a prepared candidate; this does not qualify HTML."""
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
    ap.add_argument("--source",type=Path,required=True)
    ap.add_argument("--prepared",type=Path,required=True)
    ap.add_argument("--original-collision",type=Path,required=True)
    ap.add_argument("--output",type=Path,required=True)
    args = ap.parse_args()
    source, prepared, original, out = (x.resolve() for x in
                                       (args.source,args.prepared,args.original_collision,args.output))
    if (not source.is_dir() or not prepared.is_dir() or not original.is_dir() or out.exists() or
        any(parent in out.parents for parent in (source,prepared,original))):
        raise ValueError("source, prepared candidate, prior link and fresh independent output required")
    before = snapshot(source)
    manifest_bytes = (prepared / "preparation.json").read_bytes()
    manifest = json.loads(manifest_bytes)
    if (manifest.get("qualified") is not False or manifest.get("sourceRevision") != before["revision"] or
        manifest.get("sourceTree") != before["tree"] or manifest.get("sourceUnits") != before["sourceUnits"]):
        raise ValueError("prepared candidate does not match selected source")
    entries = {row["path"]:row for row in manifest["files"]}
    expected_paths = {row["path"] for row in before["files"]} | {"source/scc_lexbor_prefix.h"}
    actual_paths = set()
    for path in prepared.rglob("*"):
        if path.is_symlink(): raise ValueError("symlink in prepared source")
        relative = path.relative_to(prepared).as_posix()
        if path.is_file() and relative != "preparation.json": actual_paths.add(relative)
    if len(entries) != len(manifest["files"]) or set(entries) != expected_paths or actual_paths != expected_paths:
        raise ValueError("prepared file inventory mismatch")
    prefix = prepared / "source/scc_lexbor_prefix.h"
    if hashlib.sha256(prefix.read_bytes()).hexdigest() != manifest["prefixSHA256"]:
        raise ValueError("prepared prefix hash mismatch")
    for row in before["files"]:
        dest = prepared / row["path"]
        if dest.is_symlink() or prepared not in dest.resolve().parents:
            raise ValueError("symlink or escaped prepared source")
        data = (source / row["path"]).read_bytes()
        if row["path"].endswith(".c"):
            data = (b"/* Content Collections: generated symbol-prefix include; see preparation.json. */\n"
                    b"#include \"scc_lexbor_prefix.h\"\n" + data)
        if dest.read_bytes() != data or hashlib.sha256(data).hexdigest() != entries[row["path"]]["sha256"]:
            raise ValueError("prepared source differs from its pinned transformation")
    prior = json.loads((original / "result.json").read_text())
    if not (prior.get("sourceUnchanged") and prior.get("originalMatches") and
            prior.get("prefixedMatches") and prior.get("prefixSHA256") == manifest["prefixSHA256"]):
        raise ValueError("original collision witness does not match prepared mapping")
    out.mkdir(parents=True)
    env = os.environ.copy(); env.pop("SWIFTCI_USE_LOCAL_DEPS",None)
    env["DEVELOPER_DIR"] = "/Applications/Xcode.app/Contents/Developer"
    sdk = env["DEVELOPER_DIR"] + "/Platforms/MacOSX.platform/Developer/SDKs/MacOSX27.2.sdk"
    base = ["xcrun","clang","-std=c11","-O0","-target","arm64-apple-macos27.0","-isysroot",sdk,
            "-DLEXBOR_STATIC","-DLEXBOR_WITHOUT_THREADS","-D_POSIX_C_SOURCE=199309L",
            "-D_DEFAULT_SOURCE","-D_BSD_SOURCE","-I",str(prepared / "source")]
    objdir = out / "objects"; objdir.mkdir()
    def compile_one(unit):
        key = hashlib.sha256(unit.encode()).hexdigest()[:24]
        argv = base + ["-c",str(prepared / unit),"-o",str(objdir / (key+".o"))]
        p = capture(argv,cwd=ROOT,env=env)
        return {"unit":unit,"argv":argv,"exit":p.returncode,"output":p.stdout}
    with ThreadPoolExecutor(max_workers=4) as pool:
        compiled = list(pool.map(compile_one,manifest["sourceUnits"]))
    (out / "compile.json").write_text(json.dumps(compiled,indent=2)+"\n")
    if any(x["exit"] for x in compiled): raise ValueError("prepared unit failed to compile")
    archive = out / "prepared.a";objects = sorted(str(p) for p in objdir.glob("*.o"))
    commands = []
    def command(argv):
        p = capture(argv,cwd=ROOT,env=env)
        commands.append({"argv":argv,"exit":p.returncode,"output":p.stdout})
        return p
    if command(["xcrun","ar","-rcs",str(archive)]+objects).returncode: raise ValueError("archive failed")
    probe = out / "prepared-parser-probe"
    # The diagnostic driver includes upstream declarations, so the test alone
    # applies the mapping at its boundary. Prepared .c units require no -include.
    if command(base+["-include",str(prefix),str(ROOT / "Tests/NativeHTML/LexborSourceProbe.c"),
                     "-Wl,-all_load",str(archive),"-o",str(probe)]).returncode: raise ValueError("parser probe link failed")
    probe_run = command([str(probe)])
    probe_symbols = command(["xcrun","nm","-gU",str(probe)])
    (out / "parser-symbols.log").write_text(probe_symbols.stdout)
    original_names = sorted(set(re.findall(r"\b_((?:lexbor|lxb)_[A-Za-z0-9_]+)$",probe_symbols.stdout,re.M)))
    prefixed_names = sorted(set(re.findall(r"\b_scc_((?:lexbor|lxb)_[A-Za-z0-9_]+)$",probe_symbols.stdout,re.M)))
    parser_exports = [line.split()[-1] for line in probe_symbols.stdout.splitlines() if line.split()]
    parser_unexpected = [name for name in parser_exports if name not in ("_main","__mh_execute_header") and
                         not name.startswith(("_scc_lexbor_","_scc_lxb_"))]
    collision = out / "prepared-collision-probe"
    link = base+[str(ROOT / "Tests/NativeHTML/LexborCollisionProbe.c"),"-Wl,-all_load",
                 str(original / "original.a"),str(archive),"-o",str(collision)]
    if command(link).returncode: raise ValueError("prepared collision link failed")
    collision_run = command([str(collision)])
    collision_symbols = command(["xcrun","nm","-gU",str(collision)])
    (out / "collision-symbols.log").write_text(collision_symbols.stdout)
    both_original = sorted(set(re.findall(r"\b_((?:lexbor|lxb)_[A-Za-z0-9_]+)$",collision_symbols.stdout,re.M)))
    both_prefixed = sorted(set(re.findall(r"\b_scc_((?:lexbor|lxb)_[A-Za-z0-9_]+)$",collision_symbols.stdout,re.M)))
    collision_exports = [line.split()[-1] for line in collision_symbols.stdout.splitlines() if line.split()]
    collision_unexpected = [name for name in collision_exports if name not in ("_main","__mh_execute_header") and
                            not name.startswith(("_scc_lexbor_","_scc_lxb_","_lexbor_","_lxb_"))]
    expected = sorted(re.findall(r"^#define ((?:lexbor|lxb)_[A-Za-z0-9_]+) scc_",prefix.read_text(),re.M))
    after = snapshot(source)
    after_paths = set()
    prepared_unchanged = True
    for path in prepared.rglob("*"):
        if path.is_symlink(): prepared_unchanged = False; continue
        relative = path.relative_to(prepared).as_posix()
        if path.is_file() and relative != "preparation.json": after_paths.add(relative)
    if after_paths != expected_paths:
        prepared_unchanged = False
    for relative, row in entries.items():
        path = prepared / relative
        if (not path.is_file() or path.is_symlink() or
            hashlib.sha256(path.read_bytes()).hexdigest() != row["sha256"]):
            prepared_unchanged = False
    if (prepared / "preparation.json").read_bytes() != manifest_bytes:
        prepared_unchanged = False
    summary = {"scope":"prepared source diagnostic only; not an integrated native target or Native.lock",
               "sourceUnits":len(manifest["sourceUnits"]),"withoutCompilerPrefixInjection":True,
               "preparedSHA256":hashlib.sha256((prepared / "preparation.json").read_bytes()).hexdigest(),
               "originalArchiveSHA256":hashlib.sha256((original / "original.a").read_bytes()).hexdigest(),
               "parserExit":probe_run.returncode,"parserOutput":probe_run.stdout,
               "collisionExit":collision_run.returncode,"collisionOutput":collision_run.stdout,
               "parserNoOriginalSymbols":not original_names,"parserPrefixedMatches":prefixed_names == expected,
               "parserUnexpectedGlobals":parser_unexpected,"collisionUnexpectedGlobals":collision_unexpected,
               "collisionOriginalMatches":both_original == expected,"collisionPrefixedMatches":both_prefixed == expected,
               "sourceUnchanged":before == after,"preparedUnchanged":prepared_unchanged}
    (out / "commands.json").write_text(json.dumps(commands,indent=2)+"\n")
    (out / "result.json").write_text(json.dumps(summary,indent=2)+"\n")
    print(json.dumps(summary))
    return 0 if (probe_run.returncode == 0 and collision_run.returncode == 0 and probe_symbols.returncode == 0 and
                 collision_symbols.returncode == 0 and not original_names and prefixed_names == expected and
                 not parser_unexpected and not collision_unexpected and both_original == expected and
                 both_prefixed == expected and before == after and prepared_unchanged) else 1


if __name__ == "__main__":
    try: sys.exit(main())
    except (OSError,ValueError,KeyError) as error:
        print(str(error),file=sys.stderr);sys.exit(1)
