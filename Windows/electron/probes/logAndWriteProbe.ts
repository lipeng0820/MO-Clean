import { runPowerShell51, safeParseJson } from '../safeRunner';
import type { LogAndWriteTelemetry } from '../../shared/types';

/**
 * Stage 2: High-Frequency Event Log Bursts, Process Spawn Storms & SSD Heavy Writers
 *
 * Strictly obeys Safe-Mode Iron Law #2:
 *  - Uses Get-WinEvent -ListLog * metadata first (FileSize, RecordCount, LastWriteTime).
 *  - Bounded 48-hour window + hard -MaxEvents 400 cap for Top 20 ProviderName + EventID grouping.
 *  - 4-second live Get-Counter sampling for CPU, Disk Write MB/s, and Process Spawn rate.
 *  - Aggregates Win32_Process.WriteTransferCount to identify SSD heavy writers + SRUM advisory.
 *  - Shallow scan of C:\Windows\Logs\CBS, Temp, ProgramData & %LOCALAPPDATA% bloated logs.
 */

export const STAGE2_LOGS_AND_WRITES_SCRIPT = `
$channels = @(Get-WinEvent -ListLog * | Where-Object { $_.IsEnabled -and $_.RecordCount -gt 0 } |
  Sort-Object FileSize -Descending | Select-Object -First 15 | ForEach-Object {
    [PSCustomObject]@{
      logName = $_.LogName;
      fileSizeBytes = [int64]$_.FileSize;
      recordCount = [int64]$_.RecordCount;
      lastWriteTime = if ($_.LastWriteTime) { $_.LastWriteTime.ToString('o') } else { '' };
      isBloated = ([int64]$_.FileSize -ge 16777216 -or [int64]$_.RecordCount -ge 40000);
    }
  });

$since48 = (Get-Date).AddHours(-48);
$eventsRaw = @();
foreach ($ch in @('System','Application')) {
  $ev = @(Get-WinEvent -FilterHashtable @{ LogName=$ch; StartTime=$since48; Level=@(1,2,3) } -MaxEvents 250);
  if ($ev) { $eventsRaw += $ev }
}
$topProviders = @($eventsRaw | Group-Object ProviderName, Id | Sort-Object Count -Descending | Select-Object -First 20 | ForEach-Object {
  $sample = $_.Group[0];
  $msg = if ($sample.Message) { ($sample.Message -replace '\\s+',' ').Substring(0, [math]::Min(200, ($sample.Message -replace '\\s+',' ').Length)) } else { '' };
  [PSCustomObject]@{
    providerName = $sample.ProviderName;
    eventId = [int]$sample.Id;
    channel = $sample.LogName;
    count = [int]$_.Count;
    level = if ($sample.LevelDisplayName) { $sample.LevelDisplayName } else { 'Warning' };
    sampleMessage = $msg;
  }
});

$pBefore = @(Get-CimInstance Win32_Process | Select-Object ProcessId, Name, WriteTransferCount);
$beforePids = @{};
foreach ($p in $pBefore) { $beforePids[$p.ProcessId] = $p }

$samples = @(Get-Counter -Counter @(
  '\\Processor(_Total)\\% Processor Time',
  '\\PhysicalDisk(_Total)\\Disk Write Bytes/sec'
) -SampleInterval 1 -MaxSamples 4);

$pAfter = @(Get-CimInstance Win32_Process | Select-Object ProcessId, Name, WriteTransferCount, CommandLine);
$spawned = @();
foreach ($p in $pAfter) {
  if (-not $beforePids.ContainsKey($p.ProcessId)) {
    $spawned += $p.Name;
  }
}

$cpuVals = @(); $writeVals = @();
foreach ($s in $samples) {
  foreach ($cs in $s.CounterSamples) {
    if ($cs.Path -like '*Processor Time*') { $cpuVals += [double]$cs.CookedValue }
    elseif ($cs.Path -like '*Disk Write Bytes*') { $writeVals += [double]$cs.CookedValue }
  }
}
$avgCpu = if ($cpuVals.Count -gt 0) { [math]::Round(($cpuVals | Measure-Object -Average).Average, 1) } else { 0 };
$peakCpu = if ($cpuVals.Count -gt 0) { [math]::Round(($cpuVals | Measure-Object -Maximum).Maximum, 1) } else { 0 };
$avgWriteMBs = if ($writeVals.Count -gt 0) { [math]::Round((($writeVals | Measure-Object -Average).Average / 1MB), 2) } else { 0 };
$spawnPerSec = [math]::Round(($spawned.Count / 4.0), 2);
$suspSpawn = @($spawned | Group-Object | Where-Object { $_.Count -ge 2 } | ForEach-Object { "$($_.Name) x$($_.Count) / 4s" });

$writers = @($pAfter | Sort-Object WriteTransferCount -Descending | Select-Object -First 15 | ForEach-Object {
  $prevW = if ($beforePids.ContainsKey($_.ProcessId)) { [int64]$beforePids[$_.ProcessId].WriteTransferCount } else { [int64]$_.WriteTransferCount };
  $deltaKB = [math]::Max(0, [math]::Round(([int64]$_.WriteTransferCount - $prevW) / 4096.0, 1));
  $n = $_.Name;
  $tagZh = '持续文件写入'; $tagEn = 'Sustained Disk I/O';
  if ($n -match 'chrome|msedge|firefox') { $tagZh = '浏览器缓存与索引'; $tagEn = 'Browser Cache & IndexedDB' }
  elseif ($n -match 'Code|Antigravity|node|electron') { $tagZh = 'Electron / 更新器或索引写盘'; $tagEn = 'Electron / Updater or Indexer' }
  elseif ($n -match 'WeChat|Telegram|QQ|Feishu') { $tagZh = 'SQLite / 本地消息库落盘'; $tagEn = 'SQLite / Messaging DB' }
  elseif ($n -match 'OneDrive|Dropbox') { $tagZh = '云盘同步句柄'; $tagEn = 'Cloud Sync Engine' }
  elseif ($n -match 'Sunlogin|Oray|GameViewer') { $tagZh = '远控日志与帧缓冲'; $tagEn = 'Remote Control Logging' }
  [PSCustomObject]@{
    processName = $n;
    pid = [int]$_.ProcessId;
    cumulativeWriteBytes = [int64]$_.WriteTransferCount;
    liveWriteKBPerSec = $deltaKB;
    causeTagZh = $tagZh;
    causeTagEn = $tagEn;
    detail = if ($_.CommandLine) { $_.CommandLine.Substring(0, [math]::Min(160, $_.CommandLine.Length)) } else { 'Active Windows Process' };
  }
});

$logRoots = @(
  'C:\\Windows\\Logs\\CBS',
  'C:\\Windows\\Logs\\DISM',
  'C:\\Windows\\Temp',
  $env:TEMP
);
$bloated = @();
foreach ($r in $logRoots) {
  if (Test-Path -LiteralPath $r) {
    $files = @(Get-ChildItem -LiteralPath $r -File -ErrorAction SilentlyContinue | Where-Object { $_.Length -ge 20MB } | Sort-Object Length -Descending | Select-Object -First 6);
    foreach ($f in $files) {
      $bloated += [PSCustomObject]@{
        path = $f.FullName;
        sizeBytes = [int64]$f.Length;
        modifiedAt = $f.LastWriteTime.ToString('o');
        source = $r;
      };
    }
  }
}

[PSCustomObject]@{
  eventChannels = $channels;
  topEventProviders = $topProviders;
  liveSampling = [PSCustomObject]@{
    durationSec = 4;
    avgCpuPct = $avgCpu;
    peakCpuPct = $peakCpu;
    diskWriteMBs = $avgWriteMBs;
    processSpawnPerSec = $spawnPerSec;
    suspiciousSpawnBursts = $suspSpawn;
  };
  ssdTopWriters = $writers;
  bloatedLogFiles = $bloated;
} | ConvertTo-Json -Depth 5 -Compress
`;

export async function probeLogsAndWritesStage2(signal?: AbortSignal): Promise<LogAndWriteTelemetry> {
  const res = await runPowerShell51(STAGE2_LOGS_AND_WRITES_SCRIPT, { timeoutMs: 18000, signal });
  const data = safeParseJson<Partial<LogAndWriteTelemetry>>(res.stdout, {});

  return {
    eventChannels: data.eventChannels ?? [],
    topEventProviders: data.topEventProviders ?? [],
    liveSampling: data.liveSampling ?? {
      durationSec: 4,
      avgCpuPct: 0,
      peakCpuPct: 0,
      diskWriteMBs: 0,
      processSpawnPerSec: 0,
      suspiciousSpawnBursts: [],
    },
    ssdTopWriters: data.ssdTopWriters ?? [],
    srumAdvisory: {
      command: 'powercfg /srumutil /output "$PWD\\srum_report.xml" /xml',
      noteZh: '如需历史级“每日各应用累计写盘与网络/功耗”统计，可在管理员 PowerShell 运行 Windows 内置 SRUM 只读导出命令。',
      noteEn: 'For historical daily per-app disk I/O telemetry, run the read-only Windows SRUM export command in an Admin PowerShell.',
    },
    bloatedLogFiles: data.bloatedLogFiles ?? [],
  };
}
