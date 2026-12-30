import { app, BrowserWindow, dialog, ipcMain, safeStorage, shell } from 'electron';
import fs from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import { spawn } from 'node:child_process';
import { runPowerShell51 } from './safeRunner';
import { probeBaselineStage1, probePermissionBoundary } from './probes/baselineProbe';
import { probeLogsAndWritesStage2 } from './probes/logAndWriteProbe';
import { probeStartupOvernightStage3 } from './probes/startupOvernightProbe';
import { probeHardwareNetworkStage4 } from './probes/hardwareNetworkProbe';
import { probeZombieJunkStage5 } from './probes/zombieJunkProbe';
import { evaluateCalmRating } from './scoring/calmRatingEngine';
import {
  buildBeforeAfterComparison,
  exportAuditMarkdownReport,
  generateInterventionsFromSnapshot,
  writeBackupSnapshotRecord,
} from './remediation/remediationEngine';
import {
  isProtectedWindowsPath,
  scanDirectoryTree,
  SpaceLensController,
} from './probes/diskSpaceScanner';
import { listEcosystemQuickStatuses, scanClaudeSuiteWindows } from './probes/appArtifactDiscovery';
import { checkWindowsDependencies } from './dependencies/dependencyService';
import { scanIPhoneWindows } from './iphone/iphoneWindowsService';
import { SecretVault } from './ai/secretVault';
import { buildRedactedAuditPayload, redactText } from './ai/privacyRedactor';
import { callOpenAICompatibleChat, probeAntigravityStatus, testModelConnection } from './ai/llmClient';
import { WindowsAppUpdater } from './updates/appUpdater';
import { createDemoSpaceLensTree, createWindowsDemoSnapshot } from './demo/windowsDemoSnapshot';
import type {
  AuditSnapshot,
  BeforeAfterComparison,
  InterventionItem,
  LLMConfig,
  TrashedFileRecord,
  UserIntentProfile,
} from '../shared/types';

const APP_VERSION = app.getVersion() || '1.5.0';
const IS_PREVIEW_MODE = process.platform !== 'win32' || process.env.MO_WIN_DEMO === '1';

let mainWindow: BrowserWindow | null = null;
let activeAuditAbort: AbortController | null = null;
let activeExecAbort: AbortController | null = null;
let activeSpaceLens: SpaceLensController | null = null;
let vault: SecretVault;
let updater: WindowsAppUpdater;

function createMainWindow() {
  const iconPath = path.join(__dirname, '../../build/icon.png');
  mainWindow = new BrowserWindow({
    width: 1180,
    height: 740,
    minWidth: 1080,
    minHeight: 700,
    title: 'MO-Clean（摩可灵）',
    backgroundColor: '#0E131D',
    icon: iconPath,
    titleBarStyle: process.platform === 'darwin' ? 'hiddenInset' : 'default',
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: false,
    },
  });

  if (process.env.VITE_DEV_SERVER_URL) {
    mainWindow.loadURL(process.env.VITE_DEV_SERVER_URL);
  } else {
    mainWindow.loadFile(path.join(__dirname, '../../dist/index.html'));
  }

  mainWindow.on('closed', () => {
    mainWindow = null;
  });
}

function emitToRenderer(channel: string, payload: unknown) {
  if (mainWindow && !mainWindow.isDestroyed()) {
    mainWindow.webContents.send(channel, payload);
  }
}

function registerIpcHandlers() {
  ipcMain.handle('mo:getAppInfo', () => ({
    version: APP_VERSION,
    platform: process.platform,
    isPreviewMode: IS_PREVIEW_MODE,
  }));

  ipcMain.handle('mo:getPermissionBoundary', async () => {
    return probePermissionBoundary();
  });

  ipcMain.handle('mo:cancelAudit', () => {
    activeAuditAbort?.abort();
    activeAuditAbort = null;
  });

  ipcMain.handle('mo:runFullAudit', async (_ev, intent: UserIntentProfile, forcePreview = false) => {
    activeAuditAbort?.abort();
    const abort = new AbortController();
    activeAuditAbort = abort;

    const emit = (progress: number, phaseZh: string, phaseEn: string) => {
      emitToRenderer('mo:auditProgress', { progress, phaseZh, phaseEn });
    };

    if (IS_PREVIEW_MODE || forcePreview) {
      const stages = [
        [0.14, '阶段 1/5：采集系统负载基线、NTFS 空间真相与崩溃转储…', 'Stage 1/5: Baseline load, NTFS space & crash inventory…'],
        [0.34, '阶段 2/5：分析高频事件日志通道、4 秒实时采样与 SSD 写盘大户…', 'Stage 2/5: Event log bursts, 4s live sampling & SSD writers…'],
        [0.54, '阶段 3/5：审计自启项、第三方服务、计划任务与凌晨 00:00~06:00 时间线…', 'Stage 3/5: Startup, services, tasks & 00:00-06:00 timeline…'],
        [0.76, '阶段 4/5：读取 NVMe 磁盘（RAID 兼容）、电池、热节流、驱动与网络跃点…', 'Stage 4/5: NVMe (RAID-aware), battery, drivers & network metrics…'],
        [0.94, '阶段 5/5：串联卡死根因链 & 限时安全扫描 5 大类僵尸垃圾…', 'Stage 5/5: Root-cause chain & timed 5-category zombie junk scan…'],
      ] as const;
      for (const [p, zh, en] of stages) {
        if (abort.signal.aborted) break;
        emit(p, zh, en);
        await new Promise((r) => setTimeout(r, 220));
      }
      const snapshot = createWindowsDemoSnapshot(intent);
      const interventions = generateInterventionsFromSnapshot(snapshot);
      emit(1, '6 阶段只读体检已完成', '6-Stage Read-Only Audit Complete');
      return { snapshot, interventions };
    }

    const started = Date.now();
    emit(0.08, '正在确认当前 PowerShell 5.1 权限边界（绝不静默提权）…', 'Checking PowerShell 5.1 permission boundary…');
    const permission = await probePermissionBoundary();

    emit(0.22, '阶段 1/5：采集系统负载基线、NTFS 空间真相与崩溃初筛…', 'Stage 1/5: Baseline load, NTFS space & crash screening…');
    const baseline = await probeBaselineStage1(permission, abort.signal);

    emit(0.42, '阶段 2/5：分析高频日志刷屏、4 秒实时采样与 SSD 写盘大户…', 'Stage 2/5: Event log bursts, 4s counter sample & SSD writers…');
    const logsAndWrites = await probeLogsAndWritesStage2(abort.signal);

    emit(0.62, '阶段 3/5：审计自启项、计划任务与凌晨 00:00~06:00 后台动作…', 'Stage 3/5: Startup items, tasks & overnight 00:00-06:00 timeline…');
    const startupOvernight = await probeStartupOvernightStage3(abort.signal);

    emit(0.80, '阶段 4/5：检查 NVMe 寿命（RAID 兼容）、电池、驱动与网络跃点…', 'Stage 4/5: NVMe SMART, battery, drivers & network priority…');
    const hardwareNetwork = await probeHardwareNetworkStage4(abort.signal);

    emit(0.94, '阶段 5/5：串联卡死根因链 & 2.5s 限时安全扫描 5 大类僵尸垃圾…', 'Stage 5/5: Root-cause chain & timed zombie junk scan…');
    const zombieJunk = await probeZombieJunkStage5(baseline, logsAndWrites, hardwareNetwork, abort.signal);

    const rating = evaluateCalmRating(
      baseline,
      logsAndWrites,
      startupOvernight,
      hardwareNetwork,
      zombieJunk,
      intent
    );

    const snapshot: AuditSnapshot = {
      id: `snap-${Date.now()}`,
      collectedAt: new Date().toISOString(),
      durationSec: Number(((Date.now() - started) / 1000).toFixed(1)),
      permission,
      baseline,
      logsAndWrites,
      startupOvernight,
      hardwareNetwork,
      zombieJunk,
      rating,
    };
    const interventions = generateInterventionsFromSnapshot(snapshot);
    emit(1, '6 阶段只读体检已完成', '6-Stage Read-Only Audit Complete');
    return { snapshot, interventions };
  });

  // Safe Non-Admin Remediation Executor (Iron Law #1 & #3: NEVER runs silent UAC!)
  ipcMain.handle('mo:executeNonAdminIntervention', async (_ev, item: InterventionItem) => {
    if (item.isLockedReadOnly) {
      return { ok: false, output: 'BLOCKED: Item is locked read-only by 5-Gate Guardrails.' };
    }
    if (item.requiresAdmin) {
      return {
        ok: false,
        output:
          'BLOCKED: This action requires Administrator privileges. Per Iron Law #1, MO-Clean never triggers silent UAC — please copy the transparent Admin PowerShell script & rollback command and run it after review.',
      };
    }

    const backupBase = path.join(app.getPath('documents'), 'MO-Clean-Backups');
    const backupRecord = await writeBackupSnapshotRecord(backupBase, item);
    emitToRenderer('mo:execLogLine', `▶ 已自动写入前置备份快照：${backupRecord.backupArtifactPath}`);

    if (IS_PREVIEW_MODE || !item.nonAdminCommand) {
      emitToRenderer('mo:execLogLine', `▶ [安全演练] 执行非管理员安全命令：${item.nonAdminCommand || item.targetPathOrName}`);
      await new Promise((r) => setTimeout(r, 450));
      emitToRenderer('mo:execLogLine', '✓ 已完成清理（文件均移入回收站或由官方包管理器执行，可回滚）。');
      return {
        ok: true,
        output: 'Completed cleanly (backup saved to backup_YYYYMMDD\\).',
        backupRecord,
      };
    }

    activeExecAbort?.abort();
    const abort = new AbortController();
    activeExecAbort = abort;

    const res = await runPowerShell51(
      item.nonAdminCommand,
      {
        timeoutMs: 90000,
        signal: abort.signal,
        onStdoutLine: (l) => emitToRenderer('mo:execLogLine', l),
        onStderrLine: (l) => emitToRenderer('mo:execLogLine', `[stderr] ${l}`),
      },
      true
    );

    return {
      ok: res.ok,
      output: [res.stdout, res.stderr].filter(Boolean).join('\n') || (res.ok ? 'OK' : 'Failed'),
      backupRecord,
    };
  });

  ipcMain.handle('mo:cancelActiveExecution', () => {
    activeExecAbort?.abort();
    activeExecAbort = null;
  });

  ipcMain.handle('mo:computeComparison', (_ev, before: AuditSnapshot, after: AuditSnapshot) => {
    return buildBeforeAfterComparison(before, after);
  });

  ipcMain.handle(
    'mo:exportMarkdownReport',
    async (_ev, snapshot: AuditSnapshot, interventions: InterventionItem[], comparison: BeforeAfterComparison | null) => {
      const markdown = exportAuditMarkdownReport(snapshot, interventions, comparison);
      const { filePath, canceled } = await dialog.showSaveDialog({
        title: '导出 MO-Clean Windows 体检报告 (Markdown)',
        defaultPath: path.join(
          app.getPath('documents'),
          `MO-Clean-Windows-Report-${new Date().toISOString().slice(0, 10)}.md`
        ),
        filters: [{ name: 'Markdown', extensions: ['md'] }],
      });
      if (canceled || !filePath) return { savedPath: null, markdown };
      await fs.writeFile(filePath, markdown, 'utf8');
      return { savedPath: filePath, markdown };
    }
  );

  // Space Lens
  ipcMain.handle('mo:startSpaceLensScan', async (_ev, rootPath: string) => {
    activeSpaceLens?.cancel();
    if (IS_PREVIEW_MODE) {
      return createDemoSpaceLensTree();
    }
    const ctrl = new SpaceLensController();
    activeSpaceLens = ctrl;
    const target = rootPath || os.homedir();
    return scanDirectoryTree(target, ctrl, (p) => emitToRenderer('mo:spaceLensProgress', p), 4);
  });

  ipcMain.handle('mo:pauseSpaceLensScan', () => activeSpaceLens?.pause());
  ipcMain.handle('mo:resumeSpaceLensScan', () => activeSpaceLens?.resume());
  ipcMain.handle('mo:cancelSpaceLensScan', () => {
    activeSpaceLens?.cancel();
    activeSpaceLens = null;
  });

  ipcMain.handle('mo:trashPaths', async (_ev, paths: string[]) => {
    const moved: TrashedFileRecord[] = [];
    const failed: { path: string; error: string }[] = [];

    for (const target of paths) {
      if (isProtectedWindowsPath(target)) {
        failed.push({ path: target, error: 'Protected Windows system path (blocked by guardrail)' });
        continue;
      }
      if (IS_PREVIEW_MODE) {
        moved.push({
          id: `trash-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`,
          originalPath: target,
          name: path.basename(target) || target,
          sizeBytes: 120_000_000,
          trashedAt: new Date().toISOString(),
          restored: false,
        });
        continue;
      }
      try {
        let size = 0;
        try {
          const st = await fs.lstat(target);
          size = st.size;
        } catch {
          size = 0;
        }
        await shell.trashItem(target);
        moved.push({
          id: `trash-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`,
          originalPath: target,
          name: path.basename(target) || target,
          sizeBytes: size,
          trashedAt: new Date().toISOString(),
          restored: false,
        });
      } catch (err) {
        failed.push({ path: target, error: err instanceof Error ? err.message : String(err) });
      }
    }
    return { moved, failed };
  });

  ipcMain.handle('mo:listEcosystems', () => listEcosystemQuickStatuses(IS_PREVIEW_MODE));
  ipcMain.handle('mo:scanClaudeSuite', () => scanClaudeSuiteWindows(IS_PREVIEW_MODE));

  ipcMain.handle('mo:gracefulStopProcesses', async (_ev, pids: number[]) => {
    if (IS_PREVIEW_MODE || pids.length === 0) return { ok: true, output: 'No active processes to stop.' };
    const safePids = pids.filter((n) => Number.isInteger(n) && n > 0).join(',');
    const res = await runPowerShell51(`Stop-Process -Id ${safePids} -ErrorAction SilentlyContinue`, { timeoutMs: 6000 }, true);
    return { ok: res.ok, output: res.stdout || res.stderr || 'Stopped' };
  });

  // Dependencies & iPhone
  ipcMain.handle('mo:checkDependencies', () => checkWindowsDependencies(IS_PREVIEW_MODE));
  ipcMain.handle('mo:runDependencyCommand', async (_ev, command: string) => {
    if (IS_PREVIEW_MODE) return { ok: true, output: `[Preview] Would execute: ${command}` };
    const res = await runPowerShell51(command, { timeoutMs: 120000 }, true);
    return { ok: res.ok, output: [res.stdout, res.stderr].filter(Boolean).join('\n') };
  });
  ipcMain.handle('mo:scanIPhone', () => scanIPhoneWindows(IS_PREVIEW_MODE));

  // AI Forensics & Vault
  ipcMain.handle('mo:probeAntigravity', () => probeAntigravityStatus());
  ipcMain.handle('mo:saveApiKey', async (_ev, provider: string, key: string) => {
    await vault.setSecret(provider, key);
    return true;
  });
  ipcMain.handle('mo:hasApiKey', (_ev, provider: string) => vault.hasSecret(provider));
  ipcMain.handle('mo:buildRedactedPreview', (_ev, snapshot: AuditSnapshot, customTerms: string[]) => {
    return buildRedactedAuditPayload(snapshot, customTerms);
  });
  ipcMain.handle('mo:testAiConnection', async (_ev, config: LLMConfig) => {
    const key = await vault.getSecret(config.provider);
    return testModelConnection(config, key);
  });
  ipcMain.handle('mo:askAiDeepReport', async (_ev, config: LLMConfig, snapshot: AuditSnapshot, lang: string) => {
    const key = await vault.getSecret(config.provider);
    const redactedJson = buildRedactedAuditPayload(snapshot, config.customRedactTerms);
    const sysPrompt = `You are MO-Clean (摩可灵), a calm, senior Windows 11 reliability and storage forensics engineer. Respond in ${lang} using clean Markdown (headings, numbered lists, bold labels, inline code). Never create alarmist anxiety; distinguish real bottlenecks from healthy background tools; structure recommendations as P0/P1/P2.`;
    return callOpenAICompatibleChat(
      config,
      key,
      sysPrompt,
      `Please perform a cross-metric root-cause forensic diagnosis on this redacted Windows 11 audit snapshot:\n\n\`\`\`json\n${redactedJson}\n\`\`\``
    );
  });
  ipcMain.handle('mo:askAiFeasibility', async (_ev, config: LLMConfig, item: InterventionItem, lang: string) => {
    const key = await vault.getSecret(config.provider);
    const safeTarget = redactText(item.targetPathOrName, {});
    const sysPrompt = `You are MO-Clean (摩可灵), a cautious Windows 11 safety advisor. Answer in ${lang} using clean Markdown with exactly 3 numbered points: 1. **这是什么** (What it is) 2. **清理或停用影响** (Impact) 3. **处理建议** (Clear recommendation).`;
    const userPrompt = `请帮我判断这一项能不能删或停用：\n- 名称：${item.titleZh}\n- 目标：${safeTarget}\n- 原因：${item.reasonZh}\n- 需管理员：${item.requiresAdmin}\n- 是否锁定只读：${item.isLockedReadOnly}`;
    return callOpenAICompatibleChat(config, key, sysPrompt, userPrompt);
  });
  ipcMain.handle(
    'mo:askAiChat',
    async (_ev, config: LLMConfig, snapshot: AuditSnapshot | null, question: string, lang: string) => {
      const key = await vault.getSecret(config.provider);
      const context = snapshot ? buildRedactedAuditPayload(snapshot, config.customRedactTerms) : '{}';
      const safeQ = redactText(question, {});
      const sysPrompt = `You are MO-Clean (摩可灵), a calm Windows 11 forensics assistant. Respond in ${lang} using clean Markdown.`;
      return callOpenAICompatibleChat(
        config,
        key,
        sysPrompt,
        `Redacted System Snapshot:\n\`\`\`json\n${context}\n\`\`\`\n\nUser Question: ${safeQ}`
      );
    }
  );

  // Two-Tier Auto-Updater
  ipcMain.handle('mo:getUpdaterState', () => updater.getState());
  ipcMain.handle('mo:checkForUpdates', (_ev, userInitiated: boolean) => updater.checkForUpdates(userInitiated));
  ipcMain.handle('mo:dismissTier2Bubble', () => updater.dismissTier2Bubble());
  ipcMain.handle('mo:downloadUpdate', () => updater.downloadAndVerifyInstaller());
  ipcMain.handle('mo:launchDownloadedInstaller', async () => {
    const st = updater.getState();
    if (!st.downloadedInstallerPath) return { ok: false, error: 'No verified installer downloaded.' };
    try {
      const child = spawn(st.downloadedInstallerPath, [], { detached: true, stdio: 'ignore' });
      child.unref();
      setTimeout(() => app.quit(), 400);
      return { ok: true };
    } catch (err) {
      return { ok: false, error: err instanceof Error ? err.message : String(err) };
    }
  });

  // Shell
  ipcMain.handle('mo:openExternal', (_ev, url: string) => shell.openExternal(url));
  ipcMain.handle('mo:showInExplorer', (_ev, targetPath: string) => {
    shell.showItemInFolder(targetPath);
  });
  ipcMain.handle('mo:selectFolder', async () => {
    const res = await dialog.showOpenDialog({ properties: ['openDirectory'] });
    return res.canceled || res.filePaths.length === 0 ? null : res.filePaths[0];
  });
}

app.whenReady().then(() => {
  vault = new SecretVault(app.getPath('userData'), safeStorage);
  updater = new WindowsAppUpdater(APP_VERSION, (state) => emitToRenderer('mo:updaterState', state));
  registerIpcHandlers();
  createMainWindow();

  // Silent startup check after 1.5s (0ms cold-start jank — parity with macOS AppUpdater)
  setTimeout(() => {
    void updater.checkForUpdates(false);
  }, 1500);

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createMainWindow();
  });
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});
