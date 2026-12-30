import { runPowerShell51, safeParseJson } from '../safeRunner';
import type { DependencyToolStatus } from '../../shared/types';

/**
 * Windows 11 Optional Dependency Manager (Parity with macOS DependenciesView)
 * Manages: winget, scoop, smartmontools (SMART fallback under Intel RST RAID), ollama, libimobiledevice.
 */

export const CHECK_DEPENDENCIES_SCRIPT = `
function Check-Tool([string]$cmd, [string]$verArg) {
  $c = Get-Command $cmd -ErrorAction SilentlyContinue | Select-Object -First 1;
  if (-not $c) { return [PSCustomObject]@{ installed=$false; path=$null; version=$null } }
  $v = '';
  try { $v = (& $c.Source $verArg 2>&1 | Select-Object -First 1 | Out-String).Trim() } catch {}
  return [PSCustomObject]@{ installed=$true; path=$c.Source; version=$v };
}
[PSCustomObject]@{
  winget = Check-Tool 'winget.exe' '--version';
  scoop = Check-Tool 'scoop.cmd' '--version';
  smartmontools = Check-Tool 'smartctl.exe' '--version';
  ollama = Check-Tool 'ollama.exe' '--version';
  libimobiledevice = Check-Tool 'ideviceinfo.exe' '--version';
} | ConvertTo-Json -Depth 4 -Compress
`;

export async function checkWindowsDependencies(useDemoFallback = false): Promise<DependencyToolStatus[]> {
  const catalog: Omit<DependencyToolStatus, 'installed' | 'version' | 'path'>[] = [
    {
      id: 'winget',
      name: 'WinGet (Windows Package Manager)',
      purposeZh: 'Windows 11 官方包管理器，用于一键安装与更新 smartmontools / Ollama 等扩展组件。',
      purposeEn: 'Official Windows 11 package manager for installing and updating optional tools.',
      installCommand: 'ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1',
      upgradeCommand: 'winget upgrade --all',
      uninstallCommand: '# 内置系统组件，无需卸载',
    },
    {
      id: 'scoop',
      name: 'Scoop',
      purposeZh: '开发者友好的免管理员命令行包管理器（支持 scoop cache rm * 安全清理）。',
      purposeEn: 'Non-admin CLI package manager for developers (supports safe cache cleanup).',
      installCommand: 'Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser; Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression',
      upgradeCommand: 'scoop update *',
      uninstallCommand: 'scoop uninstall scoop',
    },
    {
      id: 'smartmontools',
      name: 'smartmontools (smartctl)',
      purposeZh: '在 Intel RST RAID 模式或受限驱动下辅助读取 NVMe SSD 原始磨损度、温度与 TBW 写入量。',
      purposeEn: 'Reads raw NVMe SSD wear, temperature & TBW when Intel RST RAID hides native telemetry.',
      installCommand: 'winget install --id smartmontools.smartmontools --accept-source-agreements --accept-package-agreements',
      upgradeCommand: 'winget upgrade --id smartmontools.smartmontools',
      uninstallCommand: 'winget uninstall --id smartmontools.smartmontools',
    },
    {
      id: 'ollama',
      name: 'Ollama (本地离线 AI)',
      purposeZh: '100% 本地离线运行大语言模型，零数据出境完成 Windows 系统深度取证诊断。',
      purposeEn: 'Run local LLMs 100% offline with zero telemetry leaving your Windows PC.',
      installCommand: 'winget install --id Ollama.Ollama --accept-source-agreements --accept-package-agreements',
      upgradeCommand: 'winget upgrade --id Ollama.Ollama',
      uninstallCommand: 'winget uninstall --id Ollama.Ollama',
    },
    {
      id: 'libimobiledevice',
      name: 'libimobiledevice (iPhone USB 探针)',
      purposeZh: '免越狱通过 USB 读取 iPhone 设备型号、系统版本与存储/电芯信息（可选）。',
      purposeEn: 'Optional jailbreak-free USB iPhone telemetry CLI for Windows.',
      installCommand: 'scoop install libimobiledevice',
      upgradeCommand: 'scoop update libimobiledevice',
      uninstallCommand: 'scoop uninstall libimobiledevice',
    },
  ];

  if (process.platform !== 'win32' && useDemoFallback) {
    return catalog.map((item) => ({
      ...item,
      installed: item.id === 'winget' || item.id === 'scoop' || item.id === 'ollama',
      version:
        item.id === 'winget'
          ? 'v1.10.340'
          : item.id === 'scoop'
            ? 'v0.5.2'
            : item.id === 'ollama'
              ? 'ollama version 0.6.4'
              : null,
      path:
        item.id === 'winget'
          ? 'C:\\Users\\User\\AppData\\Local\\Microsoft\\WindowsApps\\winget.exe'
          : item.id === 'scoop'
            ? 'C:\\Users\\User\\scoop\\shims\\scoop.cmd'
            : item.id === 'ollama'
              ? 'C:\\Users\\User\\AppData\\Local\\Programs\\Ollama\\ollama.exe'
              : null,
    }));
  }

  const res = await runPowerShell51(CHECK_DEPENDENCIES_SCRIPT, { timeoutMs: 12000 });
  const raw = safeParseJson<Record<string, { installed?: boolean; path?: string | null; version?: string | null }>>(
    res.stdout,
    {}
  );

  return catalog.map((item) => ({
    ...item,
    installed: Boolean(raw[item.id]?.installed),
    version: raw[item.id]?.version ?? null,
    path: raw[item.id]?.path ?? null,
  }));
}
