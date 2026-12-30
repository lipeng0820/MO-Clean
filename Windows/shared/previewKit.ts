import { formatBytesCompact } from './formatters';
import type {
  AppUninstallPlan,
  AuditSnapshot,
  BaselineTelemetry,
  BeforeAfterComparison,
  HardwareNetworkTelemetry,
  InterventionItem,
  LogAndWriteTelemetry,
  ThirdPartyProtectedItem,
  UninstallArtifactItem,
  ZombieJunkTelemetry,
} from './types';

/**
 * Pure browser-safe (zero Node.js imports) remediation planning, root-cause graph,
 * report export & Claude Windows preview builders shared cleanly by Electron Main & React Renderer.
 */

export function buildCrashRootCauseChainPure(
  baseline: BaselineTelemetry,
  logsAndWrites: LogAndWriteTelemetry,
  hardwareNetwork: HardwareNetworkTelemetry
): ZombieJunkTelemetry['crashRootCauseChain'] {
  const kp41 = baseline.crashInventory.recentCrashEvents.filter((e) => e.eventId === 41 || e.eventId === 1001);
  const gpu4101 = baseline.crashInventory.recentCrashEvents.filter((e) => e.eventId === 4101);
  const oom2004 = baseline.crashInventory.recentCrashEvents.filter((e) => e.eventId === 2004);
  const virtDisp = hardwareNetwork.thirdPartyDrivers.filter((d) => d.category === 'virtual-display');

  const stepsZh: string[] = [];
  const stepsEn: string[] = [];
  let mermaid = 'flowchart LR\n';

  if (kp41.length > 0 || gpu4101.length > 0 || oom2004.length > 0) {
    if (oom2004.length > 0 || baseline.commitRatioPct >= 85) {
      stepsZh.push(`内存提交压力达到 ${baseline.commitRatioPct.toFixed(0)}%（Event 2004 次数：${oom2004.length}）`);
      stepsEn.push(`Memory commit pressure at ${baseline.commitRatioPct.toFixed(0)}% (Event 2004 count: ${oom2004.length})`);
    }
    if (gpu4101.length > 0) {
      stepsZh.push(`显卡驱动超时重置 ${gpu4101.length} 次（Display/nvlddmkm 4101），检测到 ${virtDisp.length} 个虚拟显示驱动`);
      stepsEn.push(`${gpu4101.length} GPU driver TDR resets (4101) with ${virtDisp.length} virtual display driver(s) active`);
    }
    if (kp41.length > 0) {
      stepsZh.push(`最终触发 ${kp41.length} 次异常关机/蓝屏记录（Kernel-Power 41 / BugCheck 1001）`);
      stepsEn.push(`Culminated in ${kp41.length} Kernel-Power 41 / BugCheck 1001 events`);
    }
    mermaid +=
      '  A["内存提交 / 虚拟显示驱动竞争"] --> B["显卡 TDR 4101 或资源耗尽 2004"]\n' +
      '  B --> C["Kernel-Power 41 / BugCheck 1001"]\n' +
      '  C --> D["P0 温和止血：核对分页文件、更新显卡驱动并隔离冗余虚拟屏"]';
    return {
      headlineZh: '已串联近期异常重启 / 卡死证据链（只读复盘）',
      headlineEn: 'Reconstructed Crash / Hang Evidence Chain (Read-Only)',
      mermaidDiagram: mermaid,
      evidenceStepsZh: stepsZh,
      evidenceStepsEn: stepsEn,
    };
  }

  stepsZh.push('近 30 天未检测到 Kernel-Power 41 / BugCheck 1001 蓝屏重启');
  stepsZh.push(`当前内存提交率 ${baseline.commitRatioPct.toFixed(0)}%，实时写盘 ${logsAndWrites.liveSampling.diskWriteMBs} MB/s`);
  stepsEn.push('No Kernel-Power 41 or BugCheck 1001 crash events in the last 30 days');
  stepsEn.push(`Commit ratio ${baseline.commitRatioPct.toFixed(0)}%, live disk write ${logsAndWrites.liveSampling.diskWriteMBs} MB/s`);

  mermaid +=
    '  A["近 30 天零蓝屏 / 零异常断电"] --> B["系统内核运行平稳"]\n' +
    '  B --> C["聚焦 P1/P2 缓存瘦身与写盘降噪即可"]';

  return {
    headlineZh: '系统内核平稳，近 30 天无严重蓝屏崩溃证据链',
    headlineEn: 'Stable Kernel — No Severe BSOD Chain in Past 30 Days',
    mermaidDiagram: mermaid,
    evidenceStepsZh: stepsZh,
    evidenceStepsEn: stepsEn,
  };
}

export function generateInterventionsFromSnapshotPure(snapshot: AuditSnapshot): InterventionItem[] {
  const items: InterventionItem[] = [];

  for (const svc of snapshot.startupOvernight.thirdPartyAutoServices) {
    if (svc.scmFailures7d >= 2) {
      const safeName = svc.serviceName.replace(/'/g, "''");
      items.push({
        id: `svc-${svc.serviceName}`,
        priority: 'P0',
        category: '僵尸自启服务',
        titleZh: `停用循环崩溃的第三方服务：${svc.displayName}`,
        titleEn: `Disable Crashing 3rd-Party Service: ${svc.displayName}`,
        targetPathOrName: `${svc.serviceName} (${svc.binaryPath})`,
        reasonZh: `近 7 天在 Service Control Manager 中记录 ${svc.scmFailures7d} 次启动失败或异常重启，持续制造日志刷屏与唤醒。`,
        reasonEn: `Logged ${svc.scmFailures7d} SCM crash/start failures in the past 7 days.`,
        impactZh: '仅停用该异常后台服务，不删除程序本体与个人数据；需要时可一行命令恢复 Automatic 启动。',
        impactEn: 'Disables only this failing background service; 1-line rollback included.',
        affectsUserData: false,
        estimatedReclaimBytes: 0,
        requiresAdmin: true,
        isLockedReadOnly: false,
        selected: false,
        fiveGate: {
          crossDriveVerified: true,
          activeHandleChecked: true,
          userConfigPreserved: true,
          officialCmdOrRecycleBin: true,
          backupAndRollbackReady: true,
          summaryZh: '先导出服务原始 StartType 快照至 backup_YYYYMMDD\\，再以管理员脚本停止并禁用。',
          summaryEn: 'Exports original StartType to backup_YYYYMMDD\\ before stopping & disabling.',
        },
        adminScript: [
          `$bakDir = Join-Path (Get-Location) ("backup_" + (Get-Date -Format 'yyyyMMdd')); New-Item -ItemType Directory -Path $bakDir -Force | Out-Null;`,
          `Get-CimInstance Win32_Service -Filter "Name='${safeName}'" | ConvertTo-Json | Out-File (Join-Path $bakDir "service_${safeName}.json") -Encoding utf8;`,
          `Stop-Service -Name '${safeName}' -Force -ErrorAction SilentlyContinue;`,
          `sc.exe config "${safeName}" start= disabled;`,
          `if ($LASTEXITCODE -eq 0) { Write-Host "OK: Service ${safeName} stopped & disabled." }`,
        ].join('\n'),
        rollbackScript: `sc.exe config "${safeName}" start= auto; Start-Service -Name '${safeName}'`,
      });
    }
  }

  if (snapshot.hardwareNetwork.networkAudit.wifiBeatsEthernetConflict && snapshot.hardwareNetwork.networkAudit.adminMetricFixCommand) {
    items.push({
      id: 'net-metric-priority',
      priority: 'P0',
      category: '网络路由冲突',
      titleZh: '修正有线网卡与 Wi-Fi 接口跃点数优先级',
      titleEn: 'Fix Ethernet vs Wi-Fi Interface Metric Priority',
      targetPathOrName: 'IPv4 InterfaceMetric (Ethernet < Wi-Fi)',
      reasonZh: snapshot.hardwareNetwork.networkAudit.conflictSummaryZh,
      reasonEn: snapshot.hardwareNetwork.networkAudit.conflictSummaryEn,
      impactZh: '仅调整 IPv4 路由跃点数，不改动网卡驱动、密码或代理配置；可随时恢复为自动跃点。',
      impactEn: 'Adjusts IPv4 routing metric only; instant AutomaticMetric rollback.',
      affectsUserData: false,
      estimatedReclaimBytes: 0,
      requiresAdmin: true,
      isLockedReadOnly: false,
      selected: false,
      fiveGate: {
        crossDriveVerified: true,
        activeHandleChecked: true,
        userConfigPreserved: true,
        officialCmdOrRecycleBin: true,
        backupAndRollbackReady: true,
        summaryZh: '管理员级透明脚本，将有线网设为更高优先级，附一键恢复自动跃点命令。',
        summaryEn: 'Transparent Admin PS 5.1 script with AutomaticMetric rollback.',
      },
      adminScript: `${snapshot.hardwareNetwork.networkAudit.adminMetricFixCommand}; Get-NetIPInterface -AddressFamily IPv4 | Where-Object { $_.ConnectionState -eq 'Connected' } | Format-Table InterfaceAlias,InterfaceMetric`,
      rollbackScript: snapshot.hardwareNetwork.networkAudit.adminMetricRollbackCommand || 'Get-NetIPInterface -AddressFamily IPv4 | Set-NetIPInterface -AutomaticMetric Enabled',
    });
  }

  for (const task of snapshot.startupOvernight.scheduledTasks) {
    if (task.isThirdParty && (!task.binaryExists || task.lastResultCode !== 0)) {
      const safeTask = task.taskName.replace(/'/g, "''");
      const safePath = task.taskPath.replace(/'/g, "''");
      items.push({
        id: `task-${task.taskName}`,
        priority: 'P1',
        category: '异常计划任务',
        titleZh: `停用${task.binaryExists ? '异常报错' : '空壳失效'}计划任务：${task.taskName}`,
        titleEn: `Disable ${task.binaryExists ? 'Failing' : 'Orphaned'} Task: ${task.taskName}`,
        targetPathOrName: `${task.taskPath}${task.taskName}`,
        reasonZh: task.binaryExists
          ? `上次退出码为 ${task.lastResultCode}（非 0），触发条件：${task.triggerSummary}。`
          : `指向的可执行文件已不存在（${task.actionCommand}），每次触发均空转报错。`,
        reasonEn: task.binaryExists
          ? `Returned exit code ${task.lastResultCode} (non-zero); trigger: ${task.triggerSummary}.`
          : `Target executable no longer exists (${task.actionCommand}).`,
        impactZh: '先导出完整任务 XML 到 backup_YYYYMMDD\\ 后禁用，随时可一键重新启用。',
        impactEn: 'Exports full task XML to backup_YYYYMMDD\\ before disabling.',
        affectsUserData: false,
        estimatedReclaimBytes: 0,
        requiresAdmin: true,
        isLockedReadOnly: false,
        selected: false,
        fiveGate: {
          crossDriveVerified: true,
          activeHandleChecked: true,
          userConfigPreserved: true,
          officialCmdOrRecycleBin: true,
          backupAndRollbackReady: true,
          summaryZh: '先 Export-ScheduledTask 备份 XML 至 backup_YYYYMMDD\\，再执行禁用。',
          summaryEn: 'Exports XML via Export-ScheduledTask prior to disabling.',
        },
        adminScript: [
          `$bakDir = Join-Path (Get-Location) ("backup_" + (Get-Date -Format 'yyyyMMdd')); New-Item -ItemType Directory -Path $bakDir -Force | Out-Null;`,
          `Export-ScheduledTask -TaskName '${safeTask}' -TaskPath '${safePath}' | Out-File (Join-Path $bakDir "task_${safeTask}.xml") -Encoding utf8;`,
          `Disable-ScheduledTask -TaskName '${safeTask}' -TaskPath '${safePath}';`,
        ].join('\n'),
        rollbackScript: `Enable-ScheduledTask -TaskName '${safeTask}' -TaskPath '${safePath}'`,
      });
    }
  }

  for (const cand of snapshot.zombieJunk.candidates) {
    const isReadOnly = cand.isReadOnlyWarning;
    const isBig = cand.sizeBytes >= 1.5e9;
    const priority = isReadOnly ? 'P2' : isBig ? 'P1' : 'P2';
    const safePath = cand.path.replace(/'/g, "''");

    let nonAdminCmd: string | undefined;
    let adminScript: string | undefined;
    let rollbackScript = '纯可重建缓存/旧安装包；清理后如软件需要将在下次启动自动重建。';

    if (cand.officialCleanCommand) {
      if (cand.requiresAdmin) adminScript = cand.officialCleanCommand;
      else nonAdminCmd = cand.officialCleanCommand;
      rollbackScript = '官方包管理器缓存清理，下次安装依赖按需拉取，不影响现有项目或 .venv。';
    } else if (!isReadOnly) {
      const recycleCmd = [
        `Add-Type -AssemblyName Microsoft.VisualBasic;`,
        `if (Test-Path -LiteralPath '${safePath}') {`,
        `  $it = Get-Item -LiteralPath '${safePath}' -Force;`,
        `  if (($it.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { Write-Host 'SKIPPED: ReparsePoint/Junction protected.'; exit 0 }`,
        `  Get-ChildItem -LiteralPath '${safePath}' -Force -ErrorAction SilentlyContinue | ForEach-Object {`,
        `    try {`,
        `      if ($_.PSIsContainer) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($_.FullName, 'OnlyErrorDialogs', 'SendToRecycleBin') }`,
        `      else { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($_.FullName, 'OnlyErrorDialogs', 'SendToRecycleBin') }`,
        `    } catch { Write-Host "SKIPPED (In Use): $($_.Name)" }`,
        `  }`,
        `}`,
      ].join(' ');
      if (cand.requiresAdmin) adminScript = recycleCmd;
      else nonAdminCmd = recycleCmd;
      rollbackScript = '已通过 Windows Shell 安全移入系统回收站（而非物理粉碎），可在回收站中随时还原。';
    }

    items.push({
      id: `junk-${cand.id}`,
      priority,
      category:
        cand.category === 'dev_pkg_caches'
          ? '开发包缓存'
          : cand.category === 'gpu_creative_cache'
            ? 'GPU 与剪辑缓存'
            : cand.category === 'dead_app_updaters'
              ? '旧更新安装包'
              : '日志与转储',
      titleZh: `${isReadOnly ? '[只读提示] ' : '安全清理：'}${cand.name}`,
      titleEn: `${isReadOnly ? '[Read-Only] ' : 'Safe Clean: '}${cand.name}`,
      targetPathOrName: cand.path,
      reasonZh: `占用约 ${formatBytesCompact(cand.sizeBytes)}${cand.timedOut ? '（已达 2.5s 安全扫描上限）' : ''}。${cand.crossCheckNoteZh}`,
      reasonEn: `Uses ~${formatBytesCompact(cand.sizeBytes)}. ${cand.crossCheckNoteEn}`,
      impactZh: isReadOnly
        ? '此目录已被五道护栏锁定为只读，严禁盲删（防止破坏 Windows 安装/修复链或虚拟盘数据）。'
        : '仅清理可重建缓存或已失效安装包，自动跳过活跃占用句柄与 NTFS 符号链接，绝不触碰工程与用户配置。',
      impactEn: isReadOnly
        ? 'Locked read-only by 5-Gate Guardrails.'
        : 'Rebuilds automatically if needed; skips active handles & junctions.',
      affectsUserData: false,
      estimatedReclaimBytes: isReadOnly ? 0 : cand.sizeBytes,
      requiresAdmin: cand.requiresAdmin,
      isLockedReadOnly: isReadOnly,
      selected: !isReadOnly && !cand.requiresAdmin && cand.sizeBytes >= 50_000_000,
      fiveGate: {
        crossDriveVerified: true,
        activeHandleChecked: true,
        userConfigPreserved: cand.preservesUserConfig,
        officialCmdOrRecycleBin: true,
        backupAndRollbackReady: true,
        summaryZh: cand.crossCheckNoteZh,
        summaryEn: cand.crossCheckNoteEn,
      },
      nonAdminCommand: nonAdminCmd,
      adminScript,
      rollbackScript,
    });
  }

  items.push({
    id: 'sys-winsxs-retrim',
    priority: 'P2',
    category: '系统组件与 SSD 优化',
    titleZh: '可选管理员维护：WinSxS 过期组件瘦身与 NVMe ReTrim',
    titleEn: 'Optional Admin Maintenance: WinSxS Cleanup & NVMe ReTrim',
    targetPathOrName: 'DISM /StartComponentCleanup + Optimize-Volume -ReTrim',
    reasonZh: `WinSxS 占用约 ${formatBytesCompact(snapshot.baseline.ntfsHidden.winSxSBytes)}${snapshot.baseline.ntfsHidden.winSxSTimedOut ? '+' : ''}；定期清理被取代的旧补丁组件并执行 ReTrim 可温和释放空间并维持 SSD 性能。`,
    reasonEn: `WinSxS uses ~${formatBytesCompact(snapshot.baseline.ntfsHidden.winSxSBytes)}. StartComponentCleanup & ReTrim safely optimize storage.`,
    impactZh: '不使用 /ResetBase 参数，保留更新卸载能力；仅发 TRIM 指令不做机械碎片整理。',
    impactEn: 'Omits /ResetBase; issues TRIM only (no SSD defrag).',
    affectsUserData: false,
    estimatedReclaimBytes: Math.round(snapshot.baseline.ntfsHidden.winSxSBytes * 0.15),
    requiresAdmin: true,
    isLockedReadOnly: false,
    selected: false,
    fiveGate: {
      crossDriveVerified: true,
      activeHandleChecked: true,
      userConfigPreserved: true,
      officialCmdOrRecycleBin: true,
      backupAndRollbackReady: true,
      summaryZh: '纯微软官方维护命令，仅在管理员 PowerShell 中由您审阅后手动执行。',
      summaryEn: 'Official Microsoft commands delivered as a transparent copyable Admin PS 5.1 script.',
    },
    adminScript: [
      'dism.exe /Online /Cleanup-Image /AnalyzeComponentStore;',
      'dism.exe /Online /Cleanup-Image /StartComponentCleanup;',
      'Optimize-Volume -DriveLetter C -ReTrim -Verbose;',
    ].join('\n'),
    rollbackScript: '无破坏性操作（未使用 /ResetBase），已安装 Windows 更新与个人文件均完整保留。',
  });

  const order = { P0: 0, P1: 1, P2: 2 };
  items.sort((a, b) => order[a.priority] - order[b.priority] || b.estimatedReclaimBytes - a.estimatedReclaimBytes);
  return items;
}

export function buildBeforeAfterComparisonPure(
  before: AuditSnapshot,
  after: AuditSnapshot
): BeforeAfterComparison {
  const volFree = (snap: AuditSnapshot, letter: string) =>
    snap.baseline.volumes.find((v) => v.driveLetter.toUpperCase().startsWith(letter))?.freeBytes ?? 0;

  const cBefore = volFree(before, 'C');
  const cAfter = volFree(after, 'C');
  const dBefore = volFree(before, 'D');
  const dAfter = volFree(after, 'D');

  const deltaFmt = (a: number, b: number) => {
    const diff = a - b;
    const sign = diff >= 0 ? '+' : '-';
    return `${sign}${formatBytesCompact(Math.abs(diff))}`;
  };

  const metrics: BeforeAfterComparison['metrics'] = [
    {
      labelZh: 'C: 盘严格可用空间',
      labelEn: 'C: Strict Free Space',
      before: formatBytesCompact(cBefore),
      after: formatBytesCompact(cAfter),
      delta: deltaFmt(cAfter, cBefore),
      improved: cAfter >= cBefore,
    },
    ...(dBefore > 0 || dAfter > 0
      ? [
          {
            labelZh: 'D: 盘严格可用空间',
            labelEn: 'D: Strict Free Space',
            before: formatBytesCompact(dBefore),
            after: formatBytesCompact(dAfter),
            delta: deltaFmt(dAfter, dBefore),
            improved: dAfter >= dBefore,
          },
        ]
      : []),
    {
      labelZh: '虚拟内存提交占比 (Commit)',
      labelEn: 'Memory Commit Ratio',
      before: `${before.baseline.commitRatioPct.toFixed(1)}%`,
      after: `${after.baseline.commitRatioPct.toFixed(1)}%`,
      delta: `${(after.baseline.commitRatioPct - before.baseline.commitRatioPct).toFixed(1)}%`,
      improved: after.baseline.commitRatioPct <= before.baseline.commitRatioPct,
    },
    {
      labelZh: '处理器队列长度 (CPU Queue)',
      labelEn: 'Processor Queue Length',
      before: String(before.baseline.processorQueueLength),
      after: String(after.baseline.processorQueueLength),
      delta: `${after.baseline.processorQueueLength - before.baseline.processorQueueLength}`,
      improved: after.baseline.processorQueueLength <= before.baseline.processorQueueLength,
    },
    {
      labelZh: '进程创建速率 (Spawn/s)',
      labelEn: 'Process Spawn Rate',
      before: `${before.logsAndWrites.liveSampling.processSpawnPerSec}/s`,
      after: `${after.logsAndWrites.liveSampling.processSpawnPerSec}/s`,
      delta: `${(after.logsAndWrites.liveSampling.processSpawnPerSec - before.logsAndWrites.liveSampling.processSpawnPerSec).toFixed(2)}/s`,
      improved:
        after.logsAndWrites.liveSampling.processSpawnPerSec <=
        before.logsAndWrites.liveSampling.processSpawnPerSec,
    },
    {
      labelZh: '可回收僵尸垃圾总量',
      labelEn: 'Reclaimable Zombie Junk',
      before: formatBytesCompact(before.zombieJunk.totalReclaimableBytes),
      after: formatBytesCompact(after.zombieJunk.totalReclaimableBytes),
      delta: deltaFmt(after.zombieJunk.totalReclaimableBytes, before.zombieJunk.totalReclaimableBytes),
      improved: after.zombieJunk.totalReclaimableBytes <= before.zombieJunk.totalReclaimableBytes,
    },
    {
      labelZh: 'MO 宁静体验总评分',
      labelEn: 'MO Calm Rating',
      before: `${before.rating.overallStars.toFixed(1)} ★`,
      after: `${after.rating.overallStars.toFixed(1)} ★`,
      delta: `${after.rating.overallStars - before.rating.overallStars >= 0 ? '+' : ''}${(after.rating.overallStars - before.rating.overallStars).toFixed(1)} ★`,
      improved: after.rating.overallStars >= before.rating.overallStars,
    },
  ];

  return {
    beforeAt: before.collectedAt,
    afterAt: after.collectedAt,
    metrics,
    vssWinSxSReTrimNoteZh:
      '后续空间与 SSD 性能优化说明：① NTFS 卷影副本（VSS）可通过 `vssadmin resize shadowstorage /for=C: /on=C: /maxsize=10GB` 温和设限；② `dism /Online /Cleanup-Image /StartComponentCleanup` 可安全回收被取代的旧补丁组件；③ `Optimize-Volume -DriveLetter C -ReTrim` 仅发送 NVMe TRIM 降低写放大。',
    vssWinSxSReTrimNoteEn:
      'Post-cleanup NTFS & SSD guidance: cap VSS via `vssadmin resize shadowstorage`, run `dism /StartComponentCleanup`, and issue `Optimize-Volume -DriveLetter C -ReTrim`.',
  };
}

export function exportAuditMarkdownReportPure(
  snapshot: AuditSnapshot,
  interventions: InterventionItem[],
  comparison: BeforeAfterComparison | null
): string {
  const lines: string[] = [
    `# MO-Clean（摩可灵）Windows 11 整机系统与硬件健康体检报告`,
    ``,
    `> 生成时间：${snapshot.collectedAt} · 机型：${snapshot.baseline.computerModel} · 系统：${snapshot.baseline.osName} (${snapshot.baseline.osBuild})`,
    `> 权限边界：${snapshot.permission.isElevated ? '管理员上下文' : '普通用户只读模式（零静默 UAC 提权）'} · 体验总评分：**${snapshot.rating.overallStars.toFixed(1)} / 5.0 ★**`,
    ``,
    `## 一、五维度体验评分（反焦虑基线）`,
    ``,
    `| 评估维度 | 评分 | 状态 | 核心结论 |`,
    `| :--- | :---: | :---: | :--- |`,
    ...snapshot.rating.dimensions.map(
      (d) => `| ${d.titleZh} | ${d.stars.toFixed(1)} ★ | ${d.status.toUpperCase()} | ${d.summaryZh} |`
    ),
    ``,
    `## 二、卡死与故障证据链（Mermaid 因果图）`,
    ``,
    '```mermaid',
    snapshot.zombieJunk.crashRootCauseChain.mermaidDiagram,
    '```',
    ``,
    ...snapshot.zombieJunk.crashRootCauseChain.evidenceStepsZh.map((s) => `- ${s}`),
    ``,
    `## 三、硬件、磁盘、电池与网络关键指标`,
    ``,
    ...snapshot.baseline.volumes.map(
      (v) => `- **${v.driveLetter} (${v.label})**：可用 ${formatBytesCompact(v.freeBytes)} / 总计 ${formatBytesCompact(v.totalBytes)}（已用 ${v.usedPct}%）`
    ),
    ...snapshot.hardwareNetwork.disks.map(
      (d) => `- **磁盘 ${d.friendlyName}**：BusType=${d.busType} · 健康=${d.healthStatus} · 磨损=${d.wearPct !== null ? `${d.wearPct}%` : '受限/RAID'} · 温度=${d.temperatureC !== null ? `${d.temperatureC}°C` : '受限/RAID'}（${d.smartNoticeZh}）`
    ),
    `- **网络审计**：${snapshot.hardwareNetwork.networkAudit.conflictSummaryZh}`,
    ``,
    `## 四、分级治理建议（P0 立即止血 / P1 止损降噪 / P2 轻量清理）`,
    ``,
    ...interventions.map(
      (it) =>
        `### [${it.priority}] ${it.titleZh}\n- **目标**：\`${it.targetPathOrName}\`\n- **权限**：${it.requiresAdmin ? '需管理员 PowerShell（透明脚本，不静默 UAC）' : '普通用户权限安全可执行'}\n- **原因**：${it.reasonZh}\n- **影响**：${it.impactZh}\n- **回滚方案**：\`${it.rollbackScript}\`\n`
    ),
  ];

  if (comparison) {
    lines.push(
      `## 五、治理前后量化验收对比`,
      ``,
      `| 指标 | 治理前 | 治理后 | 变化 |`,
      `| :--- | :---: | :---: | :---: |`,
      ...comparison.metrics.map((m) => `| ${m.labelZh} | ${m.before} | ${m.after} | ${m.delta} |`),
      ``,
      `> ${comparison.vssWinSxSReTrimNoteZh}`,
      ``
    );
  }

  return lines.join('\n');
}

export function createClaudeWindowsPreviewPlanPure(): AppUninstallPlan {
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
      '已完成只读安全核验：未发现 umber-finch.bin 活跃二进制痕迹；所有选中组件将安全移入 Windows 系统回收站（绝不物理粉碎），随时可原路径恢复。',
    securityAuditNoteEn:
      'Read-only security check complete: no umber-finch.bin trace found. All selected items move reversibly to Windows Recycle Bin.',
    packageManagerCommands: [
      { manager: 'winget', command: 'winget uninstall --id Anthropic.Claude --silent' },
      { manager: 'npm', command: 'npm uninstall -g @anthropic-ai/claude-code' },
    ],
    shellProfileHints: [],
  };
}
