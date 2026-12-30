import React, { useState } from 'react';
import {
  Activity,
  AlertTriangle,
  BatteryCharging,
  Cpu,
  HardDrive,
  Lock,
  Moon,
  Network,
  Shield,
  Trash2,
} from 'lucide-react';
import { formatBytesCompact } from '../../../shared/formatters';
import { t } from '../../i18n/translations';
import type { AppLanguage, AuditSnapshot, AuditSubTab } from '../../../shared/types';

interface AuditModulesViewProps {
  lang: AppLanguage;
  snapshot: AuditSnapshot | null;
  activeTab: AuditSubTab;
  onTabChange: (tab: AuditSubTab) => void;
}

export const AuditModulesView: React.FC<AuditModulesViewProps> = ({
  lang,
  snapshot,
  activeTab,
  onTabChange,
}) => {
  const [logSubView, setLogSubView] = useState<'writers' | 'events'>('writers');

  if (!snapshot) {
    return (
      <div className="glass-card" style={{ textAlign: 'center', padding: 36, color: 'var(--text-secondary)' }}>
        {t(lang, '请先在「体检总览」或「首次引导与授权」启动 6 阶段只读体检。', 'Run the 6-stage read-only audit first.')}
      </div>
    );
  }

  const tabs: { id: AuditSubTab; zh: string; en: string }[] = [
    { id: 'hardware', zh: '硬件、电池与网络', en: 'Hardware, Battery & Net' },
    { id: 'storage', zh: 'NTFS 空间与崩溃', en: 'NTFS Space & Crashes' },
    { id: 'logs', zh: '写盘取证与日志风暴', en: 'SSD Writes & Logs' },
    { id: 'startup', zh: '自启服务与凌晨时间线', en: 'Startup & Overnight' },
    { id: 'junk', zh: '根因链与僵尸垃圾', en: 'Root Cause & Junk' },
  ];

  const { baseline, logsAndWrites, startupOvernight, hardwareNetwork, zombieJunk } = snapshot;

  return (
    <div className="stack-lg">
      <div className="row-between">
        <div className="segmented">
          {tabs.map((tab) => (
            <button
              key={tab.id}
              type="button"
              className={activeTab === tab.id ? 'active' : ''}
              onClick={() => onTabChange(tab.id)}
            >
              {t(lang, tab.zh, tab.en)}
            </button>
          ))}
        </div>
        <span className="pill mono">{t(lang, `只读采集耗时 ${snapshot.durationSec}s`, `Read-only in ${snapshot.durationSec}s`)}</span>
      </div>

      {/* TAB 1: Hardware, NVMe SMART (RAID-aware), Battery, Security, Drivers & Network */}
      {activeTab === 'hardware' && (
        <div className="stack-md">
          <div className="glass-card stack-sm">
            <div className="row-between">
              <div className="row">
                <HardDrive size={17} color="var(--sky)" />
                <h3 style={{ fontSize: 14.5, fontWeight: 700 }}>{t(lang, 'NVMe SSD 健康度与 Intel RST RAID 兼容审计', 'NVMe SSD Health (Intel RST RAID Aware)')}</h3>
              </div>
              <span className="pill pill-emerald">{t(lang, `近 30 天磁盘告警：${hardwareNetwork.storageEvents30d.length} 条`, `30d Storage Warnings: ${hardwareNetwork.storageEvents30d.length}`)}</span>
            </div>
            <div className="grid-2">
              {hardwareNetwork.disks.map((d) => (
                <div key={d.friendlyName} className="glass-card-sub stack-sm">
                  <div className="row-between">
                    <strong>{d.friendlyName}</strong>
                    <span className={`pill ${d.healthStatus === 'Healthy' ? 'pill-emerald' : 'pill-coral'}`}>
                      {d.healthStatus} · {d.busType}
                    </span>
                  </div>
                  <div className="row-wrap mono" style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                    <span>{formatBytesCompact(d.sizeBytes)}</span>
                    <span>·</span>
                    <span>{t(lang, '磨损', 'Wear')}: {d.wearPct !== null ? `${d.wearPct}%` : 'RAID/受限'}</span>
                    <span>·</span>
                    <span>{t(lang, '温度', 'Temp')}: {d.temperatureC !== null ? `${d.temperatureC}°C` : 'RAID/受限'}</span>
                  </div>
                  <p style={{ fontSize: 11.8, color: 'var(--text-muted)' }}>
                    {t(lang, d.smartNoticeZh, d.smartNoticeEn)}
                  </p>
                </div>
              ))}
            </div>
            <div className="code-box">{hardwareNetwork.smartFallback.adminCommand}</div>
          </div>

          <div className="grid-2">
            {/* Battery & Thermal/GPU */}
            <div className="glass-card stack-sm">
              <div className="row">
                <BatteryCharging size={17} color="var(--emerald)" />
                <h3 style={{ fontSize: 14, fontWeight: 700 }}>{t(lang, '笔记本电池与双显卡散热基线', 'Laptop Battery & Dual-GPU Thermals')}</h3>
              </div>
              {hardwareNetwork.battery.present ? (
                <div className="glass-card-sub row-between">
                  <div>
                    <div style={{ fontWeight: 700, fontSize: 16, color: 'var(--emerald)' }}>
                      {hardwareNetwork.battery.healthPct !== null ? `${hardwareNetwork.battery.healthPct}%` : 'N/A'} {t(lang, '健康度', 'Health')}
                    </div>
                    <div className="mono" style={{ fontSize: 11.8, color: 'var(--text-secondary)' }}>
                      {hardwareNetwork.battery.fullChargeCapacityMwh} / {hardwareNetwork.battery.designCapacityMwh} mWh · {t(lang, '循环', 'Cycles')}: {hardwareNetwork.battery.cycleCount ?? 'N/A'}
                    </div>
                  </div>
                  <span className="pill pill-sky">{t(lang, `热节流 Event 37：${hardwareNetwork.thermalAndGpu.throttlingEvent37Count} 次`, `Throttle #37: ${hardwareNetwork.thermalAndGpu.throttlingEvent37Count}`)}</span>
                </div>
              ) : (
                <div className="glass-card-sub">{t(lang, '台式机或未检测到电池模块', 'Desktop / No Battery')}</div>
              )}
              {hardwareNetwork.thermalAndGpu.gpus.map((g) => (
                <div key={g.name} className="glass-card-sub row-between" style={{ fontSize: 12.2 }}>
                  <span className="row"><Cpu size={14} color="var(--sky)" /> <strong>{g.name}</strong></span>
                  <span className="mono" style={{ color: 'var(--text-secondary)' }}>{g.driverVersion}</span>
                </div>
              ))}
            </div>

            {/* Security & 3rd-Party Kernel Drivers */}
            <div className="glass-card stack-sm">
              <div className="row">
                <Shield size={17} color="var(--emerald)" />
                <h3 style={{ fontSize: 14, fontWeight: 700 }}>{t(lang, '安全基线与第三方内核驱动', 'Security Baseline & 3rd-Party Kernel Drivers')}</h3>
              </div>
              <div className="row-wrap">
                <span className={`pill ${hardwareNetwork.securityBaseline.defenderRealtimeEnabled ? 'pill-emerald' : 'pill-coral'}`}>
                  Defender: {hardwareNetwork.securityBaseline.defenderRealtimeEnabled ? 'Realtime ON' : 'Check'}
                </span>
                <span className={`pill ${hardwareNetwork.securityBaseline.secureBootEnabled ? 'pill-emerald' : 'pill-amber'}`}>
                  Secure Boot: {hardwareNetwork.securityBaseline.secureBootEnabled ? 'ON' : 'OFF/Unknown'}
                </span>
                <span className={`pill ${hardwareNetwork.securityBaseline.tpmReady ? 'pill-emerald' : 'pill-amber'}`}>
                  TPM 2.0: {hardwareNetwork.securityBaseline.tpmReady ? 'Ready' : 'Check'}
                </span>
                <span className="pill pill-sky">{hardwareNetwork.securityBaseline.vbsHvciStatus}</span>
              </div>
              <div className="stack-sm" style={{ gap: 6 }}>
                {hardwareNetwork.thirdPartyDrivers.map((drv) => (
                  <div key={drv.driverName} className="glass-card-sub row-between" style={{ fontSize: 12 }}>
                    <div>
                      <strong>{drv.driverName}</strong>{' '}
                      <span style={{ color: 'var(--text-secondary)' }}>({drv.provider})</span>
                      {drv.conflictNoteZh && (
                        <div style={{ fontSize: 11.3, color: 'var(--amber)' }}>
                          {t(lang, drv.conflictNoteZh, drv.conflictNoteEn || '')}
                        </div>
                      )}
                    </div>
                    <span className="pill mono">{drv.category}</span>
                  </div>
                ))}
              </div>
            </div>
          </div>

          {/* Network Metric & TUN Conflict Audit */}
          <div className="glass-card stack-sm">
            <div className="row-between">
              <div className="row">
                <Network size={17} color={hardwareNetwork.networkAudit.wifiBeatsEthernetConflict ? 'var(--amber)' : 'var(--emerald)'} />
                <h3 style={{ fontSize: 14, fontWeight: 700 }}>{t(lang, '网络路由跃点数与虚拟网卡冲突审计', 'Network Interface Metric & TUN Conflict Audit')}</h3>
              </div>
              {hardwareNetwork.networkAudit.wifiBeatsEthernetConflict && (
                <span className="pill pill-amber">{t(lang, '检测到 Wi-Fi 跃点高于有线网', 'Wi-Fi Outranks Ethernet')}</span>
              )}
            </div>
            <p style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
              {t(lang, hardwareNetwork.networkAudit.conflictSummaryZh, hardwareNetwork.networkAudit.conflictSummaryEn)}
            </p>
            <div className="grid-3">
              {hardwareNetwork.networkAudit.adapters.map((a) => (
                <div key={a.name} className="glass-card-sub stack-sm" style={{ gap: 4 }}>
                  <div className="row-between">
                    <strong>{a.name}</strong>
                    <span className="pill pill-sky mono">Metric {a.interfaceMetric}</span>
                  </div>
                  <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>{a.description}</div>
                  <div className="mono" style={{ fontSize: 11.2, color: 'var(--text-muted)' }}>
                    {a.linkSpeed} · DNS: {a.dnsServers.join(', ') || 'Auto'}
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}

      {/* TAB 2: Storage, NTFS Hidden Space, VSS Boundary & Crash Inventory */}
      {activeTab === 'storage' && (
        <div className="stack-md">
          <div className="grid-2">
            {baseline.volumes.map((v) => (
              <div key={v.driveLetter} className="glass-card stack-sm">
                <div className="row-between">
                  <strong>{v.driveLetter} ({v.label}) · {v.fileSystem}</strong>
                  <span className={`pill mono ${v.freeBytes < 40e9 ? 'pill-amber' : 'pill-emerald'}`}>
                    {t(lang, `可用 ${formatBytesCompact(v.freeBytes)}`, `${formatBytesCompact(v.freeBytes)} Free`)}
                  </span>
                </div>
                <div className="progress-track">
                  <div className="progress-fill" style={{ width: `${Math.min(100, v.usedPct)}%` }} />
                </div>
                <div className="row-between mono" style={{ fontSize: 11.8, color: 'var(--text-secondary)' }}>
                  <span>{t(lang, `已用 ${v.usedPct}%`, `${v.usedPct}% used`)}</span>
                  <span>{t(lang, `总容量 ${formatBytesCompact(v.totalBytes)}`, `Total ${formatBytesCompact(v.totalBytes)}`)}</span>
                </div>
              </div>
            ))}
          </div>

          <div className="glass-card stack-sm">
            <h3 style={{ fontSize: 14, fontWeight: 700 }}>{t(lang, 'NTFS 系统隐藏占位与卷影副本（VSS）边界', 'NTFS System Allocations & VSS Boundary')}</h3>
            <div className="grid-3">
              {[
                ['pagefile.sys (虚拟内存分页)', baseline.ntfsHidden.pagefileBytes],
                ['hiberfil.sys (S3/休眠镜像)', baseline.ntfsHidden.hiberfilBytes],
                ['$Recycle.Bin (系统回收站)', baseline.ntfsHidden.recycleBinBytes],
                ['SoftwareDistribution\\Download', baseline.ntfsHidden.softwareDistributionBytes],
                ['DeliveryOptimization 缓存', baseline.ntfsHidden.deliveryOptimizationBytes],
                [`WinSxS 组件存储${baseline.ntfsHidden.winSxSTimedOut ? ' (限时采样下限)' : ''}`, baseline.ntfsHidden.winSxSBytes],
              ].map(([label, size]) => (
                <div key={String(label)} className="glass-card-sub row-between">
                  <span style={{ fontSize: 12, color: 'var(--text-secondary)' }}>{label}</span>
                  <strong className="mono">{formatBytesCompact(Number(size))}</strong>
                </div>
              ))}
            </div>
            <div className="glass-card-sub stack-sm" style={{ borderColor: 'rgba(235,158,36,0.35)' }}>
              <div className="row">
                <Lock size={14} color="var(--amber)" />
                <strong style={{ fontSize: 12.5 }}>{t(lang, '卷影副本（VSS）与系统还原点权限边界', 'VSS Shadow Copies Permission Boundary')}</strong>
              </div>
              <p style={{ fontSize: 12, color: 'var(--text-secondary)' }}>{t(lang, baseline.vssInfo.noteZh, baseline.vssInfo.noteEn)}</p>
              <div className="code-box">{baseline.vssInfo.adminCommands.join('; ')}</div>
            </div>
          </div>

          <div className="glass-card stack-sm">
            <div className="row-between">
              <h3 style={{ fontSize: 14, fontWeight: 700 }}>{t(lang, '崩溃转储与近 30 天异常事件初筛', 'Crash Dumps & 30-Day Event Screening')}</h3>
              <span className="pill pill-sky mono">
                MEMORY.DMP {formatBytesCompact(baseline.crashInventory.memoryDmpBytes)} · Minidump {baseline.crashInventory.minidumpCount}
              </span>
            </div>
            <div className="stack-sm">
              {baseline.crashInventory.recentCrashEvents.length === 0 ? (
                <div className="glass-card-sub" style={{ color: 'var(--emerald)' }}>
                  {t(lang, '近 30 天未发现 Kernel-Power 41 / BugCheck 1001 / Display 4101 / OOM 2004 记录。', 'Zero critical crash events in the last 30 days.')}
                </div>
              ) : (
                baseline.crashInventory.recentCrashEvents.map((ev, i) => (
                  <div key={i} className="glass-card-sub stack-sm" style={{ gap: 4 }}>
                    <div className="row-between">
                      <span className="row">
                        <AlertTriangle size={13} color="var(--amber)" />
                        <strong>{ev.providerName}</strong>
                        <span className="pill pill-amber mono">Event {ev.eventId}</span>
                      </span>
                      <span className="mono" style={{ fontSize: 11.2, color: 'var(--text-muted)' }}>{ev.timeCreated.slice(0, 16).replace('T', ' ')}</span>
                    </div>
                    <p style={{ fontSize: 12, color: 'var(--text-secondary)' }}>{ev.message}</p>
                  </div>
                ))
              )}
            </div>
          </div>
        </div>
      )}

      {/* TAB 3: Redesigned SSD Write Forensics + Event Log Bursts + 4s Live Sampling */}
      {activeTab === 'logs' && (
        <div className="stack-md">
          <div className="glass-card stack-md">
            <div className="row-between">
              <div className="row">
                <Activity size={17} color="var(--emerald)" />
                <h3 style={{ fontSize: 15, fontWeight: 720 }}>{t(lang, 'SSD 写盘大户与实时采样取证', 'SSD Heavy Writers & Live Counter Forensics')}</h3>
              </div>
              <div className="segmented">
                <button type="button" className={logSubView === 'writers' ? 'active' : ''} onClick={() => setLogSubView('writers')}>
                  {t(lang, 'SSD 写盘排行', 'SSD Top Writers')}
                </button>
                <button type="button" className={logSubView === 'events' ? 'active' : ''} onClick={() => setLogSubView('events')}>
                  {t(lang, '事件日志刷屏源', 'Event Log Bursts')}
                </button>
              </div>
            </div>

            {/* 3 Clean KPI Overview Tiles (Parity with macOS v1.3.1 redesign) */}
            <div className="grid-3">
              <div className="glass-card-sub">
                <div style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>{t(lang, '4 秒实时写盘速率', '4s Live Disk Write')}</div>
                <div className="mono" style={{ fontSize: 20, fontWeight: 780, color: 'var(--sky)' }}>
                  {logsAndWrites.liveSampling.diskWriteMBs} MB/s
                </div>
                <div style={{ fontSize: 11.2, color: 'var(--text-secondary)' }}>
                  CPU Avg {logsAndWrites.liveSampling.avgCpuPct}% · Peak {logsAndWrites.liveSampling.peakCpuPct}%
                </div>
              </div>
              <div className="glass-card-sub">
                <div style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>{t(lang, '进程创建速率 (Spawn)', 'Process Spawn Rate')}</div>
                <div className="mono" style={{ fontSize: 20, fontWeight: 780, color: logsAndWrites.liveSampling.processSpawnPerSec >= 6 ? 'var(--coral)' : 'var(--emerald)' }}>
                  {logsAndWrites.liveSampling.processSpawnPerSec} / s
                </div>
                <div style={{ fontSize: 11.2, color: 'var(--text-secondary)' }}>
                  {logsAndWrites.liveSampling.suspiciousSpawnBursts.length > 0
                    ? logsAndWrites.liveSampling.suspiciousSpawnBursts.join(', ')
                    : t(lang, '未检测到高频拉起 cmd/powershell 风暴', 'No cmd/powershell spawn storm')}
                </div>
              </div>
              <div className="glass-card-sub">
                <div style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>{t(lang, '高频事件通道 / 膨胀日志', 'Noisy Channels / Bloated Logs')}</div>
                <div className="mono" style={{ fontSize: 20, fontWeight: 780, color: 'var(--amber)' }}>
                  {logsAndWrites.eventChannels.filter((c) => c.isBloated).length} / {logsAndWrites.bloatedLogFiles.length}
                </div>
                <div style={{ fontSize: 11.2, color: 'var(--text-secondary)' }}>
                  {t(lang, '支持 SRUM 管理员导出每日历史 I/O', 'SRUM admin export available for daily history')}
                </div>
              </div>
            </div>

            {logSubView === 'writers' ? (
              <div className="stack-sm">
                {(() => {
                  const maxW = Math.max(1, ...logsAndWrites.ssdTopWriters.map((w) => w.cumulativeWriteBytes));
                  return logsAndWrites.ssdTopWriters.map((w, idx) => (
                    <div key={`${w.processName}-${w.pid}`} className="glass-card-sub stack-sm" style={{ gap: 6 }}>
                      <div className="row-between">
                        <div className="row">
                          <span className="pill mono">#{idx + 1}</span>
                          <strong>{w.processName}</strong>
                          <span className="pill pill-amber">{t(lang, w.causeTagZh, w.causeTagEn)}</span>
                        </div>
                        <div className="row mono" style={{ fontSize: 12.2 }}>
                          <span style={{ color: 'var(--coral)', fontWeight: 700 }}>{formatBytesCompact(w.cumulativeWriteBytes)}</span>
                          <span style={{ color: 'var(--text-muted)' }}>· {w.liveWriteKBPerSec} KB/s</span>
                        </div>
                      </div>
                      <div className="progress-track" style={{ height: 5 }}>
                        <div className="progress-fill" style={{ width: `${Math.max(5, Math.round((w.cumulativeWriteBytes / maxW) * 100))}%` }} />
                      </div>
                    </div>
                  ));
                })()}
                <div className="code-box">{logsAndWrites.srumAdvisory.command}</div>
              </div>
            ) : (
              <div className="stack-sm">
                {logsAndWrites.topEventProviders.map((p, idx) => (
                  <div key={idx} className="glass-card-sub stack-sm" style={{ gap: 4 }}>
                    <div className="row-between">
                      <div className="row">
                        <strong>{p.providerName}</strong>
                        <span className="pill pill-amber mono">ID {p.eventId}</span>
                        <span className="pill mono">{p.channel}</span>
                      </div>
                      <span className="pill pill-coral mono">×{p.count}</span>
                    </div>
                    <p style={{ fontSize: 11.8, color: 'var(--text-secondary)' }}>{p.sampleMessage}</p>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      )}

      {/* TAB 4: Startup, Auto Services, Scheduled Tasks & Overnight 00:00~06:00 Timeline */}
      {activeTab === 'startup' && (
        <div className="stack-md">
          <div className="glass-card stack-sm">
            <div className="row-between">
              <div className="row">
                <Moon size={17} color="var(--sky)" />
                <h3 style={{ fontSize: 14.5, fontWeight: 700 }}>{t(lang, '凌晨 00:00~06:00 夜间唤醒时间线（近 7 天）', 'Overnight 00:00–06:00 Wake Timeline (7 Days)')}</h3>
              </div>
              <span className={`pill ${startupOvernight.overnightVerdict.suspiciousActivityDetected ? 'pill-coral' : 'pill-emerald'}`}>
                {startupOvernight.powerConfig.supportsS3 ? 'S3 Sleep + Hibernate' : 'S0 Modern Standby'}
              </span>
            </div>
            <p style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
              {t(lang, startupOvernight.overnightVerdict.summaryZh, startupOvernight.overnightVerdict.summaryEn)}
            </p>
            <div className="grid-3">
              {startupOvernight.overnightTimeline.map((b) => (
                <div key={b.hourLabel} className="glass-card-sub stack-sm" style={{ gap: 4 }}>
                  <div className="row-between">
                    <strong className="mono">{b.hourLabel}</strong>
                    <span className={`pill mono ${b.wakeCount > 0 ? 'pill-amber' : 'pill-emerald'}`}>
                      {t(lang, `唤醒 ${b.wakeCount}`, `Wake ${b.wakeCount}`)} · {t(lang, `睡眠 ${b.sleepCount}`, `Sleep ${b.sleepCount}`)}
                    </span>
                  </div>
                  <div style={{ fontSize: 11.2, color: 'var(--text-muted)' }}>
                    {b.notes.length > 0 ? b.notes[0] : t(lang, '安静休眠，无唤醒事件', 'Quiet — no wake activity')}
                  </div>
                </div>
              ))}
            </div>
          </div>

          <div className="grid-2">
            <div className="glass-card stack-sm">
              <h3 style={{ fontSize: 14, fontWeight: 700 }}>{t(lang, '第三方自动启动服务 & SCM 故障统计', '3rd-Party Auto Services & SCM Failures')}</h3>
              {startupOvernight.thirdPartyAutoServices.map((s) => (
                <div key={s.serviceName} className="glass-card-sub row-between">
                  <div>
                    <strong>{s.displayName}</strong>
                    <div className="mono" style={{ fontSize: 11.2, color: 'var(--text-muted)' }}>{s.serviceName} · {s.state}</div>
                  </div>
                  <span className={`pill mono ${s.scmFailures7d >= 2 ? 'pill-coral' : 'pill-emerald'}`}>
                    {s.scmFailures7d > 0 ? t(lang, `7d 崩溃 ${s.scmFailures7d} 次`, `${s.scmFailures7d} fails`) : 'Healthy'}
                  </span>
                </div>
              ))}
            </div>

            <div className="glass-card stack-sm">
              <h3 style={{ fontSize: 14, fontWeight: 700 }}>{t(lang, '第三方计划任务（异常退出 / 空壳检查）', '3rd-Party Scheduled Tasks')}</h3>
              {startupOvernight.scheduledTasks.map((tk) => (
                <div key={`${tk.taskPath}${tk.taskName}`} className="glass-card-sub row-between">
                  <div>
                    <strong>{tk.taskName}</strong>
                    <div style={{ fontSize: 11.3, color: 'var(--text-muted)' }}>
                      {tk.triggerSummary} {!tk.binaryExists && '· [可执行文件缺失]'}
                    </div>
                  </div>
                  <span className={`pill mono ${tk.lastResultCode !== 0 || !tk.binaryExists ? 'pill-amber' : 'pill-emerald'}`}>
                    {tk.lastResultCode === 0 && tk.binaryExists ? '0 (OK)' : `Exit ${tk.lastResultCode}`}
                  </span>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}

      {/* TAB 5: Crash Root-Cause Chain & 5-Category Timed Zombie Junk */}
      {activeTab === 'junk' && (
        <div className="stack-md">
          <div className="glass-card stack-sm">
            <h3 style={{ fontSize: 14.5, fontWeight: 700 }}>
              {t(lang, zombieJunk.crashRootCauseChain.headlineZh, zombieJunk.crashRootCauseChain.headlineEn)}
            </h3>
            <div className="stack-sm" style={{ gap: 4 }}>
              {zombieJunk.crashRootCauseChain.evidenceStepsZh.map((step, i) => (
                <div key={i} style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>• {t(lang, step, zombieJunk.crashRootCauseChain.evidenceStepsEn[i] || step)}</div>
              ))}
            </div>
            <div className="code-box">{zombieJunk.crashRootCauseChain.mermaidDiagram}</div>
          </div>

          <div className="glass-card stack-sm">
            <div className="row-between">
              <div className="row">
                <Trash2 size={16} color="var(--emerald)" />
                <h3 style={{ fontSize: 14.5, fontWeight: 700 }}>{t(lang, '5 大专项僵尸垃圾（2.5s 限时安全只读盘点）', '5-Category Timed Zombie Junk Inventory (Read-Only)')}</h3>
              </div>
              <span className="pill pill-emerald mono">
                {t(lang, `预计可安全回收 ${formatBytesCompact(zombieJunk.totalReclaimableBytes)}`, `Safe Reclaimable: ${formatBytesCompact(zombieJunk.totalReclaimableBytes)}`)}
              </span>
            </div>
            <div className="stack-sm">
              {zombieJunk.candidates.map((c) => (
                <div key={c.id} className="glass-card-sub row-between" style={{ gap: 14 }}>
                  <div className="stack-sm" style={{ gap: 3 }}>
                    <div className="row-wrap">
                      <strong>{c.name}</strong>
                      {c.isReadOnlyWarning && <span className="pill pill-coral">{t(lang, '只读锁定 · 严禁盲删', 'Read-Only Locked')}</span>}
                      {c.officialCleanCommand && <span className="pill pill-sky mono">{c.officialCleanCommand}</span>}
                    </div>
                    <div className="mono" style={{ fontSize: 11.3, color: 'var(--text-muted)' }}>{c.path}</div>
                    <div style={{ fontSize: 11.8, color: 'var(--text-secondary)' }}>{t(lang, c.crossCheckNoteZh, c.crossCheckNoteEn)}</div>
                  </div>
                  <strong className="mono" style={{ fontSize: 14, color: c.isReadOnlyWarning ? 'var(--amber)' : 'var(--emerald)' }}>
                    {formatBytesCompact(c.sizeBytes)}
                  </strong>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
