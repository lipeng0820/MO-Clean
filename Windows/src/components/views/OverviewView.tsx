import React from 'react';
import {
  ArrowRight,
  Cpu,
  HardDrive,
  Play,
  SlidersHorizontal,
  Star,
} from 'lucide-react';
import { formatBytesCompact } from '../../../shared/formatters';
import { t } from '../../i18n/translations';
import type {
  AppLanguage,
  AuditSnapshot,
  MOSection,
  UserIntentProfile,
} from '../../../shared/types';

interface OverviewViewProps {
  lang: AppLanguage;
  snapshot: AuditSnapshot | null;
  intent: UserIntentProfile;
  onChangeIntent: (next: UserIntentProfile) => void;
  isAuditing: boolean;
  auditProgress: number;
  auditPhaseText: string;
  onRunAudit: () => void;
  onNavigate: (s: MOSection) => void;
}

export const OverviewView: React.FC<OverviewViewProps> = ({
  lang,
  snapshot,
  intent,
  onChangeIntent,
  isAuditing,
  auditProgress,
  auditPhaseText,
  onRunAudit,
  onNavigate,
}) => {
  if (!snapshot) {
    return (
      <div className="glass-card stack-md" style={{ alignItems: 'center', textAlign: 'center', padding: 42 }}>
        <Star size={36} color="var(--gold)" />
        <h2 style={{ fontSize: 18, fontWeight: 750 }}>
          {t(lang, '尚未执行 Windows 11 六阶段只读体检', 'No Windows 11 Read-Only Audit Yet')}
        </h2>
        <p style={{ color: 'var(--text-secondary)', maxWidth: 520 }}>
          {t(
            lang,
            '点击下方按钮启动 6 阶段低开销只读采样：覆盖双 NVMe 空间真相、高频写盘、凌晨唤醒时间线、RAID 兼容硬件基线与 5 大类僵尸垃圾。',
            'Start the 6-stage Safe-Mode read-only audit covering NTFS space truth, SSD heavy writers, 00:00-06:00 wake timeline, RAID-aware hardware & zombie caches.'
          )}
        </p>
        <button type="button" className="btn btn-primary" disabled={isAuditing} onClick={onRunAudit}>
          <Play size={14} />
          {isAuditing ? auditPhaseText : t(lang, '立即开始 6 阶段只读体检', 'Run 6-Stage Read-Only Audit')}
        </button>
      </div>
    );
  }

  const { rating, baseline } = snapshot;

  return (
    <div className="stack-lg">
      {isAuditing && (
        <div className="glass-card stack-sm">
          <div className="row-between">
            <strong style={{ fontSize: 13 }}>{auditPhaseText}</strong>
            <span className="mono" style={{ color: 'var(--sky)' }}>{Math.round(auditProgress * 100)}%</span>
          </div>
          <div className="progress-track">
            <div className="progress-fill" style={{ width: `${Math.round(auditProgress * 100)}%` }} />
          </div>
        </div>
      )}

      {/* Anti-Anxiety Calm Rating Hero */}
      <div className="glass-card row-between" style={{ gap: 20, alignItems: 'center' }}>
        <div className="row" style={{ gap: 20 }}>
          <div
            style={{
              width: 108,
              height: 108,
              borderRadius: 24,
              background: 'linear-gradient(145deg, rgba(245,173,31,0.18), rgba(31,186,138,0.14))',
              border: '1px solid rgba(245,173,31,0.38)',
              display: 'flex',
              flexDirection: 'column',
              alignItems: 'center',
              justifyContent: 'center',
              flexShrink: 0,
            }}
          >
            <div className="mono" style={{ fontSize: 32, fontWeight: 800, color: 'var(--gold)', lineHeight: 1 }}>
              {rating.overallStars.toFixed(1)}
            </div>
            <div className="row" style={{ gap: 2, marginTop: 4 }}>
              {[1, 2, 3, 4, 5].map((n) => (
                <Star
                  key={n}
                  size={12}
                  color="var(--gold)"
                  fill={rating.overallStars >= n - 0.25 ? 'var(--gold)' : 'transparent'}
                />
              ))}
            </div>
          </div>

          <div className="stack-sm">
            <div className="row-wrap">
              <h2 style={{ fontSize: 18, fontWeight: 760 }}>{t(lang, rating.headlineZh, rating.headlineEn)}</h2>
              <span className="pill pill-sky">{baseline.computerModel}</span>
              <span className="pill mono">{baseline.osBuild}</span>
            </div>
            <p style={{ fontSize: 13, color: 'var(--text-secondary)' }}>
              {t(lang, rating.gapSummaryZh, rating.gapSummaryEn)}
            </p>
            <div className="row-wrap" style={{ fontSize: 12, color: 'var(--text-muted)' }}>
              <span className="row" style={{ gap: 4 }}>
                <Cpu size={13} /> {baseline.cpuName} ({baseline.cpuCores}C/{baseline.cpuThreads}T)
              </span>
              <span>·</span>
              <span>
                RAM {formatBytesCompact(baseline.ramAvailableBytes)} / {formatBytesCompact(baseline.ramTotalBytes)} · Commit {baseline.commitRatioPct}%
              </span>
              <span>·</span>
              <span className="row" style={{ gap: 4 }}>
                <HardDrive size={13} />
                {baseline.volumes.map((v) => `${v.driveLetter} ${formatBytesCompact(v.freeBytes)} 可用`).join(' / ')}
              </span>
            </div>
          </div>
        </div>

        <div className="stack-sm">
          <button type="button" className="btn btn-primary" onClick={() => onNavigate('workbench')}>
            {t(lang, '前往安全干预工作台', 'Open Safe Workbench')}
            <ArrowRight size={14} />
          </button>
          <button type="button" className="btn" onClick={() => onNavigate('aiForensics')}>
            {t(lang, '启动 AI 深度根因诊断', 'Run AI Root-Cause Diagnosis')}
          </button>
        </div>
      </div>

      {/* 5 Clinical Dimensions */}
      <div className="grid-5">
        {rating.dimensions.map((d) => {
          const pillCls =
            d.status === 'calm' ? 'pill-emerald' : d.status === 'watch' ? 'pill-amber' : 'pill-coral';
          return (
            <div
              key={d.id}
              className="glass-card stack-sm"
              style={{ cursor: 'pointer' }}
              onClick={() => onNavigate('audit')}
            >
              <div className="row-between">
                <span className={`pill ${pillCls} mono`}>{d.stars.toFixed(1)} ★</span>
              </div>
              <div style={{ fontWeight: 700, fontSize: 13.5 }}>{t(lang, d.titleZh, d.titleEn)}</div>
              <p style={{ fontSize: 11.8, color: 'var(--text-secondary)', lineHeight: 1.48 }}>
                {t(lang, d.summaryZh, d.summaryEn)}
              </p>
            </div>
          );
        })}
      </div>

      {/* User Intent Profile (Anti-Anxiety Calibration) */}
      <div className="glass-card stack-sm">
        <div className="row">
          <SlidersHorizontal size={15} color="var(--emerald)" />
          <h3 style={{ fontSize: 13.5, fontWeight: 700 }}>
            {t(lang, '个人使用习惯校准（减少对正常开发/剪辑/远控工具的无效焦虑提示）', 'Workload Calibration (Suppresses False Anxiety for Normal Tools)')}
          </h3>
        </div>
        <div className="row-wrap">
          {(
            [
              ['isDeveloper', '开发工作流 (Scoop / uv / npm / WSL)', 'Developer (Scoop / uv / npm / WSL)'],
              ['isCreativeEditor', '视频剪辑与设计 (剪映 / Adobe)', 'Creative Editor (CapCut / Adobe)'],
              ['isHeavyGamer', '游戏跨盘库 (Steam / D: 盘)', 'Gaming Libraries (Steam / D: Drive)'],
              ['usesRemoteControlOrProxy', '常规使用远控与代理 (向日葵 / Meta Tunnel)', 'Remote Control & Proxy (Sunlogin / TUN)'],
            ] as const
          ).map(([key, zh, en]) => (
            <label
              key={key}
              className="pill"
              style={{
                cursor: 'pointer',
                padding: '6px 12px',
                borderColor: intent[key] ? 'var(--emerald)' : 'var(--glass-border)',
                color: intent[key] ? 'var(--text-primary)' : 'var(--text-secondary)',
              }}
            >
              <input
                type="checkbox"
                checked={intent[key]}
                onChange={(e) => onChangeIntent({ ...intent, [key]: e.target.checked })}
                style={{ accentColor: 'var(--emerald)' }}
              />
              <span>{t(lang, zh, en)}</span>
            </label>
          ))}
        </div>
      </div>
    </div>
  );
};
