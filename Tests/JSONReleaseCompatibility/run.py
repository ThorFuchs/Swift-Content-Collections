#!/usr/bin/env python3
"""Compare the released public JSON/JSONStreaming products on native and WASI."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
RELEASES = {
    '1.8.0': '66718f11514d8c555f6a6b0ecc738e5029405a55',
    '1.9.0': 'f2a0d12da7028edfbcb0cb307f19a921a3a12d03',
}


def run(command, env, log):
    result = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
    log.write_bytes(result.stdout)
    if result.returncode != 0:
        raise RuntimeError(f'{command[0]} failed ({result.returncode}); see {log}')
    return result.stdout


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--work-dir', type=Path, required=True, help='New, empty task-owned directory')
    parser.add_argument('--sdk', default='swift-6.4.2-RELEASE_wasm')
    parser.add_argument('--wasi-toolchain', default='org.swift.642202610261a')
    args = parser.parse_args()
    root = args.work_dir.resolve()
    root.mkdir(parents=True, exist_ok=False)
    cache = root / 'module-cache'
    cache.mkdir()
    env = os.environ.copy()
    env.pop('SWIFTCI_USE_LOCAL_DEPS', None)
    env['CLANG_MODULE_CACHE_PATH'] = env['SWIFT_MODULECACHE_PATH'] = str(cache)
    wasi_env = dict(env, TOOLCHAINS=args.wasi_toolchain)
    run(['swift', '--version'], env, root / 'native-toolchain.log')
    run(['xcrun', 'swift', '--version'], wasi_env, root / 'wasi-toolchain.log')
    run(['node', '--version'], env, root / 'node-version.log')
    for version, revision in RELEASES.items():
        pkg = root / version
        source = pkg / 'Sources' / 'Probe'
        source.mkdir(parents=True)
        (source / 'Probe.swift').write_bytes((HERE / 'Probe.swift').read_bytes())
        define = '.define("JSON_19"),' if version == '1.9.0' else ''
        manifest = '''// swift-tools-version: 6.4
import PackageDescription
let package = Package(name:"JSONCompatibilityProbe", platforms:[.macOS("27.0")],
    dependencies:[.package(url:"https://github.com/ThorFuchs/Swift-JSON.git",exact:"%s")],
    targets:[.executableTarget(name:"Probe",dependencies:[.product(name:"JSON",package:"Swift-JSON"),
        .product(name:"JSONStreaming",package:"Swift-JSON")],swiftSettings:[%s.swiftLanguageMode(.v6)])])
''' % (version, define)
        (pkg / 'Package.swift').write_text(manifest)
        scratch = root / ('build-' + version)
        base = ['--disable-sandbox', '--package-path', str(pkg), '--scratch-path', str(scratch)]
        run(['swift', 'package', *base, 'resolve'], env, root / (version + '-resolve.log'))
        pins = json.loads((pkg / 'Package.resolved').read_text())['pins']
        if (len(pins) != 1 or pins[0]['identity'] != 'swift-json'
                or pins[0].get('kind') != 'remoteSourceControl'
                or pins[0].get('location') != 'https://github.com/ThorFuchs/Swift-JSON.git'
                or pins[0]['state'].get('revision') != revision
                or pins[0]['state'].get('version') != version):
            raise RuntimeError(f'{version}: resolved identity differs from release tag')
        options = ['--force-resolved-versions', '--jobs', '2', '-Xswiftc', '-j2']
        run(['swift', 'build', *base, *options], env, root / (version + '-native-build.log'))
        native = scratch / 'out/Products/Debug/Probe'
        run([str(native)], env, root / (version + '-native-run.log'))
        run(['xcrun', 'swift', 'build', *base, '--swift-sdk', args.sdk, *options], wasi_env, root / (version + '-wasi-build.log'))
        module = scratch / 'out/Products/Debug-webassembly-wasm32/Probe.wasm'
        run(['node', str(HERE / 'run-node.mjs'), str(module)], env, root / (version + '-wasi-run.log'))
        print(f'{version}: native + WASI Node passed; wasm sha256 {hashlib.sha256(module.read_bytes()).hexdigest()}', flush=True)
    print(f'Logs and genuine locks: {root}')


if __name__ == '__main__':
    main()
