import type { MOBridgeAPI } from '../../electron/preload';
import type {
  AuditSnapshot,
  BeforeAfterComparison,
  InterventionItem,
  LLMConfig,
  UpdaterState,
  UserIntentProfile,
} from '../../shared/types';
import { createDemoSpaceLensTree, createWindowsDemoSnapshot } from '../../electron/demo/windowsDemoSnapshot';
import {
  buildBeforeAfterComparisonPure,
  createClaudeWindowsPreviewPlanPure,
  exportAuditMarkdownReportPure,
  generateInterventionsFromSnapshotPure,
} from '../../shared/previewKit';
import { buildRedactedAuditPayload } from '../../electron/ai/privacyRedactor';

declare global {
  interface Window {
    moBridge?: MOBridgeAPI;
  }
}

const auditProgressListeners = new Set<(p: { progress: number; phaseZh: string; phaseEn: string }) => void>();
const execLogListeners = new Set<(line: string) => void>();
const updaterListeners = new Set<(s: UpdaterState) => void>();

let webUpdaterState: UpdaterState = {
  currentVersion: '1.5.0',
  phase: 'upToDate',
  availableRelease: null,
  versionsBehind: 0,
  reminderTier: 'none',
  progress: 0,
  receivedBytes: 0,
  totalBytes: 0,
  statusDetail: '',
  downloadedInstallerPath: null,
  errorMessage: null,
  checkedAt: new Date().toISOString(),
};

const webFallbackBridge: MOBridgeAPI = {
  async getAppInfo() {
    return { version: '1.5.0', platform: 'win32', isPreviewMode: true };
  },
  async getPermissionBoundary() {
    return createWindowsDemoSnapshot({
      isDeveloper: true,
      isCreativeEditor: true,
      isHeavyGamer: true,
      usesRemoteControlOrProxy: true,
      suppressNormalBackgroundAlerts: false,
    }).permission;
  },
  async runFullAudit(intent: UserIntentProfile) {
    const stages = [
      [0.2, '阶段 1/5：采集系统负载基线、NTFS 空间真相与崩溃转储…', 'Stage 1/5: Baseline load, NTFS space & crash inventory…'],
      [0.45, '阶段 2/5：分析事件日志刷屏源、4 秒实时采样与 SSD 写盘大户…', 'Stage 2/5: Event log bursts, 4s sampling & SSD writers…'],
      [0.7, '阶段 3/5：审计自启项、服务、计划任务与凌晨 00:00~06:00 时间线…', 'Stage 3/5: Startup, services, tasks & overnight timeline…'],
      [0.9, '阶段 4–5/5：读取 NVMe (RAID 兼容)、网络跃点 & 限时僵尸垃圾扫描…', 'Stage 4-5/5: NVMe (RAID-aware), network & timed junk scan…'],
    ] as const;
    for (const [progress, phaseZh, phaseEn] of stages) {
      auditProgressListeners.forEach((cb) => cb({ progress, phaseZh, phaseEn }));
      await new Promise((r) => setTimeout(r, 120));
    }
    const snapshot = createWindowsDemoSnapshot(intent);
    const interventions = generateInterventionsFromSnapshotPure(snapshot);
    auditProgressListeners.forEach((cb) =>
      cb({ progress: 1, phaseZh: '6 阶段只读体检已完成', phaseEn: '6-Stage Read-Only Audit Complete' })
    );
    return { snapshot, interventions };
  },
  async cancelAudit() {},
  onAuditProgress(cb) {
    auditProgressListeners.add(cb);
    return () => auditProgressListeners.delete(cb);
  },
  async executeNonAdminIntervention(item: InterventionItem) {
    if (item.isLockedReadOnly) {
      return { ok: false, output: 'BLOCKED: Item is locked read-only by 5-Gate Guardrails.' };
    }
    if (item.requiresAdmin) {
      return { ok: false, output: 'BLOCKED: Admin item — copy transparent PowerShell 5.1 script instead.' };
    }
    execLogListeners.forEach((cb) => cb(`▶ 已自动备份至 backup_20261231\\${item.id}_snapshot.json`));
    await new Promise((r) => setTimeout(r, 260));
    execLogListeners.forEach((cb) => cb(`▶ 执行安全命令：${item.nonAdminCommand || item.targetPathOrName}`));
    await new Promise((r) => setTimeout(r, 260));
    execLogListeners.forEach((cb) => cb('✓ 执行完成（可还原/可重建，未触碰任何用户资产）。'));
    return {
      ok: true,
      output: 'OK',
      backupRecord: {
        id: `bak-${Date.now()}`,
        createdAt: new Date().toISOString(),
        backupDir: 'C:\\Users\\User\\Documents\\MO-Clean-Backups\\backup_20261231',
        itemTitle: item.titleZh,
        itemType: 'file-recycle',
        originalTarget: item.targetPathOrName,
        backupArtifactPath: `C:\\Users\\User\\Documents\\MO-Clean-Backups\\backup_20261231\\${item.id}_snapshot.json`,
        rollbackCommand: item.rollbackScript,
        restored: false,
      },
    };
  },
  async cancelActiveExecution() {},
  onExecLogLine(cb) {
    execLogListeners.add(cb);
    return () => execLogListeners.delete(cb);
  },
  async computeComparison(before: AuditSnapshot, after: AuditSnapshot) {
    return buildBeforeAfterComparisonPure(before, after);
  },
  async exportMarkdownReport(snapshot: AuditSnapshot, interventions: InterventionItem[], comparison: BeforeAfterComparison | null) {
    return {
      savedPath: 'C:\\Users\\User\\Documents\\MO-Clean-Windows-Report.md',
      markdown: exportAuditMarkdownReportPure(snapshot, interventions, comparison),
    };
  },
  async startSpaceLensScan() {
    return createDemoSpaceLensTree();
  },
  async pauseSpaceLensScan() {},
  async resumeSpaceLensScan() {},
  async cancelSpaceLensScan() {},
  onSpaceLensProgress() {
    return () => {};
  },
  async trashPaths(paths: string[]) {
    return {
      moved: paths.map((p, idx) => ({
        id: `trash-${Date.now()}-${idx}`,
        originalPath: p,
        name: p.split(/[\\/]/).pop() || p,
        sizeBytes: 340_000_000,
        trashedAt: new Date().toISOString(),
        restored: false,
      })),
      failed: [],
    };
  },
  async listEcosystems() {
    const plan = createClaudeWindowsPreviewPlanPure();
    return [
      {
        id: 'claude-suite',
        titleZh: 'Claude 全家桶（Desktop + Claude Code）',
        titleEn: 'Claude Suite (Desktop + Claude Code)',
        subtitleZh: '深度扫描官方桌面端、Claude-3p、CLI 多版本与会话配置，隔离保护 Cline 与 CherryStudio',
        subtitleEn: 'Deep-scans Desktop, Claude-3p, native CLI & configs while protecting Cline & CherryStudio',
        detected: true,
        totalBytes: plan.artifacts.reduce((a, b) => a + b.sizeBytes, 0),
        itemCount: plan.artifacts.length,
        securityNoteZh: plan.securityAuditNoteZh || '',
        securityNoteEn: plan.securityAuditNoteEn || '',
      },
    ];
  },
  async scanClaudeSuite() {
    return createClaudeWindowsPreviewPlanPure();
  },
  async gracefulStopProcesses() {
    return { ok: true, output: 'No running Claude processes.' };
  },
  async checkDependencies() {
    return [
      {
        id: 'winget',
        name: 'WinGet (Windows Package Manager)',
        purposeZh: 'Windows 11 官方包管理器，一键安装与更新 smartmontools / Ollama。',
        purposeEn: 'Official Windows 11 package manager.',
        installed: true,
        version: 'v1.10.340',
        path: 'C:\\Users\\User\\AppData\\Local\\Microsoft\\WindowsApps\\winget.exe',
        installCommand: 'ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1',
        upgradeCommand: 'winget upgrade --all',
        uninstallCommand: '# Built-in',
      },
      {
        id: 'scoop',
        name: 'Scoop',
        purposeZh: '免管理员命令行包管理器（支持 scoop cache rm * 安全清理）。',
        purposeEn: 'Non-admin CLI package manager.',
        installed: true,
        version: 'v0.5.2',
        path: 'C:\\Users\\User\\scoop\\shims\\scoop.cmd',
        installCommand: 'Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression',
        upgradeCommand: 'scoop update *',
        uninstallCommand: 'scoop uninstall scoop',
      },
      {
        id: 'smartmontools',
        name: 'smartmontools (smartctl)',
        purposeZh: 'Intel RST RAID 模式下透传读取 NVMe SSD 磨损度、温度与 TBW。',
        purposeEn: 'Reads raw NVMe SMART wear & TBW under Intel RST RAID.',
        installed: false,
        version: null,
        path: null,
        installCommand: 'winget install --id smartmontools.smartmontools --accept-source-agreements --accept-package-agreements',
        upgradeCommand: 'winget upgrade --id smartmontools.smartmontools',
        uninstallCommand: 'winget uninstall --id smartmontools.smartmontools',
      },
      {
        id: 'ollama',
        name: 'Ollama (本地离线 AI)',
        purposeZh: '100% 本地离线推理，零遥测出境完成系统取证诊断。',
        purposeEn: '100% local offline LLM diagnostics.',
        installed: true,
        version: '0.6.4',
        path: 'C:\\Users\\User\\AppData\\Local\\Programs\\Ollama\\ollama.exe',
        installCommand: 'winget install --id Ollama.Ollama',
        upgradeCommand: 'winget upgrade --id Ollama.Ollama',
        uninstallCommand: 'winget uninstall --id Ollama.Ollama',
      },
      {
        id: 'libimobiledevice',
        name: 'libimobiledevice (iPhone USB 探针)',
        purposeZh: '免越狱 USB 读取 iPhone 基础遥测信息（可选）。',
        purposeEn: 'Optional jailbreak-free USB iPhone probe.',
        installed: false,
        version: null,
        path: null,
        installCommand: 'scoop install libimobiledevice',
        upgradeCommand: 'scoop update libimobiledevice',
        uninstallCommand: 'scoop uninstall libimobiledevice',
      },
    ];
  },
  async runDependencyCommand(cmd: string) {
    return { ok: true, output: `[Preview] Executed: ${cmd}` };
  },
  async scanIPhone() {
    return {
      appleDriverInstalled: true,
      libimobiledeviceAvailable: true,
      deviceConnected: true,
      deviceName: 'iPhone 16 Pro (预览)',
      productType: 'iPhone17,1',
      iosVersion: '18.4',
      batteryHealthPct: 96,
      batteryCycles: 142,
      storageTotalBytes: 256_000_000_000,
      storageFreeBytes: 48_600_000_000,
      localWindowsBackups: [
        {
          id: '00008140-001A2B3C',
          path: 'C:\\Users\\User\\Apple\\MobileSync\\Backup\\00008140-001A2B3C',
          deviceName: 'iPhone 旧整机备份 (2026-08)',
          sizeBytes: 24_800_000_000,
          modifiedAt: '2026-08-19T14:22:00Z',
        },
      ],
      guidedStepsZh: [
        '微信 / 飞书 / Telegram：在手机端 App「设置 → 通用 → 存储空间」清理缓存（绝不影响聊天记录）。',
        '照片库「最近删除」相簿清空，立即释放 iOS 待回收空间。',
        'Windows 本机旧 iOS 整机备份：若已开启 iCloud 或迁移新机，可在上方列表安全移入回收站释放 C: 盘。',
      ],
      guidedStepsEn: [
        'WeChat / Feishu / Telegram: clear in-app cache on iPhone (preserves chat history).',
        'Empty Photos "Recently Deleted" to reclaim pending APFS space.',
        'Move obsolete Windows MobileSync backups above safely to Recycle Bin.',
      ],
      debugLogs: [
        '[iPhoneCare-Win] Apple Mobile Device Service: Running',
        '[iPhoneCare-Win] Scanned %USERPROFILE%\\Apple\\MobileSync\\Backup -> 1 backup (24.8 GB)',
      ],
    };
  },
  async probeAntigravity() {
    return {
      installed: true,
      loggedIn: true,
      binaryPath: 'C:\\Users\\User\\AppData\\Local\\Programs\\Antigravity\\bin\\agy.cmd',
      modelLabel: 'Gemini 4 Neon · Extra High (ACP)',
      statusTextZh: '已就绪（通过官方 `agy acp --sandbox` 协议，零接触 OAuth 凭证）',
      statusTextEn: 'Ready via official `agy acp --sandbox` protocol (zero OAuth touch)',
    };
  },
  async saveApiKey() {
    return true;
  },
  async hasApiKey() {
    return true;
  },
  async buildRedactedPreview(snapshot: AuditSnapshot, customTerms: string[]) {
    return buildRedactedAuditPayload(snapshot, customTerms);
  },
  async testAiConnection(config: LLMConfig) {
    return { ok: true, message: `连接成功（${config.model || 'gemini-4-neon'}）` };
  },
  async askAiDeepReport(config: LLMConfig) {
    return {
      model: config.model || 'gemini-4-neon',
      content: [
        '### MO Windows 11 深度取证报告（脱敏快照）',
        '',
        '> 整体硬件健康（Alienware m17 R4 · 双 1TB NVMe），无需重装或过度焦虑；优先处理以下 **3 项确定性短板**即可明显减噪与释放 C: 盘空间：',
        '',
        '1. **P0 · 修正双网卡跃点与 Killer 崩溃服务**：`Wi-Fi` 跃点数（`20`）优于 2.5G 有线网（`25`），同时 `KillerAnalyticsService` 近 7 天崩溃 `9` 次。请复制工作台透明管理员 PowerShell 脚本执行（已附完整回滚命令）。',
        '2. **P1 · 虚拟显示驱动排查**：检测到 `OrayIddDriver` 与 `GameViewerVdd` 共存；若再次遇到 `Display 4101` 显卡重置，优先停用暂不使用的远控虚拟屏。',
        '3. **P1/P2 · C: 盘温和瘦身（预计释放 15.8 GB）**：优先用官方命令清理 `uv` / `npm` / `scoop` 缓存与 `C:\\NVIDIA` 历史解压包，完整保留工程与 `C:\\ProgramData\\Package Cache`。',
      ].join('\n'),
    };
  },
  async askAiFeasibility(config: LLMConfig, item: InterventionItem) {
    return {
      model: config.model || 'gemini-4-neon',
      content: [
        `1. **这是什么**：\`${item.targetPathOrName}\` 属于 **${item.category}**，${item.reasonZh}`,
        `2. **清理或停用影响**：${item.impactZh}`,
        `3. **处理建议**：${item.isLockedReadOnly ? '**建议保留（只读保护）**，切勿手动强制删除。' : '**建议安全执行**，MO-Clean 会自动写入前置备份快照并移入回收站/提供一键回滚命令。'}`,
      ].join('\n'),
    };
  },
  async askAiChat(config: LLMConfig, _snap, question: string) {
    return {
      model: config.model || 'gemini-4-neon',
      content: `针对你的问题「**${question}**」：\n\n- MO-Clean 始终遵循 **Windows 四条安全铁律**：先只读核验，再逐项确认，不静默提权。\n- 涉及系统服务或网卡跃点时，可直接复制「安全干预工作台」中生成的 **PowerShell 5.1 透明脚本 + 回滚命令** 审阅后执行。`,
    };
  },
  async getUpdaterState() {
    return webUpdaterState;
  },
  async checkForUpdates() {
    webUpdaterState = {
      ...webUpdaterState,
      phase: 'available',
      versionsBehind: 1,
      reminderTier: 'tier1Highlight',
      checkedAt: new Date().toISOString(),
      availableRelease: {
        tagName: 'v1.5.0',
        version: '1.5.0',
        title: 'MO-Clean v1.5.0 — Windows 11 正式版 & Markdown 更新日志渲染',
        releaseNotes: [
          '### ✨ 新增功能 (Added)',
          '- **正式推出 MO-Clean for Windows 11 (x64)**：完整实现 **6 阶段 PowerShell 5.1 安全模式整机健康审计**、四条安全铁律（绝不静默 UAC 弹窗）、5-Gate 跨盘护栏、Space Lens 与 **Claude 全家桶五层深度卸载**。',
          '- **跨平台同步架构 (`Shared/parity-manifest.json`)**：macOS 与 Windows 共享统一版本、9 大模块与 GitHub Actions `windows-latest` 自动构建发版流水线。',
          '',
          '### 🐛 问题修复 (Fixed)',
          '- **修复 macOS 与 Windows 应用内更新日志未解析 Markdown 的问题**：更新弹窗现完整渲染标题、加粗、列表、表格与行内代码胶囊（如 `MO-Clean-1.5.0-win-x64-setup.exe`）。',
        ].join('\n'),
        htmlUrl: 'https://github.com/lipeng0820/MO-Clean/releases/tag/v1.5.0',
        publishedAt: new Date().toISOString(),
        installerAssetName: 'MO-Clean-1.5.0-win-x64-setup.exe',
        installerDownloadUrl: 'https://github.com/lipeng0820/MO-Clean/releases/latest',
        installerSizeBytes: 84_200_000,
        portableAssetName: 'MO-Clean-1.5.0-win-x64-portable.zip',
        portableDownloadUrl: 'https://github.com/lipeng0820/MO-Clean/releases/latest',
        expectedSha256: null,
      },
    };
    updaterListeners.forEach((cb) => cb(webUpdaterState));
    return webUpdaterState;
  },
  async dismissTier2Bubble() {
    webUpdaterState = { ...webUpdaterState, reminderTier: 'tier1Highlight' };
    updaterListeners.forEach((cb) => cb(webUpdaterState));
    return webUpdaterState;
  },
  async downloadUpdate() {
    return webUpdaterState;
  },
  async launchDownloadedInstaller() {
    return { ok: true };
  },
  onUpdaterState(cb) {
    updaterListeners.add(cb);
    return () => updaterListeners.delete(cb);
  },
  async openExternal(url: string) {
    window.open(url, '_blank', 'noopener,noreferrer');
  },
  async showInExplorer() {},
  async selectFolder() {
    return 'C:\\Users\\User';
  },
};

export const moBridge: MOBridgeAPI = typeof window !== 'undefined' && window.moBridge ? window.moBridge : webFallbackBridge;
