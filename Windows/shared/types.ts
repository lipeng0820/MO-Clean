// @vibe-sync:parity — Shared data models between Electron Main Process and React Renderer

export type MOSection =
  | 'onboarding'
  | 'dependencies'
  | 'overview'
  | 'audit'
  | 'fileCleaner'
  | 'iphoneCare'
  | 'aiForensics'
  | 'workbench'
  | 'report';

export type AuditSubTab = 'hardware' | 'storage' | 'logs' | 'startup' | 'junk';

export type AppLanguage =
  | 'auto'
  | 'zh-Hans'
  | 'en'
  | 'ja'
  | 'fr'
  | 'ru'
  | 'es'
  | 'de'
  | 'ko';

export type ThemeMode = 'dark' | 'light';

export type PriorityLevel = 'P0' | 'P1' | 'P2';

export interface PermissionBoundaryInfo {
  isElevated: boolean;
  platform: NodeJS.Platform;
  executionMode: 'live-win32' | 'preview-demo';
  powerShellVersion: string;
  userName: string;
  hostName: string;
  standardCapabilities: string[];
  adminOptionalCapabilities: string[];
  adminReadOnlyCommands: { labelZh: string; labelEn: string; command: string }[];
}

export interface VolumeInfo {
  driveLetter: string;
  label: string;
  fileSystem: string;
  totalBytes: number;
  freeBytes: number;
  usedPct: number;
}

export interface NtfsHiddenSpace {
  hiberfilBytes: number;
  pagefileBytes: number;
  swapfileBytes: number;
  recycleBinBytes: number;
  softwareDistributionBytes: number;
  deliveryOptimizationBytes: number;
  winSxSBytes: number;
  winSxSTimedOut: boolean;
}

export interface VssShadowInfo {
  permissionRequired: boolean;
  shadowCount: number | null;
  allocatedBytes: number | null;
  maxBytes: number | null;
  restorePointCount: number | null;
  noteZh: string;
  noteEn: string;
  adminCommands: string[];
}

export interface SystemEventRecord {
  providerName: string;
  eventId: number;
  level: 'Critical' | 'Error' | 'Warning' | 'Information';
  timeCreated: string;
  channel: string;
  message: string;
}

export interface CrashInventory {
  minidumpCount: number;
  minidumpBytes: number;
  memoryDmpBytes: number;
  liveKernelReportsCount: number;
  liveKernelReportsBytes: number;
  crashDumpsCount: number;
  crashDumpsBytes: number;
  werCount: number;
  werBytes: number;
  recentCrashEvents: SystemEventRecord[];
}

export interface ProcessMetric {
  pid: number;
  name: string;
  cpuPct: number;
  workingSetBytes: number;
  privateBytes: number;
  handleCount: number;
  writeTransferBytes: number;
  commandLine: string;
  tag?: string;
}

export interface BaselineTelemetry {
  osName: string;
  osBuild: string;
  architecture: string;
  computerModel: string;
  cpuName: string;
  cpuCores: number;
  cpuThreads: number;
  ramTotalBytes: number;
  ramAvailableBytes: number;
  committedBytes: number;
  commitLimitBytes: number;
  commitRatioPct: number;
  cpuUsagePct: number;
  processorQueueLength: number;
  hardPageFaultsPerSec: number;
  lastBootTime: string;
  uptimeHours: number;
  volumes: VolumeInfo[];
  ntfsHidden: NtfsHiddenSpace;
  vssInfo: VssShadowInfo;
  crashInventory: CrashInventory;
  topProcesses: ProcessMetric[];
}

export interface EventChannelStat {
  logName: string;
  fileSizeBytes: number;
  recordCount: number;
  lastWriteTime: string;
  isBloated: boolean;
}

export interface EventSourceBurst {
  providerName: string;
  eventId: number;
  channel: string;
  count: number;
  level: string;
  sampleMessage: string;
}

export interface SsdHeavyWriter {
  processName: string;
  pid: number;
  cumulativeWriteBytes: number;
  liveWriteKBPerSec: number;
  causeTagZh: string;
  causeTagEn: string;
  detail: string;
}

export interface BloatedLogItem {
  path: string;
  sizeBytes: number;
  modifiedAt: string;
  source: string;
}

export interface LogAndWriteTelemetry {
  eventChannels: EventChannelStat[];
  topEventProviders: EventSourceBurst[];
  liveSampling: {
    durationSec: number;
    avgCpuPct: number;
    peakCpuPct: number;
    diskWriteMBs: number;
    processSpawnPerSec: number;
    suspiciousSpawnBursts: string[];
  };
  ssdTopWriters: SsdHeavyWriter[];
  srumAdvisory: {
    command: string;
    noteZh: string;
    noteEn: string;
  };
  bloatedLogFiles: BloatedLogItem[];
}

export interface StartupRunEntry {
  hive: string;
  keyPath: string;
  name: string;
  command: string;
  binaryExists: boolean;
  isThirdParty: boolean;
  publisher: string;
}

export interface ServiceAuditItem {
  serviceName: string;
  displayName: string;
  startType: string;
  state: string;
  binaryPath: string;
  publisher: string;
  scmFailures7d: number;
  hasWatchdog: boolean;
}

export interface ScheduledTaskAuditItem {
  taskPath: string;
  taskName: string;
  state: string;
  triggerSummary: string;
  lastRunTime: string;
  lastResultCode: number;
  nextRunTime: string;
  actionCommand: string;
  binaryExists: boolean;
  isOvernightTrigger: boolean;
  isThirdParty: boolean;
}

export interface OvernightHourBucket {
  hourLabel: string; // "00:00", "01:00", ..., "05:00"
  wakeCount: number;
  sleepCount: number;
  updateEvents: number;
  taskRuns: number;
  notes: string[];
}

export interface StartupOvernightTelemetry {
  runEntries: StartupRunEntry[];
  thirdPartyAutoServices: ServiceAuditItem[];
  scheduledTasks: ScheduledTaskAuditItem[];
  powerConfig: {
    sleepStatesSummary: string;
    supportsS3: boolean;
    supportsS0ModernStandby: boolean;
    activePowerPlan: string;
    lastWakeSummary: string;
    wakeTimers: string[];
    wakeArmedDevices: string[];
    powerRequestsAdminCommand: string;
    sleepStudyApplicable: boolean;
  };
  overnightTimeline: OvernightHourBucket[];
  overnightVerdict: {
    suspiciousActivityDetected: boolean;
    summaryZh: string;
    summaryEn: string;
  };
}

export interface PhysicalDiskHealth {
  friendlyName: string;
  model: string;
  busType: string;
  mediaType: string;
  sizeBytes: number;
  healthStatus: string;
  operationalStatus: string;
  isRaidMode: boolean;
  wearPct: number | null;
  temperatureC: number | null;
  powerOnHours: number | null;
  readErrors: number | null;
  writeErrors: number | null;
  smartSource: 'StorageReliabilityCounter' | 'smartctl' | 'RAID-Permission-Limited';
  smartNoticeZh: string;
  smartNoticeEn: string;
}

export interface ThirdPartyDriverItem {
  driverName: string;
  provider: string;
  className: string;
  state: string;
  infName: string;
  category: 'virtual-display' | 'network' | 'anticheat' | 'other';
  conflictNoteZh?: string;
  conflictNoteEn?: string;
}

export interface NetAdapterMetric {
  name: string;
  description: string;
  status: string;
  linkSpeed: string;
  interfaceMetric: number;
  isVirtual: boolean;
  isWifi: boolean;
  isEthernet: boolean;
  dnsServers: string[];
}

export interface HardwareNetworkTelemetry {
  disks: PhysicalDiskHealth[];
  smartFallback: {
    smartctlInstalled: boolean;
    smartctlPath: string | null;
    adminCommand: string;
    noteZh: string;
    noteEn: string;
  };
  storageEvents30d: SystemEventRecord[];
  battery: {
    present: boolean;
    designCapacityMwh: number | null;
    fullChargeCapacityMwh: number | null;
    healthPct: number | null;
    cycleCount: number | null;
    chargePct: number | null;
    isPluggedIn: boolean;
    source: string;
  };
  thermalAndGpu: {
    throttlingEvent37Count: number;
    gpus: { name: string; driverVersion: string; vramMB: number; status: string }[];
    highPowerProcesses: string[];
  };
  securityBaseline: {
    bitLockerSummary: string;
    defenderRealtimeEnabled: boolean | null;
    defenderSignatureAgeDays: number | null;
    secureBootEnabled: boolean | null;
    tpmPresent: boolean | null;
    tpmReady: boolean | null;
    vbsHvciStatus: string;
  };
  thirdPartyDrivers: ThirdPartyDriverItem[];
  networkAudit: {
    adapters: NetAdapterMetric[];
    wifiBeatsEthernetConflict: boolean;
    multiTunnelConflict: boolean;
    conflictSummaryZh: string;
    conflictSummaryEn: string;
    adminMetricFixCommand: string | null;
    adminMetricRollbackCommand: string | null;
  };
}

export type ZombieCategoryId =
  | 'system_logs_dumps'
  | 'gpu_creative_cache'
  | 'dead_app_updaters'
  | 'dev_pkg_caches'
  | 'uninstalled_residues';

export interface ZombieJunkCandidate {
  id: string;
  category: ZombieCategoryId;
  name: string;
  path: string;
  sizeBytes: number;
  timedOut: boolean;
  isReadOnlyWarning: boolean;
  preservesUserConfig: boolean;
  reparsePointProtected: boolean;
  officialCleanCommand?: string;
  crossCheckNoteZh: string;
  crossCheckNoteEn: string;
  requiresAdmin: boolean;
}

export interface ZombieJunkTelemetry {
  crashRootCauseChain: {
    headlineZh: string;
    headlineEn: string;
    mermaidDiagram: string;
    evidenceStepsZh: string[];
    evidenceStepsEn: string[];
  };
  candidates: ZombieJunkCandidate[];
  totalReclaimableBytes: number;
}

export interface RatingDimension {
  id: 'hardware' | 'storage' | 'runtime' | 'logs' | 'security';
  titleZh: string;
  titleEn: string;
  stars: number; // 1.0 - 5.0
  status: 'calm' | 'watch' | 'action';
  summaryZh: string;
  summaryEn: string;
}

export interface CalmRating {
  overallStars: number;
  dimensions: RatingDimension[];
  headlineZh: string;
  headlineEn: string;
  gapSummaryZh: string;
  gapSummaryEn: string;
}

export interface FiveGateProof {
  crossDriveVerified: boolean;
  activeHandleChecked: boolean;
  userConfigPreserved: boolean;
  officialCmdOrRecycleBin: boolean;
  backupAndRollbackReady: boolean;
  summaryZh: string;
  summaryEn: string;
}

export interface AIFeasibilityNote {
  content: string;
  model: string;
  timestamp: string;
}

export interface InterventionItem {
  id: string;
  priority: PriorityLevel;
  category: string;
  titleZh: string;
  titleEn: string;
  targetPathOrName: string;
  reasonZh: string;
  reasonEn: string;
  impactZh: string;
  impactEn: string;
  affectsUserData: boolean;
  estimatedReclaimBytes: number;
  requiresAdmin: boolean;
  isLockedReadOnly: boolean;
  selected: boolean;
  fiveGate: FiveGateProof;
  nonAdminCommand?: string;
  adminScript?: string;
  rollbackScript: string;
  aiNote?: AIFeasibilityNote;
}

export interface BackupVaultRecord {
  id: string;
  createdAt: string;
  backupDir: string;
  itemTitle: string;
  itemType: 'registry' | 'service' | 'scheduled-task' | 'file-recycle';
  originalTarget: string;
  backupArtifactPath: string;
  rollbackCommand: string;
  restored: boolean;
}

export interface ExecutionLogEntry {
  id: string;
  timestamp: string;
  itemId: string;
  title: string;
  status: 'success' | 'failed' | 'cancelled' | 'admin-script-ready';
  output: string;
}

export interface UserIntentProfile {
  isDeveloper: boolean;
  isCreativeEditor: boolean;
  isHeavyGamer: boolean;
  usesRemoteControlOrProxy: boolean;
  suppressNormalBackgroundAlerts: boolean;
}

export interface AuditSnapshot {
  id: string;
  collectedAt: string;
  durationSec: number;
  permission: PermissionBoundaryInfo;
  baseline: BaselineTelemetry;
  logsAndWrites: LogAndWriteTelemetry;
  startupOvernight: StartupOvernightTelemetry;
  hardwareNetwork: HardwareNetworkTelemetry;
  zombieJunk: ZombieJunkTelemetry;
  rating: CalmRating;
}

export interface BeforeAfterComparison {
  beforeAt: string;
  afterAt: string;
  metrics: {
    labelZh: string;
    labelEn: string;
    before: string;
    after: string;
    delta: string;
    improved: boolean;
  }[];
  vssWinSxSReTrimNoteZh: string;
  vssWinSxSReTrimNoteEn: string;
}

// --- Space Lens & 5-Layer Deep Uninstaller ---

export interface DiskNode {
  id: string;
  name: string;
  path: string;
  sizeBytes: number;
  isDirectory: boolean;
  isProtected: boolean;
  isReparsePoint: boolean;
  modifiedAt: string;
  children?: DiskNode[];
}

export interface DiskScanProgress {
  scannedFiles: number;
  scannedDirs: number;
  scannedBytes: number;
  currentPath: string;
  paused: boolean;
}

export type UninstallTier = 'official_app' | 'cli_variant_cache' | 'personal_config' | 'user_docs_external';

export interface UninstallArtifactItem {
  id: string;
  tier: UninstallTier;
  kindLabelZh: string;
  kindLabelEn: string;
  name: string;
  path: string;
  sizeBytes: number;
  selected: boolean;
  evidenceBadgeZh: string;
  evidenceBadgeEn: string;
  isSymlinkOrJunction: boolean;
  requiresAdmin: boolean;
}

export interface ThirdPartyProtectedItem {
  name: string;
  path: string;
  reasonZh: string;
  reasonEn: string;
}

export interface AppUninstallPlan {
  id: string;
  appName: string;
  publisher: string;
  version: string;
  isEcosystemSuite: boolean;
  ecosystemId?: string;
  runningProcesses: { pid: number; name: string }[];
  artifacts: UninstallArtifactItem[];
  protectedThirdParty: ThirdPartyProtectedItem[];
  securityAuditNoteZh?: string;
  securityAuditNoteEn?: string;
  packageManagerCommands: { manager: string; command: string }[];
  shellProfileHints: { filePath: string; lineNumbers: number[]; preview: string }[];
}

export interface EcosystemQuickStatus {
  id: string;
  titleZh: string;
  titleEn: string;
  subtitleZh: string;
  subtitleEn: string;
  detected: boolean;
  totalBytes: number;
  itemCount: number;
  securityNoteZh: string;
  securityNoteEn: string;
}

export interface TrashedFileRecord {
  id: string;
  originalPath: string;
  name: string;
  sizeBytes: number;
  trashedAt: string;
  restored: boolean;
}

// --- Dependencies ---

export interface DependencyToolStatus {
  id: 'winget' | 'scoop' | 'smartmontools' | 'ollama' | 'libimobiledevice';
  name: string;
  purposeZh: string;
  purposeEn: string;
  installed: boolean;
  version: string | null;
  path: string | null;
  installCommand: string;
  upgradeCommand: string;
  uninstallCommand: string;
}

// --- AI Forensics ---

export type LLMProviderId =
  | 'antigravity_acp'
  | 'gemini'
  | 'openai'
  | 'utoken'
  | 'openrouter'
  | 'custom'
  | 'ollama';

export interface LLMConfig {
  mode: 'acp' | 'api';
  provider: LLMProviderId;
  baseUrl: string;
  model: string;
  reasoningEffort: 'medium' | 'high' | 'xhigh';
  customRedactTerms: string[];
  hasSavedApiKey: boolean;
}

export interface AntigravityStatus {
  installed: boolean;
  loggedIn: boolean;
  binaryPath: string | null;
  modelLabel: string;
  statusTextZh: string;
  statusTextEn: string;
}

export interface AIChatMessage {
  id: string;
  role: 'user' | 'assistant';
  content: string;
  model?: string;
  timestamp: string;
}

// --- iPhone Care (Windows) ---

export interface WindowsIOSBackupItem {
  id: string;
  path: string;
  deviceName: string;
  sizeBytes: number;
  modifiedAt: string;
}

export interface IPhoneWindowsSnapshot {
  appleDriverInstalled: boolean;
  libimobiledeviceAvailable: boolean;
  deviceConnected: boolean;
  deviceName: string | null;
  productType: string | null;
  iosVersion: string | null;
  batteryHealthPct: number | null;
  batteryCycles: number | null;
  storageTotalBytes: number;
  storageFreeBytes: number;
  localWindowsBackups: WindowsIOSBackupItem[];
  guidedStepsZh: string[];
  guidedStepsEn: string[];
  debugLogs: string[];
}

// --- Two-Tier Auto-Updater ---

export type UpdateReminderTier = 'none' | 'tier1Highlight' | 'tier2Bubble';

export interface GitHubReleaseInfo {
  tagName: string;
  version: string;
  title: string;
  releaseNotes: string;
  htmlUrl: string;
  publishedAt: string | null;
  installerAssetName: string | null;
  installerDownloadUrl: string | null;
  installerSizeBytes: number;
  portableAssetName: string | null;
  portableDownloadUrl: string | null;
  expectedSha256: string | null;
}

export interface UpdaterState {
  currentVersion: string;
  phase:
    | 'idle'
    | 'checking'
    | 'upToDate'
    | 'available'
    | 'downloading'
    | 'verifying'
    | 'readyToInstall'
    | 'failed';
  availableRelease: GitHubReleaseInfo | null;
  versionsBehind: number;
  reminderTier: UpdateReminderTier;
  progress: number;
  receivedBytes: number;
  totalBytes: number;
  statusDetail: string;
  downloadedInstallerPath: string | null;
  errorMessage: string | null;
  checkedAt: string | null;
}
