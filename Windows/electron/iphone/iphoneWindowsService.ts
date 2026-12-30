import { runPowerShell51, safeParseJson } from '../safeRunner';
import type { IPhoneWindowsSnapshot } from '../../shared/types';

/**
 * Windows iPhone Care Service (Windows Adaptation of macOS IPhoneCare module)
 *
 * - Read-only checks Apple Mobile Device Support service, optional libimobiledevice CLI (`ideviceinfo`),
 *   and scans local Windows iOS backup directories (%APPDATA%\Apple Computer\MobileSync\Backup and
 *   %USERPROFILE%\Apple\MobileSync\Backup) so Windows users can reclaim tens of GBs safely via Recycle Bin.
 */

export const WINDOWS_IPHONE_SCAN_SCRIPT = `
$amd = Get-Service -Name 'Apple Mobile Device Service' -ErrorAction SilentlyContinue;
$idevice = Get-Command ideviceinfo.exe -ErrorAction SilentlyContinue;

$backupDirs = @(
  (Join-Path $env:APPDATA 'Apple Computer\\MobileSync\\Backup'),
  (Join-Path $env:USERPROFILE 'Apple\\MobileSync\\Backup')
);
$backups = @();
foreach ($root in $backupDirs) {
  if (Test-Path -LiteralPath $root) {
    $subs = @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | Select-Object -First 8);
    foreach ($s in $subs) {
      $sw = [System.Diagnostics.Stopwatch]::StartNew();
      $sum = [int64]0;
      $stack = New-Object System.Collections.Generic.Stack[string];
      $stack.Push($s.FullName);
      while ($stack.Count -gt 0 -and $sw.ElapsedMilliseconds -lt 2000) {
        $cur = $stack.Pop();
        try {
          foreach ($f in [System.IO.Directory]::EnumerateFiles($cur)) {
            if ($sw.ElapsedMilliseconds -ge 2000) { break }
            try { $sum += (New-Object System.IO.FileInfo($f)).Length } catch {}
          }
          foreach ($d in [System.IO.Directory]::EnumerateDirectories($cur)) { $stack.Push($d) }
        } catch {}
      }
      $backups += [PSCustomObject]@{
        id = $s.Name;
        path = $s.FullName;
        deviceName = "iOS Backup ($($s.Name.Substring(0, [math]::Min(8, $s.Name.Length)))…)";
        sizeBytes = $sum;
        modifiedAt = $s.LastWriteTime.ToString('o');
      };
    }
  }
}

$connected = $false; $devName = $null; $prodType = $null; $iosVer = $null;
if ($idevice) {
  $infoOut = (& $idevice.Source 2>$null | Out-String);
  if ($LASTEXITCODE -eq 0 -and $infoOut) {
    $connected = $true;
    if ($infoOut -match 'DeviceName:\s*(.+)') { $devName = $matches[1].Trim() }
    if ($infoOut -match 'ProductType:\s*(.+)') { $prodType = $matches[1].Trim() }
    if ($infoOut -match 'ProductVersion:\s*(.+)') { $iosVer = $matches[1].Trim() }
  }
}

[PSCustomObject]@{
  appleDriverInstalled = ($amd -ne $null);
  libimobiledeviceAvailable = ($idevice -ne $null);
  deviceConnected = $connected;
  deviceName = $devName;
  productType = $prodType;
  iosVersion = $iosVer;
  localWindowsBackups = $backups;
} | ConvertTo-Json -Depth 4 -Compress
`;

export async function scanIPhoneWindows(useDemoFallback = false): Promise<IPhoneWindowsSnapshot> {
  const guidedStepsZh = [
    '微信 / 飞书 / Telegram：在手机端 App「设置 → 通用 → 存储空间」清理缓存（绝不影响文字聊天记录）。',
    '照片库「最近删除」与重复连拍：在 iOS 照片 App 清空最近删除相簿，可即时释放系统未回收空间。',
    'Safari 网站数据与离线阅读列表：设置 → App → Safari → 清除历史记录与网站数据。',
    'Windows 本机旧 iOS 整机备份：若已迁移新机或开启 iCloud 备份，可在上方列表将 C: 盘历史 MobileSync 备份安全移入回收站。',
  ];
  const guidedStepsEn = [
    'WeChat / Feishu / Telegram: clear in-app cache inside iOS app storage settings (preserves chat history).',
    'Photos "Recently Deleted": empty the album on iPhone to reclaim pending APFS space immediately.',
    'Safari Website Data: Settings -> Apps -> Safari -> Clear History and Website Data.',
    'Local Windows iOS Backups: safely move obsolete MobileSync folders from C: drive to Recycle Bin above.',
  ];

  if (process.platform !== 'win32' && useDemoFallback) {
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
      guidedStepsZh,
      guidedStepsEn,
      debugLogs: [
        '[iPhoneCare-Win] Apple Mobile Device Service: Running',
        '[iPhoneCare-Win] ideviceinfo: Ready (USB read-only telemetry)',
        '[iPhoneCare-Win] Scanned %USERPROFILE%\\Apple\\MobileSync\\Backup -> 1 backup (24.8 GB)',
      ],
    };
  }

  const res = await runPowerShell51(WINDOWS_IPHONE_SCAN_SCRIPT, { timeoutMs: 12000 });
  const parsed = safeParseJson<Partial<IPhoneWindowsSnapshot>>(res.stdout, {});

  return {
    appleDriverInstalled: Boolean(parsed.appleDriverInstalled),
    libimobiledeviceAvailable: Boolean(parsed.libimobiledeviceAvailable),
    deviceConnected: Boolean(parsed.deviceConnected),
    deviceName: parsed.deviceName ?? null,
    productType: parsed.productType ?? null,
    iosVersion: parsed.iosVersion ?? null,
    batteryHealthPct: null,
    batteryCycles: null,
    storageTotalBytes: 0,
    storageFreeBytes: 0,
    localWindowsBackups: parsed.localWindowsBackups ?? [],
    guidedStepsZh,
    guidedStepsEn,
    debugLogs: [
      `[iPhoneCare-Win] Apple Mobile Device Service: ${parsed.appleDriverInstalled ? 'Installed' : 'Not Detected (Install Apple Devices from Microsoft Store)'}`,
      `[iPhoneCare-Win] libimobiledevice CLI: ${parsed.libimobiledeviceAvailable ? 'Detected' : 'Optional (install via winget/scoop for USB telemetry)'}`,
      `[iPhoneCare-Win] Local Windows MobileSync backups found: ${(parsed.localWindowsBackups ?? []).length}`,
    ],
  };
}
