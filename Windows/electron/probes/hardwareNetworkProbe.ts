import { runPowerShell51, safeParseJson } from '../safeRunner';
import type { HardwareNetworkTelemetry } from '../../shared/types';

/**
 * Stage 4: NVMe SSD Health (RAID-aware), Laptop Battery, Thermal Throttling, Security,
 * 3rd-Party Kernel Drivers & Network Metric / TUN Conflict Audit (Strictly Read-Only, PS 5.1)
 */

export const STAGE4_HARDWARE_NETWORK_SCRIPT = `
$disks = @(Get-PhysicalDisk | ForEach-Object {
  $rel = $null;
  try { $rel = $_ | Get-StorageReliabilityCounter } catch {}
  $bus = [string]$_.BusType;
  $isRaid = ($bus -match 'RAID');
  $hasSmart = ($rel -ne $null -and ($rel.Wear -ne $null -or $rel.Temperature -ne $null -or $rel.PowerOnHours -ne $null));
  [PSCustomObject]@{
    friendlyName = $_.FriendlyName;
    model = if ($_.Model) { $_.Model.Trim() } else { $_.FriendlyName };
    busType = $bus;
    mediaType = [string]$_.MediaType;
    sizeBytes = [int64]$_.Size;
    healthStatus = [string]$_.HealthStatus;
    operationalStatus = [string]$_.OperationalStatus;
    isRaidMode = $isRaid;
    wearPct = if ($rel -and $rel.Wear -ne $null) { [int]$rel.Wear } else { $null };
    temperatureC = if ($rel -and $rel.Temperature -ne $null) { [int]$rel.Temperature } else { $null };
    powerOnHours = if ($rel -and $rel.PowerOnHours -ne $null) { [int]$rel.PowerOnHours } else { $null };
    readErrors = if ($rel -and $rel.ReadErrorsTotal -ne $null) { [int]$rel.ReadErrorsTotal } else { $null };
    writeErrors = if ($rel -and $rel.WriteErrorsTotal -ne $null) { [int]$rel.WriteErrorsTotal } else { $null };
    smartSource = if ($hasSmart) { 'StorageReliabilityCounter' } else { 'RAID-Permission-Limited' };
    smartNoticeZh = if ($hasSmart) { '原生存储可靠性接口直接读取成功' } elseif ($isRaid) { '当前磁盘处于 Intel RST/VMD RAID 模式或非管理员权限，原生接口未透传底层 NVMe SMART（并非硬件故障），建议使用管理员 smartctl / CrystalDiskInfo 核验' } else { '非管理员权限下原始 SMART 未返回，可使用管理员 PowerShell 或 smartctl 补充核验' };
    smartNoticeEn = if ($hasSmart) { 'Read via native StorageReliabilityCounter' } elseif ($isRaid) { 'BusType=RAID (Intel RST/VMD) or standard permissions hide raw NVMe SMART (not a hardware defect). Verify with elevated smartctl / CrystalDiskInfo.' } else { 'Standard user context cannot read raw SMART; verify via elevated PowerShell or smartctl.' };
  }
});

$smartctlCmd = Get-Command smartctl.exe -ErrorAction SilentlyContinue;

$since30 = (Get-Date).AddDays(-30);
$diskEv = @(Get-WinEvent -FilterHashtable @{ LogName='System'; StartTime=$since30; Id=@(51,55,129,153) } -MaxEvents 25 | Where-Object {
  $_.ProviderName -match 'stornvme|iaStor|disk|Ntfs'
} | ForEach-Object {
  [PSCustomObject]@{
    providerName = $_.ProviderName;
    eventId = [int]$_.Id;
    level = if ($_.LevelDisplayName) { $_.LevelDisplayName } else { 'Warning' };
    timeCreated = $_.TimeCreated.ToString('o');
    channel = 'System';
    message = if ($_.Message) { ($_.Message -replace '\\s+',' ').Substring(0, [math]::Min(200, ($_.Message -replace '\\s+',' ').Length)) } else { '' };
  }
});

$bat = Get-CimInstance Win32_Battery | Select-Object -First 1;
$batStatic = Get-CimInstance -Namespace root\\wmi -ClassName BatteryStaticData -ErrorAction SilentlyContinue | Select-Object -First 1;
$batFull = Get-CimInstance -Namespace root\\wmi -ClassName BatteryFullChargedCapacity -ErrorAction SilentlyContinue | Select-Object -First 1;
$batCycle = Get-CimInstance -Namespace root\\wmi -ClassName BatteryCycleCount -ErrorAction SilentlyContinue | Select-Object -First 1;
$designMwh = if ($batStatic) { [int]$batStatic.DesignedCapacity } else { $null };
$fullMwh = if ($batFull) { [int]$batFull.FullChargedCapacity } else { $null };
$batHealth = if ($designMwh -and $fullMwh -and $designMwh -gt 0) { [math]::Round(($fullMwh / $designMwh) * 100, 1) } else { $null };

$throttle37 = @(Get-WinEvent -FilterHashtable @{ LogName='System'; ProviderName='Microsoft-Windows-Kernel-Processor-Power'; StartTime=$since30; Id=37 } -MaxEvents 50).Count;
$gpus = @(Get-CimInstance Win32_VideoController | ForEach-Object {
  [PSCustomObject]@{
    name = $_.Name;
    driverVersion = $_.DriverVersion;
    vramMB = if ($_.AdapterRAM) { [math]::Round([int64]$_.AdapterRAM / 1MB) } else { 0 };
    status = $_.Status;
  }
});

$mp = $null; try { $mp = Get-MpComputerStatus } catch {}
$sb = $null; try { $sb = Confirm-SecureBootUEFI } catch {}
$tpm = $null; try { $tpm = Get-Tpm } catch {}
$dg = Get-CimInstance -Namespace root\\Microsoft\\Windows\\DeviceGuard -ClassName Win32_DeviceGuard -ErrorAction SilentlyContinue | Select-Object -First 1;
$vbsTxt = if ($dg -and $dg.VirtualizationBasedSecurityStatus -eq 2) { 'VBS Running' } elseif ($dg -and $dg.VirtualizationBasedSecurityStatus -eq 1) { 'VBS Enabled (Not Running)' } else { 'Disabled / Standard' };

$drvRaw = @(Get-CimInstance Win32_SystemDriver | Where-Object {
  $_.State -eq 'Running' -and $_.PathName -and ($_.PathName -notmatch '\\\\Windows\\\\system32\\\\drivers\\\\(ntfs|tcpip|ndis|dxgkrnl|acpi|pci|usb|hid|mou|kbd|wdf|stor|vol|part|fltmgr|clfs|cng)')
} | Select-Object -First 25 | ForEach-Object {
  $n = $_.Name; $d = $_.DisplayName;
  $cat = 'other'; $cZh = $null; $cEn = $null;
  if ($n -match 'OrayIdd|GameViewer|ParsecVDA|IddSample') {
    $cat = 'virtual-display';
    $cZh = '虚拟显示驱动（若多套共存，排查黑屏或 Display 4101 重置时优先核查）';
    $cEn = 'Virtual display driver (check first when troubleshooting Display 4101 resets)';
  } elseif ($n -match 'Killer|Rivet|e2f|Netwtw|wintun|Meta') {
    $cat = 'network';
  } elseif ($n -match 'vgk|EasyAntiCheat|BEDaisy|ACE-BASE|HoYoKProtect') {
    $cat = 'anticheat';
    $cZh = '内核级反作弊驱动';
    $cEn = 'Kernel anti-cheat driver';
  }
  [PSCustomObject]@{
    driverName = $n;
    provider = if ($_.Description) { $_.Description } else { $d };
    className = $_.ServiceType;
    state = $_.State;
    infName = $_.PathName;
    category = $cat;
    conflictNoteZh = $cZh;
    conflictNoteEn = $cEn;
  }
});

$ifaces = @(Get-NetIPInterface -AddressFamily IPv4 | Where-Object { $_.ConnectionState -eq 'Connected' });
$adapters = @(Get-NetAdapter | Where-Object { $_.Status -eq 'Up' } | ForEach-Object {
  $alias = $_.Name;
  $ipif = $ifaces | Where-Object { $_.InterfaceAlias -eq $alias } | Select-Object -First 1;
  $dns = @(Get-DnsClientServerAddress -InterfaceAlias $alias -AddressFamily IPv4 | Select-Object -ExpandProperty ServerAddresses);
  $desc = $_.InterfaceDescription;
  $isVirt = ($desc -match 'Meta|Wintun|TAP|TUN|Hyper-V|VMware|VirtualBox|ZeroTier|Tailscale|Oray');
  $isWifi = ($alias -match 'Wi-Fi|WLAN' -or $desc -match 'Wi-Fi|Wireless|AX20|AX21|Killer.*Wireless');
  $isEth = (-not $isVirt -and -not $isWifi -and ($alias -match 'Ethernet|以太网' -or $desc -match 'Ethernet|Killer.*E3|Realtek PCIe'));
  [PSCustomObject]@{
    name = $alias;
    description = $desc;
    status = $_.Status;
    linkSpeed = $_.LinkSpeed;
    interfaceMetric = if ($ipif) { [int]$ipif.InterfaceMetric } else { 999 };
    isVirtual = $isVirt;
    isWifi = $isWifi;
    isEthernet = $isEth;
    dnsServers = $dns;
  }
});

[PSCustomObject]@{
  disks = $disks;
  smartctlInstalled = ($smartctlCmd -ne $null);
  smartctlPath = if ($smartctlCmd) { $smartctlCmd.Source } else { $null };
  storageEvents30d = $diskEv;
  battery = [PSCustomObject]@{
    present = ($bat -ne $null);
    designCapacityMwh = $designMwh;
    fullChargeCapacityMwh = $fullMwh;
    healthPct = $batHealth;
    cycleCount = if ($batCycle) { [int]$batCycle.CycleCount } else { $null };
    chargePct = if ($bat) { [int]$bat.EstimatedChargeRemaining } else { $null };
    isPluggedIn = if ($bat) { ($bat.BatteryStatus -eq 2 -or $bat.BatteryStatus -ge 6) } else { $true };
    source = if ($batHealth -ne $null) { 'WMI BatteryStaticData' } else { 'Win32_Battery' };
  };
  thermalAndGpu = [PSCustomObject]@{
    throttlingEvent37Count = $throttle37;
    gpus = $gpus;
    highPowerProcesses = @();
  };
  securityBaseline = [PSCustomObject]@{
    bitLockerSummary = 'Standard check (manage-bde -status requires Admin)';
    defenderRealtimeEnabled = if ($mp) { [bool]$mp.RealTimeProtectionEnabled } else { $null };
    defenderSignatureAgeDays = if ($mp) { [int]$mp.AntivirusSignatureAge } else { $null };
    secureBootEnabled = if ($sb -ne $null) { [bool]$sb } else { $null };
    tpmPresent = if ($tpm) { [bool]$tpm.TpmPresent } else { $null };
    tpmReady = if ($tpm) { [bool]$tpm.TpmReady } else { $null };
    vbsHvciStatus = $vbsTxt;
  };
  thirdPartyDrivers = $drvRaw;
  adapters = $adapters;
} | ConvertTo-Json -Depth 5 -Compress
`;

export async function probeHardwareNetworkStage4(signal?: AbortSignal): Promise<HardwareNetworkTelemetry> {
  const res = await runPowerShell51(STAGE4_HARDWARE_NETWORK_SCRIPT, { timeoutMs: 18000, signal });
  const raw = safeParseJson<{
    disks?: HardwareNetworkTelemetry['disks'];
    smartctlInstalled?: boolean;
    smartctlPath?: string | null;
    storageEvents30d?: HardwareNetworkTelemetry['storageEvents30d'];
    battery?: HardwareNetworkTelemetry['battery'];
    thermalAndGpu?: HardwareNetworkTelemetry['thermalAndGpu'];
    securityBaseline?: HardwareNetworkTelemetry['securityBaseline'];
    thirdPartyDrivers?: HardwareNetworkTelemetry['thirdPartyDrivers'];
    adapters?: HardwareNetworkTelemetry['networkAudit']['adapters'];
  }>(res.stdout, {});

  const adapters = raw.adapters ?? [];
  const eth = adapters.find((a) => a.isEthernet);
  const wifi = adapters.find((a) => a.isWifi);
  const virtuals = adapters.filter((a) => a.isVirtual);

  const wifiBeatsEth = Boolean(eth && wifi && wifi.interfaceMetric <= eth.interfaceMetric);
  const multiTunnel = virtuals.length >= 2;

  let conflictZh = '网络接口路由跃点数与虚拟网卡状态正常。';
  let conflictEn = 'Network interface metrics and virtual adapters are clean.';
  let fixCmd: string | null = null;
  let rollbackCmd: string | null = null;

  if (wifiBeatsEth && eth && wifi) {
    conflictZh = `检测到 Wi-Fi（${wifi.name}，跃点数 ${wifi.interfaceMetric}）优先级高于或等于有线网卡（${eth.name}，跃点数 ${eth.interfaceMetric}），可能导致有线网闲置或双网卡路由打架。`;
    conflictEn = `Wi-Fi (${wifi.name}, metric ${wifi.interfaceMetric}) outranks Ethernet (${eth.name}, metric ${eth.interfaceMetric}), risking route contention.`;
    fixCmd = `Set-NetIPInterface -InterfaceAlias '${eth.name}' -AddressFamily IPv4 -InterfaceMetric 10; Set-NetIPInterface -InterfaceAlias '${wifi.name}' -AddressFamily IPv4 -InterfaceMetric 45`;
    rollbackCmd = `Set-NetIPInterface -InterfaceAlias '${eth.name}' -AddressFamily IPv4 -AutomaticMetric Enabled; Set-NetIPInterface -InterfaceAlias '${wifi.name}' -AddressFamily IPv4 -AutomaticMetric Enabled`;
  } else if (multiTunnel) {
    conflictZh = `检测到 ${virtuals.length} 个活跃虚拟网卡（${virtuals.map((v) => v.name).join('、')}），代理/远控并发时需注意 TUN 路由与 DNS 劫持冲突。`;
    conflictEn = `${virtuals.length} active virtual adapters (${virtuals.map((v) => v.name).join(', ')}); watch for TUN routing / DNS overlap.`;
  }

  return {
    disks: raw.disks ?? [],
    smartFallback: {
      smartctlInstalled: Boolean(raw.smartctlInstalled),
      smartctlPath: raw.smartctlPath ?? null,
      adminCommand: 'Get-PhysicalDisk | Get-StorageReliabilityCounter | Format-Table DeviceId,Wear,Temperature,PowerOnHours,ReadErrorsTotal,WriteErrorsTotal',
      noteZh: '若本机处于 Intel RST RAID 模式，建议以管理员运行 smartctl --scan 或使用 CrystalDiskInfo / HWiNFO 无侵入读取 NVMe 原始磨损与 TBW。',
      noteEn: 'Under Intel RST RAID, use elevated smartctl --scan or CrystalDiskInfo / HWiNFO for non-invasive raw NVMe wear & TBW.',
    },
    storageEvents30d: raw.storageEvents30d ?? [],
    battery: raw.battery ?? {
      present: false,
      designCapacityMwh: null,
      fullChargeCapacityMwh: null,
      healthPct: null,
      cycleCount: null,
      chargePct: null,
      isPluggedIn: true,
      source: 'N/A',
    },
    thermalAndGpu: raw.thermalAndGpu ?? {
      throttlingEvent37Count: 0,
      gpus: [],
      highPowerProcesses: [],
    },
    securityBaseline: raw.securityBaseline ?? {
      bitLockerSummary: 'Unknown',
      defenderRealtimeEnabled: null,
      defenderSignatureAgeDays: null,
      secureBootEnabled: null,
      tpmPresent: null,
      tpmReady: null,
      vbsHvciStatus: 'Unknown',
    },
    thirdPartyDrivers: raw.thirdPartyDrivers ?? [],
    networkAudit: {
      adapters,
      wifiBeatsEthernetConflict: wifiBeatsEth,
      multiTunnelConflict: multiTunnel,
      conflictSummaryZh: conflictZh,
      conflictSummaryEn: conflictEn,
      adminMetricFixCommand: fixCmd,
      adminMetricRollbackCommand: rollbackCmd,
    },
  };
}
