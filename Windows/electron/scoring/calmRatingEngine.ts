import type {
  BaselineTelemetry,
  CalmRating,
  HardwareNetworkTelemetry,
  LogAndWriteTelemetry,
  RatingDimension,
  StartupOvernightTelemetry,
  UserIntentProfile,
  ZombieJunkTelemetry,
} from '../../shared/types';

/**
 * Anti-Anxiety 5-Star Calm Rating Engine (Windows 11 Edition — 1:1 parity with macOS CalmRatingEngine.swift)
 *
 * Philosophy:
 *  - Never scares users with 99-point red alarms or arbitrary "clean now!" scores.
 *  - Scores each of 5 clinical Windows dimensions from 1.0 to 5.0 stars in 0.1 increments.
 *  - Respects RAID/non-admin telemetry limits honestly (never penalizes missing SMART due to Intel RST RAID).
 *  - Respects UserIntentProfile (developer / creative / gamer / remote-control) so normal workloads stay calm.
 */

function clampStars(value: number): number {
  const clamped = Math.max(1.0, Math.min(5.0, value));
  return Math.round(clamped * 10) / 10;
}

function statusFromStars(stars: number): 'calm' | 'watch' | 'action' {
  if (stars >= 4.2) return 'calm';
  if (stars >= 3.2) return 'watch';
  return 'action';
}

export function evaluateCalmRating(
  baseline: BaselineTelemetry,
  logsAndWrites: LogAndWriteTelemetry,
  startupOvernight: StartupOvernightTelemetry,
  hardwareNetwork: HardwareNetworkTelemetry,
  zombieJunk: ZombieJunkTelemetry,
  intent: UserIntentProfile
): CalmRating {
  // 1. Hardware, NVMe SSD & Battery (22%)
  let hwStars = 5.0;
  const hwNotesZh: string[] = [];
  const hwNotesEn: string[] = [];

  for (const d of hardwareNetwork.disks) {
    if (d.healthStatus.toLowerCase() !== 'healthy' && d.healthStatus.toLowerCase() !== 'ok') {
      hwStars -= 1.4;
      hwNotesZh.push(`${d.friendlyName} 状态异常 (${d.healthStatus})`);
      hwNotesEn.push(`${d.friendlyName} health degraded (${d.healthStatus})`);
    }
    if (d.wearPct !== null && d.wearPct >= 70) {
      hwStars -= d.wearPct >= 85 ? 1.2 : 0.6;
      hwNotesZh.push(`SSD 磨损已达 ${d.wearPct}%`);
      hwNotesEn.push(`SSD wear at ${d.wearPct}%`);
    }
    if (d.temperatureC !== null && d.temperatureC >= 65) {
      hwStars -= 0.4;
      hwNotesZh.push(`SSD 温度偏高 (${d.temperatureC}°C)`);
      hwNotesEn.push(`Elevated SSD temp (${d.temperatureC}°C)`);
    }
  }
  if (hardwareNetwork.storageEvents30d.length >= 5) {
    hwStars -= 0.8;
    hwNotesZh.push(`近 30 天出现 ${hardwareNetwork.storageEvents30d.length} 条底层磁盘告警`);
    hwNotesEn.push(`${hardwareNetwork.storageEvents30d.length} storage controller warnings in 30d`);
  }
  if (hardwareNetwork.battery.present && hardwareNetwork.battery.healthPct !== null) {
    if (hardwareNetwork.battery.healthPct < 60) {
      hwStars -= 0.7;
      hwNotesZh.push(`电池健康度 ${hardwareNetwork.battery.healthPct}%`);
      hwNotesEn.push(`Battery health ${hardwareNetwork.battery.healthPct}%`);
    } else if (hardwareNetwork.battery.healthPct < 80) {
      hwStars -= 0.3;
      hwNotesZh.push(`电池自然衰减至 ${hardwareNetwork.battery.healthPct}%`);
      hwNotesEn.push(`Battery aged to ${hardwareNetwork.battery.healthPct}%`);
    }
  }
  if (hardwareNetwork.thermalAndGpu.throttlingEvent37Count >= 10) {
    hwStars -= 0.5;
    hwNotesZh.push(`检测到 ${hardwareNetwork.thermalAndGpu.throttlingEvent37Count} 次热/功耗限频 (Event 37)`);
    hwNotesEn.push(`${hardwareNetwork.thermalAndGpu.throttlingEvent37Count} thermal/power throttle events (ID 37)`);
  }
  const hasRaidNote = hardwareNetwork.disks.some((d) => d.isRaidMode && d.wearPct === null);
  if (hwNotesZh.length === 0) {
    hwNotesZh.push(
      hasRaidNote
        ? 'NVMe 卷健康，Intel RST RAID 模式下原始 SMART 需管理员或 smartctl 复核'
        : '磁盘、电池与散热基线平稳健康'
    );
    hwNotesEn.push(
      hasRaidNote
        ? 'Disks healthy; Intel RST RAID hides raw SMART without admin/smartctl'
        : 'Disks, battery, and thermal baseline are calm'
    );
  }
  hwStars = clampStars(hwStars);

  // 2. Storage, NTFS Hidden Space & Reclaimable Junk (22%)
  let stStars = 5.0;
  const stNotesZh: string[] = [];
  const stNotesEn: string[] = [];
  const cVol = baseline.volumes.find((v) => v.driveLetter.toUpperCase().startsWith('C')) ?? baseline.volumes[0];
  if (cVol) {
    const freeGB = cVol.freeBytes / 1e9;
    if (freeGB < 15) {
      stStars -= 1.8;
      stNotesZh.push(`系统盘 ${cVol.driveLetter} 仅剩 ${freeGB.toFixed(1)} GB，严重紧迫`);
      stNotesEn.push(`System volume ${cVol.driveLetter} critically low (${freeGB.toFixed(1)} GB free)`);
    } else if (freeGB < 40) {
      stStars -= 0.9;
      stNotesZh.push(`系统盘 ${cVol.driveLetter} 剩余 ${freeGB.toFixed(1)} GB，建议温和瘦身`);
      stNotesEn.push(`System volume ${cVol.driveLetter} tight (${freeGB.toFixed(1)} GB free)`);
    } else if (freeGB < 80) {
      stStars -= 0.3;
      stNotesZh.push(`系统盘 ${cVol.driveLetter} 剩余 ${freeGB.toFixed(1)} GB，状态良好`);
      stNotesEn.push(`System volume ${cVol.driveLetter} comfortable (${freeGB.toFixed(1)} GB free)`);
    }
  }
  const reclaimGB = zombieJunk.totalReclaimableBytes / 1e9;
  if (reclaimGB >= 20) {
    stStars -= 0.8;
    stNotesZh.push(`发现约 ${reclaimGB.toFixed(1)} GB 可安全回收缓存与日志`);
    stNotesEn.push(`~${reclaimGB.toFixed(1)} GB safe reclaimable cache & logs`);
  } else if (reclaimGB >= 6) {
    stStars -= 0.35;
    stNotesZh.push(`约 ${reclaimGB.toFixed(1)} GB 可按需回收`);
    stNotesEn.push(`~${reclaimGB.toFixed(1)} GB optional reclaimable cache`);
  }
  if (stNotesZh.length === 0) {
    stNotesZh.push('NTFS 分区余量充裕，系统缓存与卷影占位克制');
    stNotesEn.push('NTFS headroom healthy with restrained caches and shadow storage');
  }
  stStars = clampStars(stStars);

  // 3. Runtime Stability, Memory Commit & Crashes (20%)
  let rtStars = 5.0;
  const rtNotesZh: string[] = [];
  const rtNotesEn: string[] = [];
  const kp41Count = baseline.crashInventory.recentCrashEvents.filter((e) => e.eventId === 41 || e.eventId === 1001).length;
  const gpu4101Count = baseline.crashInventory.recentCrashEvents.filter((e) => e.eventId === 4101).length;
  const oom2004Count = baseline.crashInventory.recentCrashEvents.filter((e) => e.eventId === 2004).length;

  if (kp41Count > 0) {
    rtStars -= Math.min(1.6, kp41Count * 0.55);
    rtNotesZh.push(`近 30 天记录 ${kp41Count} 次异常断电/蓝屏 (41/1001)`);
    rtNotesEn.push(`${kp41Count} unexpected shutdown/BugCheck events (41/1001) in 30d`);
  }
  if (gpu4101Count > 0) {
    rtStars -= Math.min(0.8, gpu4101Count * 0.3);
    rtNotesZh.push(`显卡驱动重置 ${gpu4101Count} 次 (Display 4101)`);
    rtNotesEn.push(`${gpu4101Count} GPU driver resets (Display 4101)`);
  }
  if (oom2004Count > 0 || baseline.commitRatioPct >= 88) {
    rtStars -= 0.7;
    rtNotesZh.push(`虚拟内存提交率 ${baseline.commitRatioPct.toFixed(0)}%，存在内存吃紧风险`);
    rtNotesEn.push(`Memory commit at ${baseline.commitRatioPct.toFixed(0)}%`);
  }
  if (baseline.processorQueueLength >= 6) {
    rtStars -= 0.5;
    rtNotesZh.push(`处理器队列长度偏高 (${baseline.processorQueueLength})`);
    rtNotesEn.push(`Elevated processor queue (${baseline.processorQueueLength})`);
  }
  if (rtNotesZh.length === 0) {
    rtNotesZh.push('内核运行平稳，无近期蓝屏或内存提交枯竭');
    rtNotesEn.push('Kernel stable with no recent BSOD or commit exhaustion');
  }
  rtStars = clampStars(rtStars);

  // 4. Log Restraint, SSD Writes & Overnight Quietness (18%)
  let logStars = 5.0;
  const logNotesZh: string[] = [];
  const logNotesEn: string[] = [];
  const bloatedChannelCount = logsAndWrites.eventChannels.filter((c) => c.isBloated).length;
  if (bloatedChannelCount > 0) {
    logStars -= Math.min(0.8, bloatedChannelCount * 0.3);
    logNotesZh.push(`${bloatedChannelCount} 个事件日志通道接近上限或高频刷屏`);
    logNotesEn.push(`${bloatedChannelCount} event log channels bloated or noisy`);
  }
  if (logsAndWrites.liveSampling.processSpawnPerSec >= 8) {
    logStars -= 0.8;
    logNotesZh.push(`进程创建速率异常 (${logsAndWrites.liveSampling.processSpawnPerSec.toFixed(1)}/s)`);
    logNotesEn.push(`High process spawn rate (${logsAndWrites.liveSampling.processSpawnPerSec.toFixed(1)}/s)`);
  }
  const heavyWritersOver5GB = logsAndWrites.ssdTopWriters.filter((w) => w.cumulativeWriteBytes >= 5e9);
  if (heavyWritersOver5GB.length > 0 && !intent.isDeveloper && !intent.isCreativeEditor) {
    logStars -= 0.6;
    logNotesZh.push(`${heavyWritersOver5GB.length} 个常驻进程累计写入 ≥ 5 GB`);
    logNotesEn.push(`${heavyWritersOver5GB.length} background processes wrote ≥ 5 GB`);
  } else if (heavyWritersOver5GB.length >= 2) {
    logStars -= 0.35;
    logNotesZh.push(`检测到 ${heavyWritersOver5GB.length} 个高频写盘进程，建议按需复核`);
    logNotesEn.push(`${heavyWritersOver5GB.length} heavy SSD writers detected`);
  }
  const failedTasks = startupOvernight.scheduledTasks.filter((t) => t.lastResultCode !== 0 && t.isThirdParty);
  const brokenServices = startupOvernight.thirdPartyAutoServices.filter((s) => s.scmFailures7d >= 2);
  if (brokenServices.length > 0) {
    logStars -= Math.min(0.8, brokenServices.length * 0.35);
    logNotesZh.push(`${brokenServices.length} 个第三方服务存在循环崩溃/启动失败`);
    logNotesEn.push(`${brokenServices.length} 3rd-party services failing/restarting`);
  }
  if (failedTasks.length >= 2) {
    logStars -= 0.3;
    logNotesZh.push(`${failedTasks.length} 个第三方计划任务异常退出`);
    logNotesEn.push(`${failedTasks.length} 3rd-party scheduled tasks returning non-zero`);
  }
  if (startupOvernight.overnightVerdict.suspiciousActivityDetected) {
    logStars -= 0.9;
    logNotesZh.push('凌晨 00:00~06:00 存在异常高频唤醒');
    logNotesEn.push('Unusual overnight 00:00-06:00 wake bursts');
  }
  if (logNotesZh.length === 0) {
    logNotesZh.push('日志写入克制，夜间休眠安静无异常唤醒');
    logNotesEn.push('Restrained logging and quiet overnight sleep timeline');
  }
  logStars = clampStars(logStars);

  // 5. Security, Kernel Drivers & Network Priority (18%)
  let secStars = 5.0;
  const secNotesZh: string[] = [];
  const secNotesEn: string[] = [];
  if (hardwareNetwork.securityBaseline.defenderRealtimeEnabled === false) {
    secStars -= 1.0;
    secNotesZh.push('Windows Defender 实时防护未开启');
    secNotesEn.push('Windows Defender real-time protection disabled');
  }
  if (hardwareNetwork.networkAudit.wifiBeatsEthernetConflict) {
    secStars -= 0.5;
    secNotesZh.push('Wi-Fi 路由跃点数高于有线网，存在优先走无线风险');
    secNotesEn.push('Wi-Fi metric beats Ethernet (traffic routing conflict)');
  }
  if (hardwareNetwork.networkAudit.multiTunnelConflict && !intent.usesRemoteControlOrProxy) {
    secStars -= 0.4;
    secNotesZh.push('检测到多套虚拟网卡/TUN 并发，建议留意 DNS 与路由');
    secNotesEn.push('Multiple TUN/virtual adapters active simultaneously');
  }
  const virtualDisplayDrivers = hardwareNetwork.thirdPartyDrivers.filter((d) => d.category === 'virtual-display');
  if (virtualDisplayDrivers.length >= 2) {
    secStars -= 0.35;
    secNotesZh.push(`共存 ${virtualDisplayDrivers.length} 套虚拟显示驱动，偶发黑屏/重置时优先排查`);
    secNotesEn.push(`${virtualDisplayDrivers.length} virtual display drivers co-installed`);
  }
  if (secNotesZh.length === 0) {
    secNotesZh.push('Defender / TPM / 驱动与网络跃点基线清晰稳定');
    secNotesEn.push('Defender, TPM, drivers & network metrics look clean');
  }
  secStars = clampStars(secStars);

  const dimensions: RatingDimension[] = [
    {
      id: 'hardware',
      titleZh: '硬件、SSD 与电池',
      titleEn: 'Hardware, SSD & Battery',
      stars: hwStars,
      status: statusFromStars(hwStars),
      summaryZh: hwNotesZh.join('；'),
      summaryEn: hwNotesEn.join('; '),
    },
    {
      id: 'storage',
      titleZh: 'NTFS 空间与缓存',
      titleEn: 'NTFS Storage & Caches',
      stars: stStars,
      status: statusFromStars(stStars),
      summaryZh: stNotesZh.join('；'),
      summaryEn: stNotesEn.join('; '),
    },
    {
      id: 'runtime',
      titleZh: '运行平稳与崩溃',
      titleEn: 'Runtime & Stability',
      stars: rtStars,
      status: statusFromStars(rtStars),
      summaryZh: rtNotesZh.join('；'),
      summaryEn: rtNotesEn.join('; '),
    },
    {
      id: 'logs',
      titleZh: '日志写盘与夜间静谧',
      titleEn: 'Logs, Writes & Overnight',
      stars: logStars,
      status: statusFromStars(logStars),
      summaryZh: logNotesZh.join('；'),
      summaryEn: logNotesEn.join('; '),
    },
    {
      id: 'security',
      titleZh: '安全基线、驱动与网络',
      titleEn: 'Security, Drivers & Network',
      stars: secStars,
      status: statusFromStars(secStars),
      summaryZh: secNotesZh.join('；'),
      summaryEn: secNotesEn.join('; '),
    },
  ];

  const weighted =
    hwStars * 0.22 + stStars * 0.22 + rtStars * 0.2 + logStars * 0.18 + secStars * 0.18;
  const overallStars = clampStars(weighted);

  const lowest = [...dimensions].sort((a, b) => a.stars - b.stars)[0];
  let headlineZh = '整体运行宁静平稳，保持日常节奏即可';
  let headlineEn = 'Calm & steady overall — no urgent intervention required';
  if (overallStars < 3.4) {
    headlineZh = '存在数项明确影响体验的瓶颈，建议按 P0 → P1 温和止血';
    headlineEn = 'Clear bottlenecks found — follow P0 → P1 gentle stabilization';
  } else if (overallStars < 4.3) {
    headlineZh = '整体可用，聚焦 1–2 项关键短板即可显著提速减噪';
    headlineEn = 'Healthy baseline — addressing 1–2 bottlenecks brings noticeable relief';
  }

  const gapSummaryZh =
    overallStars >= 4.7
      ? '各项指标接近满格，无需刻意追求 5.0 分。'
      : `主要扣分集中在「${lowest.titleZh}」（${lowest.stars.toFixed(1)} ★）：${lowest.summaryZh}`;
  const gapSummaryEn =
    overallStars >= 4.7
      ? 'All dimensions are near peak — no need to chase a forced 5.0.'
      : `Primary gap in "${lowest.titleEn}" (${lowest.stars.toFixed(1)} ★): ${lowest.summaryEn}`;

  return {
    overallStars,
    dimensions,
    headlineZh,
    headlineEn,
    gapSummaryZh,
    gapSummaryEn,
  };
}
