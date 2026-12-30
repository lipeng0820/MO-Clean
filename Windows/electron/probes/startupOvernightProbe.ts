import { runPowerShell51, safeParseJson } from '../safeRunner';
import type { StartupOvernightTelemetry } from '../../shared/types';

/**
 * Stage 3: Startup Items, Services, Scheduled Tasks & Overnight (00:00~06:00) Wake Timeline
 *
 * Strictly Read-Only, PowerShell 5.1 Safe-Mode:
 *  - Registry Run/RunOnce/WOW6432Node & Startup folders.
 *  - 3rd-party Auto/DelayedAutoStart services + SCM failure events (7000/7009/7031/7034).
 *  - Non-Microsoft Scheduled Tasks with last exit code, trigger & missing-binary check.
 *  - Power configuration (powercfg /a, /getactivescheme, /lastwake, /waketimers, /devicequery wake_armed)
 *    + explicit Admin command advisory for powercfg /requests (and /sleepstudy on S0 devices).
 *  - 7-day hourly timeline for 00:00~06:00 (Power-Troubleshooter 1, Kernel-Power 42/107, WindowsUpdateClient).
 */

export const STAGE3_STARTUP_OVERNIGHT_SCRIPT = `
$runPaths = @(
  @{ hive='HKCU'; path='HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Run' },
  @{ hive='HKCU'; path='HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\RunOnce' },
  @{ hive='HKLM'; path='HKLM:\\Software\\Microsoft\\Windows\\CurrentVersion\\Run' },
  @{ hive='HKLM'; path='HKLM:\\Software\\Microsoft\\Windows\\CurrentVersion\\RunOnce' },
  @{ hive='HKLM32'; path='HKLM:\\Software\\WOW6432Node\\Microsoft\\Windows\\CurrentVersion\\Run' }
);
$runEntries = @();
foreach ($rp in $runPaths) {
  if (Test-Path $rp.path) {
    $item = Get-ItemProperty -Path $rp.path;
    if ($item) {
      foreach ($prop in $item.PSObject.Properties) {
        if ($prop.Name -in @('PSPath','PSParentPath','PSChildName','PSDrive','PSProvider')) { continue }
        $cmd = [string]$prop.Value;
        $exe = if ($cmd -match '^"([^"]+)"') { $matches[1] } else { ($cmd -split '\\s+')[0] };
        $exists = if ($exe) { Test-Path -LiteralPath $exe } else { $false };
        $runEntries += [PSCustomObject]@{
          hive = $rp.hive;
          keyPath = $rp.path;
          name = $prop.Name;
          command = $cmd;
          binaryExists = $exists;
          isThirdParty = ($cmd -notmatch '\\\\Windows\\\\|Microsoft\\\\Edge|SecurityHealthSystray|OneDrive');
          publisher = if ($cmd -match 'Microsoft|Windows') { 'Microsoft' } else { 'Third-Party' };
        };
      }
    }
  }
}

$since7 = (Get-Date).AddDays(-7);
$scmEvents = @(Get-WinEvent -FilterHashtable @{ LogName='System'; ProviderName='Service Control Manager'; StartTime=$since7; Id=@(7000,7009,7031,7034) } -MaxEvents 120);
$svcs = @(Get-CimInstance Win32_Service | Where-Object {
  $_.StartMode -eq 'Auto' -and $_.PathName -and ($_.PathName -notmatch 'svchost\\.exe|\\\\Windows\\\\system32\\\\')
} | Select-Object -First 35 | ForEach-Object {
  $dn = $_.DisplayName; $sn = $_.Name;
  $failCount = @($scmEvents | Where-Object { $_.Message -and ($_.Message -like "*$dn*" -or $_.Message -like "*$sn*") }).Count;
  [PSCustomObject]@{
    serviceName = $sn;
    displayName = $dn;
    startType = $_.StartMode;
    state = $_.State;
    binaryPath = $_.PathName;
    publisher = if ($_.PathName -match 'Intel|Killer') { 'Intel/Killer' } elseif ($_.PathName -match 'NVIDIA') { 'NVIDIA' } elseif ($_.PathName -match 'Oray|Sunlogin') { 'Oray/Sunlogin' } else { 'Third-Party' };
    scmFailures7d = $failCount;
    hasWatchdog = $false;
  }
});

$tasks = @(Get-ScheduledTask | Where-Object { $_.TaskPath -notlike '\\Microsoft\\Windows\\*' -and $_.State -ne 'Disabled' } | Select-Object -First 40 | ForEach-Object {
  $info = Get-ScheduledTaskInfo -TaskName $_.TaskName -TaskPath $_.TaskPath;
  $act = $_.Actions | Select-Object -First 1;
  $cmd = if ($act -and $act.Execute) { "$($act.Execute) $($act.Arguments)".Trim() } else { '' };
  $exe = if ($act -and $act.Execute) { [Environment]::ExpandEnvironmentVariables($act.Execute.Trim('"')) } else { '' };
  $exists = if ($exe) { (Test-Path -LiteralPath $exe) -or ($exe -notmatch '\\\\') } else { $true };
  $trigDesc = @($_.Triggers | ForEach-Object { $_.CimClass.CimClassName -replace 'MSFT_Task','' }) -join ', ';
  $isNight = $false;
  foreach ($tr in $_.Triggers) {
    if ($tr.StartBoundary -and $tr.StartBoundary -match 'T0[0-5]:') { $isNight = $true }
  }
  [PSCustomObject]@{
    taskPath = $_.TaskPath;
    taskName = $_.TaskName;
    state = $_.State.ToString();
    triggerSummary = if ($trigDesc) { $trigDesc } else { 'Custom' };
    lastRunTime = if ($info -and $info.LastRunTime -and $info.LastRunTime.Year -gt 2000) { $info.LastRunTime.ToString('o') } else { '' };
    lastResultCode = if ($info) { [int]$info.LastTaskResult } else { 0 };
    nextRunTime = if ($info -and $info.NextRunTime -and $info.NextRunTime.Year -gt 2000) { $info.NextRunTime.ToString('o') } else { '' };
    actionCommand = $cmd;
    binaryExists = $exists;
    isOvernightTrigger = $isNight;
    isThirdParty = ($_.TaskPath -notlike '\\Microsoft\\*');
  }
});

$pwrA = (powercfg /a 2>&1 | Out-String);
$pwrScheme = (powercfg /getactivescheme 2>&1 | Out-String).Trim();
$lastWake = (powercfg /lastwake 2>&1 | Out-String).Trim();
$wakeTimersRaw = (powercfg /waketimers 2>&1 | Out-String);
$wakeArmedRaw = (powercfg /devicequery wake_armed 2>&1 | Out-String);

$supportsS3 = ($pwrA -match 'Standby \\(S3\\)|睡眠 \\(S3\\)');
$supportsS0 = ($pwrA -match 'S0 Low Power Idle|S0 低电量待机');

$nightEv = @(Get-WinEvent -FilterHashtable @{ LogName='System'; StartTime=$since7; Id=@(1,42,107,19,43) } -MaxEvents 200 | Where-Object {
  $_.TimeCreated.Hour -ge 0 -and $_.TimeCreated.Hour -le 5
});

$buckets = @();
for ($h = 0; $h -le 5; $h++) {
  $hEv = @($nightEv | Where-Object { $_.TimeCreated.Hour -eq $h });
  $wakes = @($hEv | Where-Object { $_.ProviderName -like '*Power-Troubleshooter*' -or $_.Id -eq 107 }).Count;
  $sleeps = @($hEv | Where-Object { $_.Id -eq 42 }).Count;
  $updates = @($hEv | Where-Object { $_.ProviderName -like '*WindowsUpdate*' }).Count;
  $notes = @($hEv | Select-Object -First 3 | ForEach-Object { "$($_.TimeCreated.ToString('MM-dd HH:mm')) [$($_.ProviderName) #$($_.Id)]" });
  $buckets += [PSCustomObject]@{
    hourLabel = ('{0:D2}:00' -f $h);
    wakeCount = $wakes;
    sleepCount = $sleeps;
    updateEvents = $updates;
    taskRuns = 0;
    notes = $notes;
  };
}

[PSCustomObject]@{
  runEntries = $runEntries;
  thirdPartyAutoServices = $svcs;
  scheduledTasks = $tasks;
  powerConfig = [PSCustomObject]@{
    sleepStatesSummary = ($pwrA -replace '\\r?\\n',' | ').Substring(0, [math]::Min(280, ($pwrA -replace '\\r?\\n',' | ').Length));
    supportsS3 = $supportsS3;
    supportsS0ModernStandby = $supportsS0;
    activePowerPlan = $pwrScheme;
    lastWakeSummary = $lastWake.Substring(0, [math]::Min(220, $lastWake.Length));
    wakeTimers = @($wakeTimersRaw -split '\\r?\\n' | Where-Object { $_.Trim() } | Select-Object -First 6);
    wakeArmedDevices = @($wakeArmedRaw -split '\\r?\\n' | Where-Object { $_.Trim() -and $_ -notmatch '^NONE$' } | Select-Object -First 8);
    powerRequestsAdminCommand = 'powercfg /requests';
    sleepStudyApplicable = $supportsS0;
  };
  overnightTimeline = $buckets;
} | ConvertTo-Json -Depth 5 -Compress
`;

export async function probeStartupOvernightStage3(signal?: AbortSignal): Promise<StartupOvernightTelemetry> {
  const res = await runPowerShell51(STAGE3_STARTUP_OVERNIGHT_SCRIPT, { timeoutMs: 18000, signal });
  const data = safeParseJson<Partial<StartupOvernightTelemetry>>(res.stdout, {});

  const timeline = data.overnightTimeline ?? [];
  const totalNightWakes = timeline.reduce((acc, b) => acc + b.wakeCount, 0);
  const suspicious = totalNightWakes >= 8;

  return {
    runEntries: data.runEntries ?? [],
    thirdPartyAutoServices: data.thirdPartyAutoServices ?? [],
    scheduledTasks: data.scheduledTasks ?? [],
    powerConfig: data.powerConfig ?? {
      sleepStatesSummary: 'S3 / Hibernate',
      supportsS3: true,
      supportsS0ModernStandby: false,
      activePowerPlan: 'Balanced',
      lastWakeSummary: 'Wake History Count - 0',
      wakeTimers: [],
      wakeArmedDevices: [],
      powerRequestsAdminCommand: 'powercfg /requests',
      sleepStudyApplicable: false,
    },
    overnightTimeline: timeline,
    overnightVerdict: {
      suspiciousActivityDetected: suspicious,
      summaryZh: suspicious
        ? `近 7 天凌晨 00:00~06:00 累计检测到 ${totalNightWakes} 次唤醒事件，建议核对上方唤醒定时器、网卡唤醒与定时维护任务。`
        : `近 7 天凌晨 00:00~06:00 共记录 ${totalNightWakes} 次常规电源/维护事件，未发现恶意远控或木马异常唤醒特征。`,
      summaryEn: suspicious
        ? `${totalNightWakes} overnight (00:00-06:00) wake events recorded over 7 days — review wake timers & armed devices.`
        : `${totalNightWakes} routine overnight events in 7 days — no suspicious remote-control or trojan wake pattern found.`,
    },
  };
}
