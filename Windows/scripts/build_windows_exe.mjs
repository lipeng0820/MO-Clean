import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const pkg = JSON.parse(fs.readFileSync(path.join(rootDir, 'package.json'), 'utf8'));
const version = pkg.version;

const releaseDir = path.join(rootDir, 'release');
const unpackedDir = path.join(releaseDir, 'win-unpacked');
const nsiScript = path.join(rootDir, 'build', 'installer.nsi');
const iconFile = path.join(rootDir, 'build', 'icon.ico');
const outExe = path.join(releaseDir, `MO-Clean-${version}-win-x64-setup.exe`);

function findMakensis() {
  const candidates = [
    process.env.MAKENSIS_PATH,
    '/opt/homebrew/bin/makensis',
    '/usr/local/bin/makensis',
    'makensis',
    'C:\\Program Files (x86)\\NSIS\\makensis.exe',
    'C:\\Program Files\\NSIS\\makensis.exe',
  ].filter(Boolean);

  for (const bin of candidates) {
    const check = spawnSync(bin, ['-VERSION'], { encoding: 'utf8' });
    if (check.status === 0) {
      return { bin, version: (check.stdout || check.stderr || '').trim() };
    }
  }
  throw new Error('makensis not found. Install via `brew install makensis` (macOS) or NSIS (Windows).');
}

function sha256File(filePath) {
  const hash = crypto.createHash('sha256');
  hash.update(fs.readFileSync(filePath));
  return hash.digest('hex');
}

if (!fs.existsSync(unpackedDir)) {
  console.log('▶ Building unpacked Windows x64 Electron payload...');
  execFileSync('npx', ['electron-builder', '--win', '--x64', '--dir', '--config', 'electron-builder.yml'], {
    cwd: rootDir,
    stdio: 'inherit',
    env: { ...process.env, CSC_IDENTITY_AUTO_DISCOVERY: 'false' },
  });
}

const { bin: makensisBin, version: nsisVer } = findMakensis();
console.log(`▶ Compiling Windows 11 x64 Setup EXE with ${makensisBin} (${nsisVer})...`);

execFileSync(
  makensisBin,
  [
    `-DAPP_VERSION=${version}`,
    `-DSOURCE_DIR=${unpackedDir}`,
    `-DOUT_FILE=${outExe}`,
    `-DICON_FILE=${iconFile}`,
    nsiScript,
  ],
  { cwd: rootDir, stdio: 'inherit' }
);

if (!fs.existsSync(outExe)) {
  throw new Error(`Expected output installer not found: ${outExe}`);
}

const sizeMB = (fs.statSync(outExe).size / 1e6).toFixed(1);
const sha = sha256File(outExe);
console.log('');
console.log('==============================================================================');
console.log(`✓ Windows Setup EXE : ${outExe}`);
console.log(`✓ Size              : ${sizeMB} MB`);
console.log(`✓ SHA-256           : ${sha}`);
console.log('==============================================================================');
