import { readFile } from 'node:fs/promises';
import { WASI } from 'node:wasi';
import { resolve } from 'node:path';
const path = resolve(process.argv[2]);
const wasi = new WASI({version: 'preview1', args: [path], env: {}, preopens: {}, returnOnExit: true});
const module = await WebAssembly.compile(await readFile(path));
const instance = await WebAssembly.instantiate(module, wasi.getImportObject());
process.exitCode = wasi.start(instance);
