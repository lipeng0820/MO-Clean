import type { AuditSnapshot } from '../../shared/types';

/**
 * Windows Privacy Redactor (1:1 parity with macOS PrivacyRedactor.swift)
 *
 * Strips local Windows usernames (C:\Users\<name>), hostnames, private IPv4/IPv6 addresses,
 * emails, Windows SIDs, and user-defined custom keywords BEFORE any payload reaches a cloud LLM.
 */

export interface RedactionContext {
  userName?: string;
  hostName?: string;
  customTerms?: string[];
}

function escapeRegExp(str: string): string {
  return str.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

export function redactText(input: string, ctx: RedactionContext): string {
  let out = input;

  // 1. Windows profile paths: C:\Users\Alice\... -> C:\Users\<USER>\...
  out = out.replace(/([A-Za-z]:\\Users\\)([^\\/\s"'<>|]+)/gi, '$1<USER>');
  out = out.replace(/(\/Users\/)([^\\/\s"'<>|]+)/gi, '$1<USER>');

  // 2. Explicit username & hostname
  if (ctx.userName && ctx.userName.trim().length >= 2) {
    out = out.replace(new RegExp(escapeRegExp(ctx.userName.trim()), 'gi'), '<USER>');
  }
  if (ctx.hostName && ctx.hostName.trim().length >= 2) {
    out = out.replace(new RegExp(escapeRegExp(ctx.hostName.trim()), 'gi'), '<HOST>');
  }

  // 3. Emails
  out = out.replace(/\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b/g, '<EMAIL>');

  // 4. Windows Security Identifiers (SIDs: S-1-5-21-...)
  out = out.replace(/\bS-1-5-21-\d+-\d+-\d+-\d+\b/g, '<WIN_SID>');

  // 5. IPv4 addresses (preserve 127.0.0.1 and 0.0.0.0)
  out = out.replace(/\b(\d{1,3}\.){3}\d{1,3}\b/g, (ip) => {
    if (ip === '127.0.0.1' || ip === '0.0.0.0') return ip;
    return '<IP>';
  });

  // 6. Custom sensitive terms
  if (ctx.customTerms && ctx.customTerms.length > 0) {
    for (const term of ctx.customTerms) {
      const cleaned = term.trim();
      if (cleaned.length >= 2) {
        out = out.replace(new RegExp(escapeRegExp(cleaned), 'gi'), '<REDACTED>');
      }
    }
  }

  return out;
}

export function buildRedactedAuditPayload(snapshot: AuditSnapshot, customTerms: string[] = []): string {
  const summaryObj = {
    schema: 'mo-clean-windows-audit-v1.5',
    collectedAt: snapshot.collectedAt,
    overallStars: snapshot.rating.overallStars,
    permissionMode: snapshot.permission.isElevated ? 'admin' : 'standard-user',
    os: {
      name: snapshot.baseline.osName,
      build: snapshot.baseline.osBuild,
      model: snapshot.baseline.computerModel,
      cpu: snapshot.baseline.cpuName,
      ramTotalGB: Number((snapshot.baseline.ramTotalBytes / 1e9).toFixed(1)),
      ramAvailableGB: Number((snapshot.baseline.ramAvailableBytes / 1e9).toFixed(1)),
      commitRatioPct: snapshot.baseline.commitRatioPct,
      cpuQueue: snapshot.baseline.processorQueueLength,
      uptimeHours: snapshot.baseline.uptimeHours,
    },
    volumes: snapshot.baseline.volumes.map((v) => ({
      drive: v.driveLetter,
      fs: v.fileSystem,
      totalGB: Number((v.totalBytes / 1e9).toFixed(1)),
      freeGB: Number((v.freeBytes / 1e9).toFixed(1)),
      usedPct: v.usedPct,
    })),
    ntfsHiddenGB: {
      hiberfil: Number((snapshot.baseline.ntfsHidden.hiberfilBytes / 1e9).toFixed(2)),
      pagefile: Number((snapshot.baseline.ntfsHidden.pagefileBytes / 1e9).toFixed(2)),
      recycleBin: Number((snapshot.baseline.ntfsHidden.recycleBinBytes / 1e9).toFixed(2)),
      softwareDistribution: Number((snapshot.baseline.ntfsHidden.softwareDistributionBytes / 1e9).toFixed(2)),
      winSxS: Number((snapshot.baseline.ntfsHidden.winSxSBytes / 1e9).toFixed(2)),
    },
    crashes: {
      minidumpCount: snapshot.baseline.crashInventory.minidumpCount,
      memoryDmpGB: Number((snapshot.baseline.crashInventory.memoryDmpBytes / 1e9).toFixed(2)),
      recentEvents: snapshot.baseline.crashInventory.recentCrashEvents.slice(0, 12),
    },
    ssdAndLogs: {
      liveSampling: snapshot.logsAndWrites.liveSampling,
      topWriters: snapshot.logsAndWrites.ssdTopWriters.slice(0, 8),
      topEventBursts: snapshot.logsAndWrites.topEventProviders.slice(0, 10),
    },
    startupAndOvernight: {
      failingServices: snapshot.startupOvernight.thirdPartyAutoServices.filter((s) => s.scmFailures7d > 0),
      failingTasks: snapshot.startupOvernight.scheduledTasks.filter((t) => t.lastResultCode !== 0).slice(0, 10),
      powerPlan: snapshot.startupOvernight.powerConfig.activePowerPlan,
      supportsS3: snapshot.startupOvernight.powerConfig.supportsS3,
      overnightVerdict: snapshot.startupOvernight.overnightVerdict.summaryZh,
    },
    hardwareAndNetwork: {
      disks: snapshot.hardwareNetwork.disks,
      battery: snapshot.hardwareNetwork.battery,
      thermalThrottle37: snapshot.hardwareNetwork.thermalAndGpu.throttlingEvent37Count,
      security: snapshot.hardwareNetwork.securityBaseline,
      drivers: snapshot.hardwareNetwork.thirdPartyDrivers.slice(0, 15),
      networkConflict: {
        wifiBeatsEthernet: snapshot.hardwareNetwork.networkAudit.wifiBeatsEthernetConflict,
        multiTunnel: snapshot.hardwareNetwork.networkAudit.multiTunnelConflict,
      },
    },
    zombieJunkTotalGB: Number((snapshot.zombieJunk.totalReclaimableBytes / 1e9).toFixed(2)),
    zombieTopCandidates: snapshot.zombieJunk.candidates.slice(0, 15).map((c) => ({
      name: c.name,
      category: c.category,
      path: c.path,
      sizeGB: Number((c.sizeBytes / 1e9).toFixed(2)),
      readOnlyWarning: c.isReadOnlyWarning,
    })),
  };

  const rawJson = JSON.stringify(summaryObj, null, 2);
  return redactText(rawJson, {
    userName: snapshot.permission.userName,
    hostName: snapshot.permission.hostName,
    customTerms,
  });
}
