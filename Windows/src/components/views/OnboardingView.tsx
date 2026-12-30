import React, { useState } from 'react';
import {
  CheckCircle2,
  Copy,
  Lock,
  Play,
  ShieldAlert,
  ShieldCheck,
  Terminal,
} from 'lucide-react';
import { MOEmblem } from '../common/MOEmblem';
import { t } from '../../i18n/translations';
import type { AppLanguage, PermissionBoundaryInfo } from '../../../shared/types';

interface OnboardingViewProps {
  lang: AppLanguage;
  permission: PermissionBoundaryInfo | null;
  isAuditing: boolean;
  onStartAudit: () => void;
  onGoToAI: () => void;
}

export const OnboardingView: React.FC<OnboardingViewProps> = ({
  lang,
  permission,
  isAuditing,
  onStartAudit,
  onGoToAI,
}) => {
  const [copiedCmd, setCopiedCmd] = useState<string | null>(null);

  const copyText = (cmd: string) => {
    navigator.clipboard?.writeText(cmd);
    setCopiedCmd(cmd);
    setTimeout(() => setCopiedCmd(null), 1800);
  };

  return (
    <div className="stack-lg">
      {/* Hero Banner */}
      <div className="glass-card row-between" style={{ gap: 20 }}>
        <div className="row" style={{ gap: 16 }}>
          <MOEmblem size={56} interactive />
          <div className="stack-sm" style={{ gap: 4 }}>
            <div className="row-wrap">
              <h1 style={{ fontSize: 20, fontWeight: 780 }}>
                {t(lang, 'MO-Clean（摩可灵）· Windows 11 宁静健康审计', 'MO-Clean · Calm Windows 11 Forensics')}
              </h1>
              <span className="pill pill-emerald">
                {permission?.isElevated
                  ? t(lang, '当前：管理员上下文', 'Current: Administrator')
                  : t(lang, '当前：普通用户只读模式（零静默 UAC）', 'Standard User · Zero Silent UAC')}
              </span>
            </div>
            <p style={{ color: 'var(--text-secondary)', fontSize: 13 }}>
              {t(
                lang,
                '严格遵循 Windows 11 四条安全铁律与 6 阶段低开销只读方案：先确认方案与权限边界，后只读采集，获你逐项确认后再执行可回滚治理。',
                'Follows the 4 Safety Iron Laws & 6-Stage PowerShell 5.1 Safe-Mode Audit: review boundaries first, read-only scan second, explicit approval before any reversible change.'
              )}
            </p>
          </div>
        </div>

        <div className="row">
          <button type="button" className="btn" onClick={onGoToAI}>
            {t(lang, '配置 AI 引擎', 'Configure AI')}
          </button>
          <button type="button" className="btn btn-primary" disabled={isAuditing} onClick={onStartAudit}>
            <Play size={14} />
            {isAuditing
              ? t(lang, '正在执行 6 阶段只读体检…', 'Running 6-Stage Audit…')
              : t(lang, '确认方案并开始只读体检', 'Approve & Start Read-Only Audit')}
          </button>
        </div>
      </div>

      {/* Four Iron Laws */}
      <div className="grid-2">
        <div className="glass-card stack-sm">
          <div className="row">
            <ShieldCheck size={17} color="var(--emerald)" />
            <h2 style={{ fontSize: 14.5, fontWeight: 700 }}>
              {t(lang, '四条安全铁律（已编入执行引擎底层）', 'Four Safety Iron Laws (Enforced in Engine)')}
            </h2>
          </div>
          <div className="stack-sm" style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
            <div className="glass-card-sub">
              <strong style={{ color: 'var(--text-primary)' }}>1. {t(lang, '先出方案，后只读，审批再改', 'Plan First, Read-Only Scan, Approve Before Mutating')}</strong>
              <p>{t(lang, '体检全程严格只读，绝不删改文件、绝不终止进程、绝不调用 Start-Process -Verb RunAs 静默弹窗提权。', 'Zero file writes, zero process kills, zero silent UAC elevation during audit.')}</p>
            </div>
            <div className="glass-card-sub">
              <strong style={{ color: 'var(--text-primary)' }}>2. {t(lang, 'PowerShell 5.1 兼容 & 防卡死底线', 'PowerShell 5.1 Safe-Mode & Anti-Freeze Bounds')}</strong>
              <p>{t(lang, '禁用 && / ||，统一用分号 ; 检查 $LASTEXITCODE；严禁无上限全盘递归、无窗事件导出或 chkdsk /f /r；单目录 2.5 秒硬超时 + 4 秒短时性能采样。', 'Strict PS 5.1 syntax, bounded Get-WinEvent, 2.5s folder caps, 4s Get-Counter sampling.')}</p>
            </div>
            <div className="glass-card-sub">
              <strong style={{ color: 'var(--text-primary)' }}>3. {t(lang, '五道本地关联预检 & 停用前自动备份', '5-Gate Cross-Drive Pre-Flight & backup_YYYYMMDD\\')}</strong>
              <p>{t(lang, '跨 C:/D:/注册表/Appx 核验已装应用；保护 User/config/rules/mcp/saves 与 NTFS 符号链接；停用服务/任务前必先备份至 backup_YYYYMMDD\\。', 'Cross-checks all drives & Registry; preserves user configs & junctions; exports backups first.')}</p>
            </div>
            <div className="glass-card-sub">
              <strong style={{ color: 'var(--text-primary)' }}>4. {t(lang, '绝不盲目挪动你的个人大文件', 'Never Moves Your Personal Documents or Media')}</strong>
              <p>{t(lang, '不触碰文档、桌面、下载、照片视频或工程源码；仅聚焦 VSS/WinSxS 提示、转储日志、GPU/剪辑缓存与可重建开发缓存。', 'Focuses exclusively on rebuildable caches, dumps, logs & verified obsolete installers.')}</p>
            </div>
          </div>
        </div>

        {/* Permission Boundary Split */}
        <div className="glass-card stack-md">
          <div className="row-between">
            <div className="row">
              <Lock size={17} color="var(--sky)" />
              <h2 style={{ fontSize: 14.5, fontWeight: 700 }}>
                {t(lang, '权限边界清晰透明', 'Transparent Permission Boundary')}
              </h2>
            </div>
            <span className="pill pill-sky mono">PS {permission?.powerShellVersion || '5.1'}</span>
          </div>

          <div className="stack-sm">
            <div style={{ fontSize: 12, fontWeight: 700, color: 'var(--emerald)' }}>
              {t(lang, '✓ 当前普通用户权限即可完整采集（无需 UAC）', '✓ Available Immediately in Standard User Mode (No UAC)')}
            </div>
            <div className="stack-sm" style={{ gap: 5 }}>
              {(permission?.standardCapabilities ?? []).map((cap, i) => (
                <div key={i} className="row" style={{ fontSize: 12.2, color: 'var(--text-secondary)', alignItems: 'flex-start' }}>
                  <CheckCircle2 size={14} color="var(--emerald)" style={{ marginTop: 2, flexShrink: 0 }} />
                  <span>{cap}</span>
                </div>
              ))}
            </div>
          </div>

          <div className="stack-sm">
            <div style={{ fontSize: 12, fontWeight: 700, color: 'var(--amber)' }}>
              {t(lang, '⚑ 需管理员补充采集 / 干预（提供透明可复制脚本，不静默提权）', '⚑ Optional Admin-Only Scope (Copyable Scripts, Never Silent UAC)')}
            </div>
            <div className="stack-sm" style={{ gap: 5 }}>
              {(permission?.adminOptionalCapabilities ?? []).map((cap, i) => (
                <div key={i} className="row" style={{ fontSize: 12.2, color: 'var(--text-secondary)', alignItems: 'flex-start' }}>
                  <ShieldAlert size={14} color="var(--amber)" style={{ marginTop: 2, flexShrink: 0 }} />
                  <span>{cap}</span>
                </div>
              ))}
            </div>
          </div>
        </div>
      </div>

      {/* Transparent Read-Only Admin Supplement Commands */}
      <div className="glass-card stack-sm">
        <div className="row">
          <Terminal size={16} color="var(--sky)" />
          <h3 style={{ fontSize: 14, fontWeight: 700 }}>
            {t(lang, '可选管理员只读补充采集命令（VSS / 防休眠锁 / SRUM 历史写盘）', 'Optional Read-Only Admin Commands (VSS / Wake Requests / SRUM)')}
          </h3>
        </div>
        <div className="grid-3">
          {(permission?.adminReadOnlyCommands ?? []).map((item) => (
            <div key={item.command} className="glass-card-sub stack-sm">
              <div className="row-between">
                <strong style={{ fontSize: 12.2 }}>{t(lang, item.labelZh, item.labelEn)}</strong>
                <button
                  type="button"
                  className="btn btn-sm"
                  onClick={() => copyText(item.command)}
                >
                  <Copy size={12} />
                  {copiedCmd === item.command ? t(lang, '已复制', 'Copied') : t(lang, '复制', 'Copy')}
                </button>
              </div>
              <div className="code-box">{item.command}</div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
};
