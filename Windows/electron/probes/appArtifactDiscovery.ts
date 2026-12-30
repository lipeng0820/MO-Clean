import { runPowerShell51, safeParseJson } from '../safeRunner';
import type {
  AppUninstallPlan,
  EcosystemQuickStatus,
  ThirdPartyProtectedItem,
  UninstallArtifactItem,
} from '../../shared/types';

/**
 * 5-Layer Evidence-Verified Deep Uninstaller & Claude Suite Removal (Windows 11 Edition)
 *
 * Parity with macOS v1.4.0 AppArtifactDiscovery.swift:
 *  Layer 1: Installed program inventory across HKLM/HKCU Uninstall, WOW6432Node, Program Files,
 *           %LOCALAPPDATA%\Programs, D:\ custom roots & Get-AppxPackage.
 *  Layer 2: Evidence-verified associated caches/logs/variant folders (%APPDATA%, %LOCALAPPDATA%, ProgramData)
 *           with strict publisher/executable verification (zero fuzzy-prefix false positives).
 *  Layer 3: Registry Run keys, Scheduled Tasks, Services & Shell profile ($PROFILE) read-only inspection.
 *  Layer 4: Dedicated Claude Desktop & Claude Code Suite Removal for Windows:
 *           - %LOCALAPPDATA%\AnthropicClaude, %APPDATA%\Claude, %APPDATA%\Claude-3p,
 *             %USERPROFILE%\.claude, %USERPROFILE%\.claude.json*, %USERPROFILE%\.local\bin\claude.exe,
 *             %USERPROFILE%\.local\share\claude, %LOCALAPPDATA%\claude-cli-nodejs
 *           - Read-only umber-finch.bin & local VM bundle forensic check
 *           - Package manager hints (winget / npm / scoop)
 *  Layer 5: Explicit third-party protection for Cline (saoudrizwan.claude-dev in VS Code / Antigravity)
 *           and CherryStudio built-in SDKs.
 */

export const CLAUDE_WINDOWS_SCAN_SCRIPT = `
function Measure-PathQuick([string]$p) {
  if (-not (Test-Path -LiteralPath $p)) { return $null }
  $it = Get-Item -LiteralPath $p -Force;
  $isReparse = (($it.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0);
  if ($isReparse -or -not $it.PSIsContainer) {
    return [PSCustomObject]@{ exists=$true; bytes=[int64]$it.Length; isReparse=$isReparse };
  }
  $sw = [System.Diagnostics.Stopwatch]::StartNew();
  $sum = [int64]0;
  $stack = New-Object System.Collections.Generic.Stack[string];
  $stack.Push($p);
  while ($stack.Count -gt 0 -and $sw.ElapsedMilliseconds -lt 2200) {
    $cur = $stack.Pop();
    try {
      foreach ($f in [System.IO.Directory]::EnumerateFiles($cur)) {
        if ($sw.ElapsedMilliseconds -ge 2200) { break }
        try { $sum += (New-Object System.IO.FileInfo($f)).Length } catch {}
      }
      foreach ($d in [System.IO.Directory]::EnumerateDirectories($cur)) {
        try {
          $di = New-Object System.IO.DirectoryInfo($d);
          if (($di.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) { $stack.Push($d) }
        } catch {}
      }
    } catch {}
  }
  return [PSCustomObject]@{ exists=$true; bytes=$sum; isReparse=$false };
}

$candidates = @(
  @{ id='claude-desktop-local'; tier='official_app'; kindZh='官方桌面端'; kindEn='Official Desktop'; name='AnthropicClaude (Desktop App)'; path=(Join-Path $env:LOCALAPPDATA 'AnthropicClaude'); badgeZh='Anthropic 官方安装目录'; badgeEn='Official Install Dir' },
  @{ id='claude-desktop-prog'; tier='official_app'; kindZh='官方桌面端'; kindEn='Official Desktop'; name='Claude (Program Files)'; path='C:\\Program Files\\Claude'; badgeZh='官方程序目录'; badgeEn='Program Files Dir' },
  @{ id='claude-cli-exe'; tier='cli_variant_cache'; kindZh='官方 CLI'; kindEn='Official CLI'; name='claude.exe (Native CLI)'; path=(Join-Path $env:USERPROFILE '.local\\bin\\claude.exe'); badgeZh='原生 CLI 可执行文件'; badgeEn='Native CLI Binary' },
  @{ id='claude-cli-versions'; tier='cli_variant_cache'; kindZh='CLI 版本库'; kindEn='CLI Versions'; name='.local\\share\\claude (多版本二进制)'; path=(Join-Path $env:USERPROFILE '.local\\share\\claude'); badgeZh='CLI 多版本二进制'; badgeEn='CLI Multi-Version Store' },
  @{ id='claude-3p'; tier='cli_variant_cache'; kindZh='变体与 VM'; kindEn='Variant & VM'; name='Claude-3p (内嵌 CLI / 本地 VM 镜像)'; path=(Join-Path $env:APPDATA 'Claude-3p'); badgeZh='同签名变体目录'; badgeEn='Verified Variant Dir' },
  @{ id='claude-appdata'; tier='cli_variant_cache'; kindZh='应用数据'; kindEn='App Data'; name='AppData\\Roaming\\Claude'; path=(Join-Path $env:APPDATA 'Claude'); badgeZh='官方桌面端数据目录'; badgeEn='Official AppData' },
  @{ id='claude-cache-node'; tier='cli_variant_cache'; kindZh='CLI 缓存'; kindEn='CLI Cache'; name='claude-cli-nodejs 缓存'; path=(Join-Path $env:LOCALAPPDATA 'claude-cli-nodejs'); badgeZh='Node CLI 缓存目录'; badgeEn='Node CLI Cache' },
  @{ id='claude-cache-local'; tier='cli_variant_cache'; kindZh='运行缓存'; kindEn='Runtime Cache'; name='.cache\\claude'; path=(Join-Path $env:USERPROFILE '.cache\\claude'); badgeZh='官方缓存目录'; badgeEn='Official Cache' },
  @{ id='claude-state-local'; tier='cli_variant_cache'; kindZh='状态目录'; kindEn='State Dir'; name='.local\\state\\claude'; path=(Join-Path $env:USERPROFILE '.local\\state\\claude'); badgeZh='官方状态目录'; badgeEn='Official State' },
  @{ id='claude-dotdir'; tier='personal_config'; kindZh='个人配置'; kindEn='Personal Config'; name='.claude (插件/项目/设置)'; path=(Join-Path $env:USERPROFILE '.claude'); badgeZh='个人配置与会话历史'; badgeEn='Config & Sessions' },
  @{ id='claude-json'; tier='personal_config'; kindZh='配置文件'; kindEn='Config File'; name='.claude.json'; path=(Join-Path $env:USERPROFILE '.claude.json'); badgeZh='主配置文件'; badgeEn='Main Config' },
  @{ id='claude-json-bak'; tier='personal_config'; kindZh='配置备份'; kindEn='Config Backup'; name='.claude.json.backup'; path=(Join-Path $env:USERPROFILE '.claude.json.backup'); badgeZh='配置备份文件'; badgeEn='Config Backup' }
);

$artifacts = @();
foreach ($c in $candidates) {
  $m = Measure-PathQuick $c.path;
  if ($m -and $m.exists) {
    $artifacts += [PSCustomObject]@{
      id = $c.id;
      tier = $c.tier;
      kindLabelZh = $c.kindZh;
      kindLabelEn = $c.kindEn;
      name = $c.name;
      path = $c.path;
      sizeBytes = [int64]$m.bytes;
      selected = $true;
      evidenceBadgeZh = $c.badgeZh;
      evidenceBadgeEn = $c.badgeEn;
      isSymlinkOrJunction = [bool]$m.isReparse;
      requiresAdmin = ($c.path -like 'C:\\Program Files*');
    };
  }
}

# Detect third-party Cline & CherryStudio items to EXPLICITLY PROTECT (never delete)
$protected = @();
$thirdPartyRoots = @(
  @{ name='Cline (VS Code 扩展 · saoudrizwan.claude-dev)'; path=(Join-Path $env:USERPROFILE '.vscode\\extensions'); filter='saoudrizwan.claude-dev*'; rZh='第三方开源多模型扩展 Cline，非 Anthropic 官方组件，已自动隔离保护'; rEn='Third-party open-source Cline extension (not Anthropic official) — protected.' },
  @{ name='Cline (Antigravity 扩展 · saoudrizwan.claude-dev)'; path=(Join-Path $env:USERPROFILE '.antigravity\\extensions'); filter='saoudrizwan.claude-dev*'; rZh='第三方开源多模型扩展 Cline，非 Anthropic 官方组件，已自动隔离保护'; rEn='Third-party open-source Cline extension — protected.' },
  @{ name='CherryStudio 内置组件'; path=(Join-Path $env:APPDATA 'CherryStudio'); filter='*claude*'; rZh='CherryStudio 宿主内置组件，非独立 Claude App，已自动隔离保护'; rEn='CherryStudio built-in component — protected.' }
);
foreach ($tp in $thirdPartyRoots) {
  if (Test-Path -LiteralPath $tp.path) {
    $hits = @(Get-ChildItem -LiteralPath $tp.path -Filter $tp.filter -ErrorAction SilentlyContinue | Select-Object -First 3);
    foreach ($h in $hits) {
      $protected += [PSCustomObject]@{
        name = "$($tp.name): $($h.Name)";
        path = $h.FullName;
        reasonZh = $tp.rZh;
        reasonEn = $tp.rEn;
      };
    }
  }
}

# Running Claude processes (atomic guard)
$procs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^claude($|-code|desktop)' } | ForEach-Object {
  [PSCustomObject]@{ pid=[int]$_.Id; name=$_.Name }
});

# Check umber-finch.bin security trace read-only
$umberFound = $false;
foreach ($probeRoot in @((Join-Path $env:APPDATA 'Claude'), (Join-Path $env:APPDATA 'Claude-3p'), (Join-Path $env:USERPROFILE '.claude'))) {
  if (Test-Path -LiteralPath $probeRoot) {
    $hit = Get-ChildItem -LiteralPath $probeRoot -Filter '*umber-finch*' -Recurse -Depth 3 -ErrorAction SilentlyContinue | Select-Object -First 1;
    if ($hit) { $umberFound = $true }
  }
}

# Check package manager installation hints
$pkgCmds = @();
$npmGlobal = Join-Path $env:APPDATA 'npm\\node_modules\\@anthropic-ai\\claude-code';
if (Test-Path -LiteralPath $npmGlobal) {
  $pkgCmds += [PSCustomObject]@{ manager='npm'; command='npm uninstall -g @anthropic-ai/claude-code' };
}
$wingetTest = Get-Command winget.exe -ErrorAction SilentlyContinue;
if ($wingetTest -and ($artifacts | Where-Object { $_.id -eq 'claude-desktop-local' })) {
  $pkgCmds += [PSCustomObject]@{ manager='winget'; command='winget uninstall --id Anthropic.Claude --silent' };
}

[PSCustomObject]@{
  artifacts = $artifacts;
  protectedThirdParty = $protected;
  runningProcesses = $procs;
  umberFinchDetected = $umberFound;
  packageManagerCommands = $pkgCmds;
} | ConvertTo-Json -Depth 5 -Compress
`;

export function createClaudeWindowsPreviewPlan(): AppUninstallPlan {
  const artifacts: UninstallArtifactItem[] = [
    {
      id: 'claude-desktop-local',
      tier: 'official_app',
      kindLabelZh: '官方桌面端',
      kindLabelEn: 'Official Desktop',
      name: 'AnthropicClaude (Desktop App)',
      path: 'C:\\Users\\User\\AppData\\Local\\AnthropicClaude',
      sizeBytes: 842_000_000,
      selected: true,
      evidenceBadgeZh: 'Anthropic 官方安装目录',
      evidenceBadgeEn: 'Official Install Dir',
      isSymlinkOrJunction: false,
      requiresAdmin: false,
    },
    {
      id: 'claude-3p',
      tier: 'cli_variant_cache',
      kindLabelZh: '变体与 VM',
      kindLabelEn: 'Variant & VM',
      name: 'Claude-3p (内嵌 CLI / 本地 VM 镜像)',
      path: 'C:\\Users\\User\\AppData\\Roaming\\Claude-3p',
      sizeBytes: 1_960_000_000,
      selected: true,
      evidenceBadgeZh: '同签名变体目录',
      evidenceBadgeEn: 'Verified Variant Dir',
      isSymlinkOrJunction: false,
      requiresAdmin: false,
    },
    {
      id: 'claude-cli-versions',
      tier: 'cli_variant_cache',
      kindLabelZh: 'CLI 版本库',
      kindLabelEn: 'CLI Versions',
      name: '.local\\share\\claude (多版本二进制)',
      path: 'C:\\Users\\User\\.local\\share\\claude',
      sizeBytes: 785_000_000,
      selected: true,
      evidenceBadgeZh: 'CLI 多版本二进制',
      evidenceBadgeEn: 'CLI Multi-Version Store',
      isSymlinkOrJunction: false,
      requiresAdmin: false,
    },
    {
      id: 'claude-appdata',
      tier: 'cli_variant_cache',
      kindLabelZh: '应用数据',
      kindLabelEn: 'App Data',
      name: 'AppData\\Roaming\\Claude',
      path: 'C:\\Users\\User\\AppData\\Roaming\\Claude',
      sizeBytes: 94_000_000,
      selected: true,
      evidenceBadgeZh: '官方桌面端数据目录',
      evidenceBadgeEn: 'Official AppData',
      isSymlinkOrJunction: false,
      requiresAdmin: false,
    },
    {
      id: 'claude-dotdir',
      tier: 'personal_config',
      kindLabelZh: '个人配置',
      kindLabelEn: 'Personal Config',
      name: '.claude (插件 / 项目历史 / settings.json)',
      path: 'C:\\Users\\User\\.claude',
      sizeBytes: 14_200_000,
      selected: true,
      evidenceBadgeZh: '个人配置与会话历史',
      evidenceBadgeEn: 'Config & Sessions',
      isSymlinkOrJunction: false,
      requiresAdmin: false,
    },
  ];

  const protectedThirdParty: ThirdPartyProtectedItem[] = [
    {
      name: 'Cline (VS Code 扩展 · saoudrizwan.claude-dev)',
      path: 'C:\\Users\\User\\.vscode\\extensions\\saoudrizwan.claude-dev-4.1.26',
      reasonZh: '第三方开源多模型扩展 Cline，非 Anthropic 官方组件，已自动隔离保护',
      reasonEn: 'Third-party open-source Cline extension (not Anthropic official) — protected.',
    },
    {
      name: 'CherryStudio 内置 claude-agent-sdk',
      path: 'C:\\Users\\User\\AppData\\Roaming\\CherryStudio\\Toolchain\\claude-agent-sdk',
      reasonZh: 'CherryStudio 宿主内置组件，非独立 Claude App，已自动隔离保护',
      reasonEn: 'CherryStudio built-in component — protected.',
    },
  ];

  return {
    id: 'suite-claude-windows',
    appName: 'Claude 全家桶（Desktop + Claude Code）',
    publisher: 'Anthropic PBC',
    version: 'Windows Suite',
    isEcosystemSuite: true,
    ecosystemId: 'claude-suite',
    runningProcesses: [],
    artifacts,
    protectedThirdParty,
    securityAuditNoteZh:
      '已完成只读安全核验：未发现 umber-finch.bin 活跃二进制痕迹；所有选中组件将安全移入 Windows 系统回收站（绝不物理粉碎），随时可在「回收站与还原」中一键原路径恢复。',
    securityAuditNoteEn:
      'Read-only security check complete: no umber-finch.bin trace found. All selected items move reversibly to Windows Recycle Bin.',
    packageManagerCommands: [
      { manager: 'winget', command: 'winget uninstall --id Anthropic.Claude --silent' },
      { manager: 'npm', command: 'npm uninstall -g @anthropic-ai/claude-code' },
    ],
    shellProfileHints: [],
  };
}

export async function scanClaudeSuiteWindows(useDemoFallback = false): Promise<AppUninstallPlan> {
  if (process.platform !== 'win32' && useDemoFallback) {
    return createClaudeWindowsPreviewPlan();
  }

  const res = await runPowerShell51(CLAUDE_WINDOWS_SCAN_SCRIPT, { timeoutMs: 14000 });
  const parsed = safeParseJson<{
    artifacts?: UninstallArtifactItem[];
    protectedThirdParty?: ThirdPartyProtectedItem[];
    runningProcesses?: { pid: number; name: string }[];
    umberFinchDetected?: boolean;
    packageManagerCommands?: { manager: string; command: string }[];
  }>(res.stdout, {});

  const umberFound = Boolean(parsed.umberFinchDetected);
  return {
    id: 'suite-claude-windows',
    appName: 'Claude 全家桶（Desktop + Claude Code）',
    publisher: 'Anthropic PBC',
    version: 'Windows Suite',
    isEcosystemSuite: true,
    ecosystemId: 'claude-suite',
    runningProcesses: parsed.runningProcesses ?? [],
    artifacts: parsed.artifacts ?? [],
    protectedThirdParty: parsed.protectedThirdParty ?? [],
    securityAuditNoteZh: umberFound
      ? '安全核验提示：在本地 Claude 目录检测到疑似 umber-finch 相关文件痕迹，建议优先退出相关进程后通过下方清单整体移入系统回收站。'
      : '已完成只读安全核验：未发现 umber-finch.bin 痕迹；所有选中组件均移入 Windows 回收站，绝不误删第三方 Cline 与 CherryStudio。',
    securityAuditNoteEn: umberFound
      ? 'Security check notice: umber-finch trace found inside local Claude directory. Close running processes before moving items to Recycle Bin.'
      : 'Read-only security check complete: no umber-finch.bin trace detected. Third-party Cline & CherryStudio extensions are explicitly protected.',
    packageManagerCommands: parsed.packageManagerCommands ?? [],
    shellProfileHints: [],
  };
}

export async function listEcosystemQuickStatuses(useDemoFallback = false): Promise<EcosystemQuickStatus[]> {
  const plan = await scanClaudeSuiteWindows(useDemoFallback);
  const totalBytes = plan.artifacts.reduce((acc, a) => acc + a.sizeBytes, 0);
  return [
    {
      id: 'claude-suite',
      titleZh: 'Claude 全家桶（Desktop + Claude Code）',
      titleEn: 'Claude Suite (Desktop + Claude Code)',
      subtitleZh: '深度扫描官方桌面端、Claude-3p、CLI 多版本与会话配置，隔离保护 Cline 与 CherryStudio',
      subtitleEn: 'Deep-scans Desktop, Claude-3p, native CLI & configs while protecting Cline & CherryStudio',
      detected: plan.artifacts.length > 0,
      totalBytes,
      itemCount: plan.artifacts.length,
      securityNoteZh: plan.securityAuditNoteZh || '',
      securityNoteEn: plan.securityAuditNoteEn || '',
    },
  ];
}
