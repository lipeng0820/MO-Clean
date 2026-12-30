import fs from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import type { DiskNode, DiskScanProgress } from '../../shared/types';

/**
 * Pause/Resume/Cancel Space Lens Disk Scanner (Windows 11 Parity with macOS DiskSpaceScanner.swift)
 *
 * - Protects critical Windows paths (C:\Windows, C:\ProgramData\Microsoft, Credentials, System Volume Information).
 * - Checks lstat().isSymbolicLink() and skips NTFS ReparsePoints/Junctions so symlinks are never traversed.
 * - True asynchronous pause gate (zero CPU/SSD churn while paused) & instant abort.
 */

const PROTECTED_PATH_PREFIXES = [
  'c:\\windows',
  'c:\\program files\\windowsapps',
  'c:\\system volume information',
  'c:\\$recycle.bin',
  'c:\\recovery',
  'c:\\boot',
];

const PROTECTED_SUBSTRINGS = [
  '\\microsoft\\credentials',
  '\\microsoft\\protect',
  '\\microsoft\\crypto',
  '\\microsoft\\vault',
  '\\programdata\\package cache',
];

export function isProtectedWindowsPath(targetPath: string): boolean {
  const norm = targetPath.toLowerCase().replace(/\//g, '\\');
  if (PROTECTED_PATH_PREFIXES.some((p) => norm === p || norm.startsWith(`${p}\\`))) {
    return true;
  }
  return PROTECTED_SUBSTRINGS.some((s) => norm.includes(s));
}

export class SpaceLensController {
  private paused = false;
  private resumeResolvers: (() => void)[] = [];
  private abortController = new AbortController();

  get signal(): AbortSignal {
    return this.abortController.signal;
  }

  get isPaused(): boolean {
    return this.paused;
  }

  pause(): void {
    this.paused = true;
  }

  resume(): void {
    if (!this.paused) return;
    this.paused = false;
    const waiters = this.resumeResolvers.splice(0, this.resumeResolvers.length);
    for (const r of waiters) r();
  }

  cancel(): void {
    this.abortController.abort();
    this.resume();
  }

  async waitIfPaused(): Promise<void> {
    if (this.abortController.signal.aborted) return;
    if (!this.paused) return;
    await new Promise<void>((resolve) => {
      this.resumeResolvers.push(resolve);
    });
  }
}

export async function scanDirectoryTree(
  rootPath: string,
  controller: SpaceLensController,
  onProgress?: (p: DiskScanProgress) => void,
  maxDepth = 4
): Promise<DiskNode> {
  const resolvedRoot = rootPath || os.homedir();
  let scannedFiles = 0;
  let scannedDirs = 0;
  let scannedBytes = 0;
  let lastEmit = 0;

  const emitProgress = (currentPath: string) => {
    const now = Date.now();
    if (!onProgress || now - lastEmit < 120) return;
    lastEmit = now;
    onProgress({
      scannedFiles,
      scannedDirs,
      scannedBytes,
      currentPath,
      paused: controller.isPaused,
    });
  };

  async function walk(target: string, depth: number): Promise<DiskNode> {
    await controller.waitIfPaused();
    const name = path.basename(target) || target;
    const isProtected = isProtectedWindowsPath(target);

    let stat;
    try {
      stat = await fs.lstat(target);
    } catch {
      return {
        id: target,
        name,
        path: target,
        sizeBytes: 0,
        isDirectory: false,
        isProtected,
        isReparsePoint: false,
        modifiedAt: '',
      };
    }

    if (stat.isSymbolicLink()) {
      return {
        id: target,
        name,
        path: target,
        sizeBytes: 0,
        isDirectory: false,
        isProtected,
        isReparsePoint: true,
        modifiedAt: stat.mtime.toISOString(),
      };
    }

    if (!stat.isDirectory()) {
      scannedFiles += 1;
      scannedBytes += stat.size;
      emitProgress(target);
      return {
        id: target,
        name,
        path: target,
        sizeBytes: stat.size,
        isDirectory: false,
        isProtected,
        isReparsePoint: false,
        modifiedAt: stat.mtime.toISOString(),
      };
    }

    scannedDirs += 1;
    emitProgress(target);

    if (depth >= maxDepth || controller.signal.aborted) {
      return {
        id: target,
        name,
        path: target,
        sizeBytes: 0,
        isDirectory: true,
        isProtected,
        isReparsePoint: false,
        modifiedAt: stat.mtime.toISOString(),
        children: [],
      };
    }

    let entries: string[] = [];
    try {
      entries = await fs.readdir(target);
    } catch {
      entries = [];
    }

    const children: DiskNode[] = [];
    let dirTotal = 0;

    for (const entry of entries) {
      if (controller.signal.aborted) break;
      await controller.waitIfPaused();
      const childPath = path.join(target, entry);
      const node = await walk(childPath, depth + 1);
      dirTotal += node.sizeBytes;
      children.push(node);
    }

    children.sort((a, b) => b.sizeBytes - a.sizeBytes);

    return {
      id: target,
      name,
      path: target,
      sizeBytes: dirTotal,
      isDirectory: true,
      isProtected,
      isReparsePoint: false,
      modifiedAt: stat.mtime.toISOString(),
      children: children.slice(0, 120),
    };
  }

  return walk(resolvedRoot, 0);
}
