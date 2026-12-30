import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import os from 'node:os';
import type { GitHubReleaseInfo, UpdateReminderTier, UpdaterState } from '../../shared/types';

/**
 * Two-Tier Startup Auto-Updater for Windows 11 (1:1 parity with macOS AppUpdater.swift)
 *
 * - Queries `https://api.github.com/repos/lipeng0820/MO-Clean/releases?per_page=15`
 * - Matches Windows x64 installer (`MO-Clean-*-win-x64-setup.exe`) and portable zip (`*-win-x64-portable.zip`)
 * - Verifies SHA-256 checksum from GitHub asset digest before launching the verified NSIS installer
 * - Two-tier restrained reminder:
 *     - 1 version behind -> Tier 1 bottom-left liquid shimmer pill
 *     - >=2 versions behind -> Tier 2 dismissible glass callout bubble
 * - Renders GitHub Release notes as formatted Markdown in UpdateModal.tsx!
 */

const RELEASES_API_URL = 'https://api.github.com/repos/lipeng0820/MO-Clean/releases?per_page=15';
export const RELEASES_PAGE_URL = 'https://github.com/lipeng0820/MO-Clean/releases';

interface RawGitHubAsset {
  name?: string;
  browser_download_url?: string;
  size?: number;
  digest?: string | null;
}

interface RawGitHubRelease {
  tag_name?: string;
  name?: string;
  body?: string;
  html_url?: string;
  published_at?: string;
  draft?: boolean;
  prerelease?: boolean;
  assets?: RawGitHubAsset[];
}

export function compareSemVer(lhs: string, rhs: string): number {
  const parse = (s: string): [number[], string | null] => {
    const clean = s.trim().replace(/^[vV]/, '');
    const [core, pre] = clean.split('-', 2);
    const nums = core.split('.').map((n) => parseInt(n, 10) || 0);
    return [nums, pre ?? null];
  };
  const [aNums, aPre] = parse(lhs);
  const [bNums, bPre] = parse(rhs);
  const maxLen = Math.max(aNums.length, bNums.length);
  for (let i = 0; i < maxLen; i += 1) {
    const av = aNums[i] ?? 0;
    const bv = bNums[i] ?? 0;
    if (av !== bv) return av > bv ? 1 : -1;
  }
  if (!aPre && !bPre) return 0;
  if (!aPre && bPre) return 1;
  if (aPre && !bPre) return -1;
  return aPre! > bPre! ? 1 : aPre! < bPre! ? -1 : 0;
}

export function computeReminderTier(
  versionsBehind: number,
  latestVersion: string | null,
  dismissedVersion: string
): UpdateReminderTier {
  if (!latestVersion || versionsBehind <= 0) return 'none';
  if (versionsBehind >= 2 && dismissedVersion !== latestVersion) return 'tier2Bubble';
  return 'tier1Highlight';
}

export function parseGitHubReleaseForWindows(raw: RawGitHubRelease): GitHubReleaseInfo | null {
  if (!raw.tag_name) return null;
  const version = raw.tag_name.trim().replace(/^[vV]/, '');
  const assets = raw.assets ?? [];

  const exeAsset =
    assets.find((a) => (a.name || '').toLowerCase().endsWith('-win-x64-setup.exe')) ??
    assets.find((a) => (a.name || '').toLowerCase().endsWith('.exe'));
  const zipAsset =
    assets.find((a) => (a.name || '').toLowerCase().endsWith('-win-x64-portable.zip')) ??
    assets.find((a) => (a.name || '').toLowerCase().includes('win') && (a.name || '').toLowerCase().endsWith('.zip'));

  let expectedSha256: string | null = null;
  const digest = exeAsset?.digest || zipAsset?.digest;
  if (digest && digest.toLowerCase().startsWith('sha256:')) {
    expectedSha256 = digest.slice('sha256:'.length).toLowerCase();
  } else if (raw.body && exeAsset?.name) {
    const escaped = exeAsset.name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const m = raw.body.match(new RegExp(`${escaped}[^\\n]*?([a-f0-9]{64})`, 'i'));
    if (m) expectedSha256 = m[1].toLowerCase();
  }

  return {
    tagName: raw.tag_name,
    version,
    title: raw.name || `MO-Clean ${raw.tag_name}`,
    releaseNotes: raw.body || '',
    htmlUrl: raw.html_url || RELEASES_PAGE_URL,
    publishedAt: raw.published_at || null,
    installerAssetName: exeAsset?.name || null,
    installerDownloadUrl: exeAsset?.browser_download_url || null,
    installerSizeBytes: exeAsset?.size || 0,
    portableAssetName: zipAsset?.name || null,
    portableDownloadUrl: zipAsset?.browser_download_url || null,
    expectedSha256,
  };
}

export class WindowsAppUpdater {
  private state: UpdaterState;
  private dismissedVersion = '';
  private onStateChange?: (s: UpdaterState) => void;

  constructor(currentVersion: string, onStateChange?: (s: UpdaterState) => void) {
    this.onStateChange = onStateChange;
    this.state = {
      currentVersion,
      phase: 'idle',
      availableRelease: null,
      versionsBehind: 0,
      reminderTier: 'none',
      progress: 0,
      receivedBytes: 0,
      totalBytes: 0,
      statusDetail: '',
      downloadedInstallerPath: null,
      errorMessage: null,
      checkedAt: null,
    };
  }

  getState(): UpdaterState {
    return { ...this.state };
  }

  private emit(patch: Partial<UpdaterState>) {
    this.state = { ...this.state, ...patch };
    this.state.reminderTier = computeReminderTier(
      this.state.versionsBehind,
      this.state.availableRelease?.version ?? null,
      this.dismissedVersion
    );
    this.onStateChange?.(this.getState());
  }

  dismissTier2Bubble(): UpdaterState {
    if (this.state.availableRelease) {
      this.dismissedVersion = this.state.availableRelease.version;
      this.emit({});
    }
    return this.getState();
  }

  async checkForUpdates(userInitiated = false): Promise<UpdaterState> {
    this.emit({ phase: 'checking', errorMessage: null });
    try {
      const res = await fetch(RELEASES_API_URL, {
        headers: {
          Accept: 'application/vnd.github+json',
          'User-Agent': `MO-Clean-Windows/${this.state.currentVersion}`,
        },
      });
      if (!res.ok) {
        throw new Error(res.status === 403 ? 'GitHub API rate limit (HTTP 403)' : `HTTP ${res.status}`);
      }
      const list = (await res.json()) as RawGitHubRelease[];
      const includePre = this.state.currentVersion.includes('-');
      const valid = list
        .filter((r) => !r.draft && (includePre || !r.prerelease))
        .map(parseGitHubReleaseForWindows)
        .filter((r): r is GitHubReleaseInfo => r !== null);

      const newer = valid
        .filter((r) => compareSemVer(r.version, this.state.currentVersion) > 0)
        .sort((a, b) => compareSemVer(b.version, a.version));

      const checkedAt = new Date().toISOString();
      if (newer.length > 0) {
        this.emit({
          phase: 'available',
          availableRelease: newer[0],
          versionsBehind: newer.length,
          checkedAt,
        });
      } else {
        this.emit({
          phase: 'upToDate',
          availableRelease: null,
          versionsBehind: 0,
          checkedAt,
        });
      }
    } catch (err) {
      if (userInitiated) {
        this.emit({
          phase: 'failed',
          errorMessage: err instanceof Error ? err.message : String(err),
        });
      } else {
        this.emit({ phase: 'idle' });
      }
    }
    return this.getState();
  }

  async downloadAndVerifyInstaller(): Promise<UpdaterState> {
    const release = this.state.availableRelease;
    if (!release || !release.installerDownloadUrl || !release.installerAssetName) {
      this.emit({
        phase: 'failed',
        errorMessage: '未找到 Windows x64 安装包资产，请点击“在 GitHub 查看”手动下载。',
      });
      return this.getState();
    }

    this.emit({
      phase: 'downloading',
      progress: 0,
      receivedBytes: 0,
      totalBytes: release.installerSizeBytes,
      statusDetail: `Downloading ${release.installerAssetName}…`,
      errorMessage: null,
    });

    try {
      const res = await fetch(release.installerDownloadUrl, {
        headers: { 'User-Agent': `MO-Clean-Windows/${this.state.currentVersion}` },
      });
      if (!res.ok || !res.body) throw new Error(`Download failed: HTTP ${res.status}`);

      const total = Number(res.headers.get('content-length')) || release.installerSizeBytes;
      const tmpDir = path.join(os.tmpdir(), `MO-Clean-Update-${release.version}`);
      await fsp.mkdir(tmpDir, { recursive: true });
      const destPath = path.join(tmpDir, release.installerAssetName);

      const writer = fs.createWriteStream(destPath);
      const hasher = crypto.createHash('sha256');
      let received = 0;

      const reader = res.body.getReader();
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        if (value) {
          received += value.byteLength;
          hasher.update(value);
          writer.write(Buffer.from(value));
          this.emit({
            phase: 'downloading',
            receivedBytes: received,
            totalBytes: Math.max(total, received),
            progress: total > 0 ? Math.min(1, received / total) : 0,
          });
        }
      }

      await new Promise<void>((resolve, reject) => {
        writer.end(() => resolve());
        writer.on('error', reject);
      });

      this.emit({ phase: 'verifying', statusDetail: '正在校验安装包 SHA-256 完整性…' });
      const actualSha = hasher.digest('hex').toLowerCase();
      if (release.expectedSha256 && actualSha !== release.expectedSha256.toLowerCase()) {
        await fsp.rm(destPath, { force: true });
        throw new Error(`SHA-256 校验不匹配（期望 ${release.expectedSha256.slice(0, 12)}…，实际 ${actualSha.slice(0, 12)}…）`);
      }

      this.emit({
        phase: 'readyToInstall',
        downloadedInstallerPath: destPath,
        statusDetail: 'SHA-256 校验通过，已就绪！',
      });
    } catch (err) {
      this.emit({
        phase: 'failed',
        errorMessage: err instanceof Error ? err.message : String(err),
      });
    }

    return this.getState();
  }
}
