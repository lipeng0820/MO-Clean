import { contextBridge, ipcRenderer } from 'electron';
import type {
  AntigravityStatus,
  AppUninstallPlan,
  AuditSnapshot,
  BackupVaultRecord,
  BeforeAfterComparison,
  DependencyToolStatus,
  DiskNode,
  DiskScanProgress,
  EcosystemQuickStatus,
  IPhoneWindowsSnapshot,
  InterventionItem,
  LLMConfig,
  PermissionBoundaryInfo,
  TrashedFileRecord,
  UpdaterState,
  UserIntentProfile,
} from '../shared/types';

export interface MOBridgeAPI {
  getAppInfo(): Promise<{ version: string; platform: NodeJS.Platform; isPreviewMode: boolean }>;
  getPermissionBoundary(): Promise<PermissionBoundaryInfo>;
  runFullAudit(intent: UserIntentProfile, forcePreview?: boolean): Promise<{
    snapshot: AuditSnapshot;
    interventions: InterventionItem[];
  }>;
  cancelAudit(): Promise<void>;
  onAuditProgress(cb: (payload: { progress: number; phaseZh: string; phaseEn: string }) => void): () => void;

  // Remediation & Backup
  executeNonAdminIntervention(item: InterventionItem): Promise<{
    ok: boolean;
    output: string;
    backupRecord?: BackupVaultRecord;
  }>;
  cancelActiveExecution(): Promise<void>;
  onExecLogLine(cb: (line: string) => void): () => void;
  computeComparison(before: AuditSnapshot, after: AuditSnapshot): Promise<BeforeAfterComparison>;
  exportMarkdownReport(
    snapshot: AuditSnapshot,
    interventions: InterventionItem[],
    comparison: BeforeAfterComparison | null
  ): Promise<{ savedPath: string | null; markdown: string }>;

  // Space Lens & Deep Uninstaller
  startSpaceLensScan(rootPath: string): Promise<DiskNode>;
  pauseSpaceLensScan(): Promise<void>;
  resumeSpaceLensScan(): Promise<void>;
  cancelSpaceLensScan(): Promise<void>;
  onSpaceLensProgress(cb: (p: DiskScanProgress) => void): () => void;
  trashPaths(paths: string[]): Promise<{ moved: TrashedFileRecord[]; failed: { path: string; error: string }[] }>;
  listEcosystems(): Promise<EcosystemQuickStatus[]>;
  scanClaudeSuite(): Promise<AppUninstallPlan>;
  gracefulStopProcesses(pids: number[]): Promise<{ ok: boolean; output: string }>;

  // Dependencies & iPhone Care
  checkDependencies(): Promise<DependencyToolStatus[]>;
  runDependencyCommand(command: string): Promise<{ ok: boolean; output: string }>;
  scanIPhone(): Promise<IPhoneWindowsSnapshot>;

  // AI Forensics & Secret Vault
  probeAntigravity(): Promise<AntigravityStatus>;
  saveApiKey(provider: string, key: string): Promise<boolean>;
  hasApiKey(provider: string): Promise<boolean>;
  buildRedactedPreview(snapshot: AuditSnapshot, customTerms: string[]): Promise<string>;
  testAiConnection(config: LLMConfig): Promise<{ ok: boolean; message: string }>;
  askAiDeepReport(config: LLMConfig, snapshot: AuditSnapshot, lang: string): Promise<{ content: string; model: string }>;
  askAiFeasibility(config: LLMConfig, item: InterventionItem, lang: string): Promise<{ content: string; model: string }>;
  askAiChat(config: LLMConfig, snapshot: AuditSnapshot | null, question: string, lang: string): Promise<{ content: string; model: string }>;

  // Two-Tier Updater
  getUpdaterState(): Promise<UpdaterState>;
  checkForUpdates(userInitiated: boolean): Promise<UpdaterState>;
  dismissTier2Bubble(): Promise<UpdaterState>;
  downloadUpdate(): Promise<UpdaterState>;
  launchDownloadedInstaller(): Promise<{ ok: boolean; error?: string }>;
  onUpdaterState(cb: (state: UpdaterState) => void): () => void;

  // Shell helpers
  openExternal(url: string): Promise<void>;
  showInExplorer(targetPath: string): Promise<void>;
  selectFolder(): Promise<string | null>;
}

const api: MOBridgeAPI = {
  getAppInfo: () => ipcRenderer.invoke('mo:getAppInfo'),
  getPermissionBoundary: () => ipcRenderer.invoke('mo:getPermissionBoundary'),
  runFullAudit: (intent, forcePreview) => ipcRenderer.invoke('mo:runFullAudit', intent, forcePreview),
  cancelAudit: () => ipcRenderer.invoke('mo:cancelAudit'),
  onAuditProgress: (cb) => {
    const handler = (_: Electron.IpcRendererEvent, payload: { progress: number; phaseZh: string; phaseEn: string }) => cb(payload);
    ipcRenderer.on('mo:auditProgress', handler);
    return () => ipcRenderer.removeListener('mo:auditProgress', handler);
  },

  executeNonAdminIntervention: (item) => ipcRenderer.invoke('mo:executeNonAdminIntervention', item),
  cancelActiveExecution: () => ipcRenderer.invoke('mo:cancelActiveExecution'),
  onExecLogLine: (cb) => {
    const handler = (_: Electron.IpcRendererEvent, line: string) => cb(line);
    ipcRenderer.on('mo:execLogLine', handler);
    return () => ipcRenderer.removeListener('mo:execLogLine', handler);
  },
  computeComparison: (before, after) => ipcRenderer.invoke('mo:computeComparison', before, after),
  exportMarkdownReport: (snapshot, interventions, comparison) =>
    ipcRenderer.invoke('mo:exportMarkdownReport', snapshot, interventions, comparison),

  startSpaceLensScan: (rootPath) => ipcRenderer.invoke('mo:startSpaceLensScan', rootPath),
  pauseSpaceLensScan: () => ipcRenderer.invoke('mo:pauseSpaceLensScan'),
  resumeSpaceLensScan: () => ipcRenderer.invoke('mo:resumeSpaceLensScan'),
  cancelSpaceLensScan: () => ipcRenderer.invoke('mo:cancelSpaceLensScan'),
  onSpaceLensProgress: (cb) => {
    const handler = (_: Electron.IpcRendererEvent, p: DiskScanProgress) => cb(p);
    ipcRenderer.on('mo:spaceLensProgress', handler);
    return () => ipcRenderer.removeListener('mo:spaceLensProgress', handler);
  },
  trashPaths: (paths) => ipcRenderer.invoke('mo:trashPaths', paths),
  listEcosystems: () => ipcRenderer.invoke('mo:listEcosystems'),
  scanClaudeSuite: () => ipcRenderer.invoke('mo:scanClaudeSuite'),
  gracefulStopProcesses: (pids) => ipcRenderer.invoke('mo:gracefulStopProcesses', pids),

  checkDependencies: () => ipcRenderer.invoke('mo:checkDependencies'),
  runDependencyCommand: (command) => ipcRenderer.invoke('mo:runDependencyCommand', command),
  scanIPhone: () => ipcRenderer.invoke('mo:scanIPhone'),

  probeAntigravity: () => ipcRenderer.invoke('mo:probeAntigravity'),
  saveApiKey: (provider, key) => ipcRenderer.invoke('mo:saveApiKey', provider, key),
  hasApiKey: (provider) => ipcRenderer.invoke('mo:hasApiKey', provider),
  buildRedactedPreview: (snapshot, customTerms) => ipcRenderer.invoke('mo:buildRedactedPreview', snapshot, customTerms),
  testAiConnection: (config) => ipcRenderer.invoke('mo:testAiConnection', config),
  askAiDeepReport: (config, snapshot, lang) => ipcRenderer.invoke('mo:askAiDeepReport', config, snapshot, lang),
  askAiFeasibility: (config, item, lang) => ipcRenderer.invoke('mo:askAiFeasibility', config, item, lang),
  askAiChat: (config, snapshot, question, lang) => ipcRenderer.invoke('mo:askAiChat', config, snapshot, question, lang),

  getUpdaterState: () => ipcRenderer.invoke('mo:getUpdaterState'),
  checkForUpdates: (userInitiated) => ipcRenderer.invoke('mo:checkForUpdates', userInitiated),
  dismissTier2Bubble: () => ipcRenderer.invoke('mo:dismissTier2Bubble'),
  downloadUpdate: () => ipcRenderer.invoke('mo:downloadUpdate'),
  launchDownloadedInstaller: () => ipcRenderer.invoke('mo:launchDownloadedInstaller'),
  onUpdaterState: (cb) => {
    const handler = (_: Electron.IpcRendererEvent, s: UpdaterState) => cb(s);
    ipcRenderer.on('mo:updaterState', handler);
    return () => ipcRenderer.removeListener('mo:updaterState', handler);
  },

  openExternal: (url) => ipcRenderer.invoke('mo:openExternal', url),
  showInExplorer: (targetPath) => ipcRenderer.invoke('mo:showInExplorer', targetPath),
  selectFolder: () => ipcRenderer.invoke('mo:selectFolder'),
};

contextBridge.exposeInMainWorld('moBridge', api);
