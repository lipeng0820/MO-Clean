import os from 'node:os';
import { runPowerShell51, safeParseJson } from '../safeRunner';
import type { BaselineTelemetry, PermissionBoundaryInfo, SystemEventRecord } from '../../shared/types';

/**
 * Stage 1: System Load Baseline, Space Truth & Crash Screening (Strictly Read-Only, PS 5.1 Safe-Mode)
 *
 * Collects:
 *  - Windows 11 version/Build, LastBootUpTime, CPU queue length, Committed vs Commit Limit,
 *    pagefile/hiberfil/swapfile, hard page faults, Top 20 CPU/PrivateMemory/Handles/WriteTransfer processes.
 *  - Get-Volume across all partitions (C:, D:, ...) + NTFS hidden reclaimable space ($Recycle.Bin,
 *    SoftwareDistribution\Download, DeliveryOptimization, timed WinSxS).
 *  - VSS shadow copies permission-aware probe (explicitly distinguishes real files vs system protection;
 *    never silently elevates UAC).
 *  - Crash dump inventory (Minidump, MEMORY.DMP, LiveKernelReports, CrashDumps, WER) + bounded 30-day
 *    Event Log screening (Kernel-Power 41, BugCheck 1001, EventLog 6008, Display/nvlddmkm 4101,
 *    Resource-Exhaustion-Detector 2004, App Error 1000, App Hang 1002).
 */

export const STAGE1_PERMISSION_SCRIPT = `
$id = [Security.Principal.WindowsIdentity]::GetCurrent();
$pr = New-Object Security.Principal.WindowsPrincipal($id);
$isAdmin = $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator);
[PSCustomObject]@{
  isElevated = $isAdmin;
  psVersion = $PSVersionTable.PSVersion.ToString();
  userName = $env:USERNAME;
  hostName = $env:COMPUTERNAME;
} | ConvertTo-Json -Compress
`;

export const STAGE1_BASELINE_SCRIPT = `
$os = Get-CimInstance Win32_OperatingSystem;
$cs = Get-CimInstance Win32_ComputerSystem;
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1;
$perfMem = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory;
$perfSys = Get-CimInstance Win32_PerfFormattedData_PerfOS_System;
$perfCpu = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'";

$vols = @(Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' } | ForEach-Object {
  $total = [int64]$_.Size;
  $free = [int64]$_.SizeRemaining;
  $usedPct = if ($total -gt 0) { [math]::Round((($total - $free) / $total) * 100, 1) } else { 0 };
  [PSCustomObject]@{
    driveLetter = "$($_.DriveLetter):";
    label = if ($_.FileSystemLabel) { $_.FileSystemLabel } else { 'Local Disk' };
    fileSystem = $_.FileSystem;
    totalBytes = $total;
    freeBytes = $free;
    usedPct = $usedPct;
  }
});

function Get-FileLenSafe([string]$p) {
  if (Test-Path -LiteralPath $p) {
    $it = Get-Item -LiteralPath $p -Force;
    if ($it) { return [int64]$it.Length }
  }
  return [int64]0;
}

function Get-DirSizeBounded([string]$p, [int]$maxMs = 2500) {
  $sw = [System.Diagnostics.Stopwatch]::StartNew();
  $sum = [int64]0; $count = 0; $timedOut = $false;
  if (-not (Test-Path -LiteralPath $p)) {
    return [PSCustomObject]@{ bytes = 0; count = 0; timedOut = $false };
  }
  $stack = New-Object System.Collections.Generic.Stack[string];
  $stack.Push($p);
  while ($stack.Count -gt 0) {
    if ($sw.ElapsedMilliseconds -ge $maxMs) { $timedOut = $true; break }
    $cur = $stack.Pop();
    try {
      foreach ($f in [System.IO.Directory]::EnumerateFiles($cur)) {
        if ($sw.ElapsedMilliseconds -ge $maxMs) { $timedOut = $true; break }
        try {
          $fi = New-Object System.IO.FileInfo($f);
          $sum += $fi.Length;
          $count++;
        } catch {}
      }
      if ($timedOut) { break }
      foreach ($d in [System.IO.Directory]::EnumerateDirectories($cur)) {
        try {
          $di = New-Object System.IO.DirectoryInfo($d);
          if (($di.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
            $stack.Push($d);
          }
        } catch {}
      }
    } catch {}
  }
  return [PSCustomObject]@{ bytes = $sum; count = $count; timedOut = $timedOut };
}

$swDist = Get-DirSizeBounded 'C:\\Windows\\SoftwareDistribution\\Download' 2200;
$delOpt = Get-DirSizeBounded 'C:\\Windows\\ServiceProfiles\\NetworkService\\AppData\\Local\\Microsoft\\Windows\\DeliveryOptimization\\Cache' 2000;
$winSxs = Get-DirSizeBounded 'C:\\Windows\\WinSxS' 2500;
$recycle = Get-DirSizeBounded 'C:\\$Recycle.Bin' 1800;

$minidump = Get-DirSizeBounded 'C:\\Windows\\Minidump' 1500;
$liveKern = Get-DirSizeBounded 'C:\\Windows\\LiveKernelReports' 1500;
$crashDmp = Get-DirSizeBounded (Join-Path $env:LOCALAPPDATA 'CrashDumps') 1500;
$werArch = Get-DirSizeBounded 'C:\\ProgramData\\Microsoft\\Windows\\WER\\ReportArchive' 1800;
$werQueue = Get-DirSizeBounded 'C:\\ProgramData\\Microsoft\\Windows\\WER\\ReportQueue' 1500;

$procs = @(Get-CimInstance Win32_Process | Sort-Object WorkingSetSize -Descending | Select-Object -First 20 | ForEach-Object {
  [PSCustomObject]@{
    pid = [int]$_.ProcessId;
    name = $_.Name;
    cpuPct = 0;
    workingSetBytes = [int64]$_.WorkingSetSize;
    privateBytes = [int64]$_.PrivatePageCount;
    handleCount = [int]$_.HandleCount;
    writeTransferBytes = [int64]$_.WriteTransferCount;
    commandLine = if ($_.CommandLine) { $_.CommandLine.Substring(0, [math]::Min(240, $_.CommandLine.Length)) } else { '' };
  }
});

$since30 = (Get-Date).AddDays(-30);
$sysCrash = @(Get-WinEvent -FilterHashtable @{ LogName='System'; StartTime=$since30; Id=@(41,1001,6008,4101,2004) } -MaxEvents 40 | ForEach-Object {
  [PSCustomObject]@{
    providerName = $_.ProviderName;
    eventId = $_.Id;
    level = if ($_.LevelDisplayName) { $_.LevelDisplayName } else { 'Error' };
    timeCreated = $_.TimeCreated.ToString('o');
    channel = 'System';
    message = if ($_.Message) { ($_.Message -replace '\\s+',' ').Substring(0, [math]::Min(260, ($_.Message -replace '\\s+',' ').Length)) } else { '' };
  }
});
$appCrash = @(Get-WinEvent -FilterHashtable @{ LogName='Application'; StartTime=$since30; Id=@(1000,1002) } -MaxEvents 20 | ForEach-Object {
  [PSCustomObject]@{
    providerName = $_.ProviderName;
    eventId = $_.Id;
    level = if ($_.LevelDisplayName) { $_.LevelDisplayName } else { 'Error' };
    timeCreated = $_.TimeCreated.ToString('o');
    channel = 'Application';
    message = if ($_.Message) { ($_.Message -replace '\\s+',' ').Substring(0, [math]::Min(260, ($_.Message -replace '\\s+',' ').Length)) } else { '' };
  }
});

$boot = $os.LastBootUpTime;
$uptimeH = [math]::Round(((Get-Date) - $boot).TotalHours, 1);
$committed = [int64]$perfMem.CommittedBytes;
$commitLimit = [int64]$perfMem.CommitLimit;
$commitPct = if ($commitLimit -gt 0) { [math]::Round(($committed / $commitLimit) * 100, 1) } else { 0 };

[PSCustomObject]@{
  osName = $os.Caption;
  osBuild = "$($os.Version) (Build $($os.BuildNumber))";
  architecture = $os.OSArchitecture;
  computerModel = "$($cs.Manufacturer) $($cs.Model)".Trim();
  cpuName = $cpu.Name.Trim();
  cpuCores = [int]$cpu.NumberOfCores;
  cpuThreads = [int]$cpu.NumberOfLogicalProcessors;
  ramTotalBytes = [int64]$cs.TotalPhysicalMemory;
  ramAvailableBytes = [int64]$perfMem.AvailableBytes;
  committedBytes = $committed;
  commitLimitBytes = $commitLimit;
  commitRatioPct = $commitPct;
  cpuUsagePct = [int]$perfCpu.PercentProcessorTime;
  processorQueueLength = [int]$perfSys.ProcessorQueueLength;
  hardPageFaultsPerSec = [int]$perfMem.PagesInputPersec;
  lastBootTime = $boot.ToString('o');
  uptimeHours = $uptimeH;
  volumes = $vols;
  ntfsHidden = [PSCustomObject]@{
    hiberfilBytes = Get-FileLenSafe 'C:\\hiberfil.sys';
    pagefileBytes = Get-FileLenSafe 'C:\\pagefile.sys';
    swapfileBytes = Get-FileLenSafe 'C:\\swapfile.sys';
    recycleBinBytes = [int64]$recycle.bytes;
    softwareDistributionBytes = [int64]$swDist.bytes;
    deliveryOptimizationBytes = [int64]$delOpt.bytes;
    winSxSBytes = [int64]$winSxs.bytes;
    winSxSTimedOut = [bool]$winSxs.timedOut;
  };
  crashInventory = [PSCustomObject]@{
    minidumpCount = [int]$minidump.count;
    minidumpBytes = [int64]$minidump.bytes;
    memoryDmpBytes = Get-FileLenSafe 'C:\\Windows\\MEMORY.DMP';
    liveKernelReportsCount = [int]$liveKern.count;
    liveKernelReportsBytes = [int64]$liveKern.bytes;
    crashDumpsCount = [int]$crashDmp.count;
    crashDumpsBytes = [int64]$crashDmp.bytes;
    werCount = [int]($werArch.count + $werQueue.count);
    werBytes = [int64]($werArch.bytes + $werQueue.bytes);
    recentCrashEvents = @($sysCrash + $appCrash | Select-Object -First 45);
  };
  topProcesses = $procs;
} | ConvertTo-Json -Depth 5 -Compress
`;

export const STAGE1_VSS_ADMIN_CHECK_SCRIPT = `
$out = vssadmin list shadowstorage 2>&1 | Out-String;
$shadows = vssadmin list shadows 2>&1 | Out-String;
[PSCustomObject]@{
  shadowStorageRaw = $out;
  shadowCount = ([regex]::Matches($shadows, 'Shadow Copy ID:')).Count;
} | ConvertTo-Json -Compress
`;

export async function probePermissionBoundary(): Promise<PermissionBoundaryInfo> {
  const standardCaps = [
    '系统负载基线、NTFS 分区余量与进程 Top 20（CPU/内存/句柄/累计写盘）',
    'Windows 事件日志体积、高频刷屏源抽样与 4~5 秒实时性能计数器采样',
    'HKCU/HKLM 启动项、第三方自动服务、计划任务与凌晨 00:00~06:00 时间线',
    '物理磁盘状态、笔记本电池、显卡/热节流、第三方驱动与网络跃点/TUN 审计',
    '5 大专项僵尸垃圾限时安全扫描与五道跨盘防误删预检',
    'Space Lens 本地磁盘扫描、回收站可逆删除与 Claude 全家桶五层深度卸载',
  ];
  const adminCaps = [
    '卷影副本（VSS）与系统还原点精确占位（vssadmin list shadowstorage / shadows）',
    '系统防休眠唤醒锁实时列表（powercfg /requests）与历史每日应用 I/O（powercfg /srumutil）',
    'Intel RST RAID 模式下透传 NVMe 原始 SMART 与部分受保护内核事件通道',
    '管理员级系统干预（禁用系统服务/计划任务、调节网卡跃点数、DISM 组件清理、ReTrim）',
  ];
  const adminReadOnlyCommands = [
    {
      labelZh: '查询卷影副本（VSS）真实占位',
      labelEn: 'Inspect VSS Shadow Storage & Snapshots',
      command: 'vssadmin list shadowstorage; vssadmin list shadows; Get-ComputerRestorePoint',
    },
    {
      labelZh: '排查防休眠唤醒锁（音频/远控/代理）',
      labelEn: 'Check Active Sleep-Prevention Requests',
      command: 'powercfg /requests',
    },
    {
      labelZh: '导出历史级每日应用写盘统计（SRUM）',
      labelEn: 'Export Historical Per-App I/O Telemetry (SRUM)',
      command: 'powercfg /srumutil /output "$PWD\\srum_report.xml" /xml',
    },
  ];

  if (process.platform !== 'win32') {
    return {
      isElevated: false,
      platform: process.platform,
      executionMode: 'preview-demo',
      powerShellVersion: '5.1.26100.2161 (Preview)',
      userName: os.userInfo().username || 'User',
      hostName: os.hostname() || 'WIN11-PREVIEW',
      standardCapabilities: standardCaps,
      adminOptionalCapabilities: adminCaps,
      adminReadOnlyCommands,
    };
  }

  const res = await runPowerShell51(STAGE1_PERMISSION_SCRIPT, { timeoutMs: 4000 });
  const parsed = safeParseJson<{ isElevated?: boolean; psVersion?: string; userName?: string; hostName?: string }>(
    res.stdout,
    {}
  );

  return {
    isElevated: Boolean(parsed.isElevated),
    platform: process.platform,
    executionMode: 'live-win32',
    powerShellVersion: parsed.psVersion || '5.1',
    userName: parsed.userName || os.userInfo().username || 'User',
    hostName: parsed.hostName || os.hostname() || 'Windows11',
    standardCapabilities: standardCaps,
    adminOptionalCapabilities: adminCaps,
    adminReadOnlyCommands,
  };
}

export async function probeBaselineStage1(
  permission: PermissionBoundaryInfo,
  signal?: AbortSignal
): Promise<BaselineTelemetry> {
  const res = await runPowerShell51(STAGE1_BASELINE_SCRIPT, { timeoutMs: 18000, signal });
  const data = safeParseJson<Partial<BaselineTelemetry>>(res.stdout, {});

  let vssInfo: BaselineTelemetry['vssInfo'] = {
    permissionRequired: !permission.isElevated,
    shadowCount: null,
    allocatedBytes: null,
    maxBytes: null,
    restorePointCount: null,
    noteZh: '当前为普通用户权限，遵循安全铁律不静默弹窗提权。如需精确核验卷影副本（VSS）与系统还原点占位，请在管理员 PowerShell 中运行下方只读命令。',
    noteEn: 'Running as standard user (silent UAC prohibited). Run the read-only Admin PowerShell commands below to inspect exact VSS shadow storage.',
    adminCommands: [
      'vssadmin list shadowstorage',
      'vssadmin list shadows',
      'Get-ComputerRestorePoint',
    ],
  };

  if (permission.isElevated) {
    const vssRes = await runPowerShell51(STAGE1_VSS_ADMIN_CHECK_SCRIPT, { timeoutMs: 6000, signal });
    const vssParsed = safeParseJson<{ shadowStorageRaw?: string; shadowCount?: number }>(vssRes.stdout, {});
    const raw = vssParsed.shadowStorageRaw || '';
    const allocMatch = raw.match(/Allocated Shadow Copy Storage space:\s*([\d.]+)\s*(GB|MB|KB|TB)/i);
    const maxMatch = raw.match(/Maximum Shadow Copy Storage space:\s*([\d.]+)\s*(GB|MB|KB|TB)/i);
    const toBytes = (m: RegExpMatchArray | null): number | null => {
      if (!m) return null;
      const val = parseFloat(m[1]);
      const u = m[2].toUpperCase();
      if (u === 'TB') return Math.round(val * 1e12);
      if (u === 'GB') return Math.round(val * 1e9);
      if (u === 'MB') return Math.round(val * 1e6);
      return Math.round(val * 1e3);
    };
    vssInfo = {
      permissionRequired: false,
      shadowCount: vssParsed.shadowCount ?? 0,
      allocatedBytes: toBytes(allocMatch),
      maxBytes: toBytes(maxMatch),
      restorePointCount: vssParsed.shadowCount ?? 0,
      noteZh: '已在管理员上下文只读读取卷影副本存储配额。',
      noteEn: 'Read VSS shadow storage quotas in elevated context.',
      adminCommands: ['vssadmin list shadowstorage', 'vssadmin list shadows'],
    };
  }

  return {
    osName: data.osName || 'Windows 11',
    osBuild: data.osBuild || 'Unknown',
    architecture: data.architecture || '64-bit',
    computerModel: data.computerModel || 'Windows PC',
    cpuName: data.cpuName || 'Unknown CPU',
    cpuCores: data.cpuCores ?? os.cpus().length,
    cpuThreads: data.cpuThreads ?? os.cpus().length,
    ramTotalBytes: data.ramTotalBytes ?? os.totalmem(),
    ramAvailableBytes: data.ramAvailableBytes ?? os.freemem(),
    committedBytes: data.committedBytes ?? 0,
    commitLimitBytes: data.commitLimitBytes ?? os.totalmem(),
    commitRatioPct: data.commitRatioPct ?? 0,
    cpuUsagePct: data.cpuUsagePct ?? 0,
    processorQueueLength: data.processorQueueLength ?? 0,
    hardPageFaultsPerSec: data.hardPageFaultsPerSec ?? 0,
    lastBootTime: data.lastBootTime || new Date().toISOString(),
    uptimeHours: data.uptimeHours ?? 0,
    volumes: data.volumes ?? [],
    ntfsHidden: data.ntfsHidden ?? {
      hiberfilBytes: 0,
      pagefileBytes: 0,
      swapfileBytes: 0,
      recycleBinBytes: 0,
      softwareDistributionBytes: 0,
      deliveryOptimizationBytes: 0,
      winSxSBytes: 0,
      winSxSTimedOut: false,
    },
    vssInfo,
    crashInventory: {
      minidumpCount: data.crashInventory?.minidumpCount ?? 0,
      minidumpBytes: data.crashInventory?.minidumpBytes ?? 0,
      memoryDmpBytes: data.crashInventory?.memoryDmpBytes ?? 0,
      liveKernelReportsCount: data.crashInventory?.liveKernelReportsCount ?? 0,
      liveKernelReportsBytes: data.crashInventory?.liveKernelReportsBytes ?? 0,
      crashDumpsCount: data.crashInventory?.crashDumpsCount ?? 0,
      crashDumpsBytes: data.crashInventory?.crashDumpsBytes ?? 0,
      werCount: data.crashInventory?.werCount ?? 0,
      werBytes: data.crashInventory?.werBytes ?? 0,
      recentCrashEvents: (data.crashInventory?.recentCrashEvents ?? []) as SystemEventRecord[],
    },
    topProcesses: data.topProcesses ?? [],
  };
}
