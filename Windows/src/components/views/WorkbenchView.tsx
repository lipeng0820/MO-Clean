import React, { useState } from 'react';
import {
  Bot,
  CheckCircle2,
  Copy,
  Lock,
  Play,
  ShieldCheck,
  Square,
  Terminal,
  Wrench,
} from 'lucide-react';
import { MarkdownView } from '../common/MarkdownView';
import { formatBytesCompact } from '../../../shared/formatters';
import { t } from '../../i18n/translations';
import type { AppLanguage, InterventionItem } from '../../../shared/types';

interface WorkbenchViewProps {
  lang: AppLanguage;
  interventions: InterventionItem[];
  isExecuting: boolean;
  liveConsoleLines: string[];
  askingItemId: string | null;
  onToggleSelect: (id: string) => void;
  onAskAI: (item: InterventionItem) => Promise<void>;
  onExecuteSelectedNonAdmin: () => Promise<void>;
  onCancelExecution: () => void;
}

export const WorkbenchView: React.FC<WorkbenchViewProps> = ({
  lang,
  interventions,
  isExecuting,
  liveConsoleLines,
  askingItemId,
  onToggleSelect,
  onAskAI,
  onExecuteSelectedNonAdmin,
  onCancelExecution,
}) => {
  const [copiedKey, setCopiedKey] = useState<string | null>(null);

  const copyScript = (key: string, text: string) => {
    navigator.clipboard?.writeText(text);
    setCopiedKey(key);
    setTimeout(() => setCopiedKey(null), 1600);
  };

  const selectedNonAdmin = interventions.filter((i) => i.selected && !i.requiresAdmin && !i.isLockedReadOnly);
  const selectedBytes = selectedNonAdmin.reduce((a, b) => a + b.estimatedReclaimBytes, 0);

  if (interventions.length === 0) {
    return (
      <div className="glass-card" style={{ textAlign: 'center', padding: 36, color: 'var(--text-secondary)' }}>
        {t(lang, '请先执行 6 阶段只读体检，生成 P0/P1/P2 审批清单。', 'Run the 6-stage read-only audit first to generate P0/P1/P2 actions.')}
      </div>
    );
  }

  return (
    <div className="stack-lg">
      {/* Top Action Header */}
      <div className="glass-card row-between" style={{ flexWrap: 'wrap', gap: 12 }}>
        <div className="row">
          <Wrench size={19} color="var(--emerald)" />
          <div>
            <h2 style={{ fontSize: 15.5, fontWeight: 720 }}>
              {t(lang, '安全干预工作台（P0 立即止血 · P1 止损降噪 · P2 轻量清理）', 'Safe Remediation Workbench (P0 / P1 / P2)')}
            </h2>
            <p style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
              {t(
                lang,
                '普通权限项自动备份后应用内执行；需管理员项严禁静默 UAC，透明交付 PowerShell 5.1 脚本与完整回滚命令供你审阅执行。',
                'Non-admin items run safely after auto-backup; Admin items never trigger silent UAC — copy transparent PS 5.1 + rollback scripts.'
              )}
            </p>
          </div>
        </div>

        <div className="row">
          {isExecuting ? (
            <button type="button" className="btn btn-danger" onClick={onCancelExecution}>
              <Square size={13} /> {t(lang, '立即中断 (Ctrl-C)', 'Abort Now')}
            </button>
          ) : (
            <button
              type="button"
              className="btn btn-primary"
              disabled={selectedNonAdmin.length === 0}
              onClick={onExecuteSelectedNonAdmin}
            >
              <Play size={14} />
              {t(
                lang,
                `执行已选普通权限项 (${selectedNonAdmin.length} 项 · ${formatBytesCompact(selectedBytes)})`,
                `Run Selected Non-Admin (${selectedNonAdmin.length} · ${formatBytesCompact(selectedBytes)})`
              )}
            </button>
          )}
        </div>
      </div>

      {/* Live Streaming Execution Console */}
      {liveConsoleLines.length > 0 && (
        <div className="glass-card stack-sm">
          <div className="row">
            <Terminal size={15} color="var(--sky)" />
            <strong style={{ fontSize: 13 }}>{t(lang, '实时执行控制台（可随时中断）', 'Live Interruptible Execution Console')}</strong>
          </div>
          <div className="code-box" style={{ maxHeight: 160, overflowY: 'auto' }}>
            {liveConsoleLines.join('\n')}
          </div>
        </div>
      )}

      {/* Interventions Cards */}
      <div className="stack-md">
        {interventions.map((item) => {
          const prioCls =
            item.priority === 'P0' ? 'pill-coral' : item.priority === 'P1' ? 'pill-amber' : 'pill-sky';
          return (
            <div key={item.id} className="glass-card stack-sm">
              <div className="row-between" style={{ alignItems: 'flex-start', gap: 14 }}>
                <label className="row" style={{ alignItems: 'flex-start', cursor: item.isLockedReadOnly || item.requiresAdmin ? 'default' : 'pointer', flex: 1 }}>
                  <input
                    type="checkbox"
                    disabled={item.isLockedReadOnly || item.requiresAdmin}
                    checked={item.selected}
                    onChange={() => onToggleSelect(item.id)}
                    style={{ marginTop: 4, accentColor: 'var(--emerald)' }}
                  />
                  <div className="stack-sm" style={{ gap: 5, flex: 1 }}>
                    <div className="row-wrap">
                      <span className={`pill ${prioCls} mono`}>{item.priority}</span>
                      <span className="pill">{item.category}</span>
                      <strong style={{ fontSize: 14 }}>{t(lang, item.titleZh, item.titleEn)}</strong>
                      {item.requiresAdmin && (
                        <span className="pill pill-amber">
                          <Lock size={11} /> {t(lang, '需管理员透明脚本', 'Transparent Admin Script')}
                        </span>
                      )}
                      {item.isLockedReadOnly && (
                        <span className="pill pill-coral">
                          <Lock size={11} /> {t(lang, '只读锁定', 'Read-Only Locked')}
                        </span>
                      )}
                      {item.estimatedReclaimBytes > 0 && (
                        <span className="pill pill-emerald mono">+{formatBytesCompact(item.estimatedReclaimBytes)}</span>
                      )}
                    </div>

                    <div className="mono" style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>
                      {item.targetPathOrName}
                    </div>
                    <p style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
                      <strong>{t(lang, '原因：', 'Reason: ')}</strong>
                      {t(lang, item.reasonZh, item.reasonEn)}
                    </p>
                    <p style={{ fontSize: 12.2, color: 'var(--text-secondary)' }}>
                      <strong>{t(lang, '影响与数据安全：', 'Impact: ')}</strong>
                      {t(lang, item.impactZh, item.impactEn)}
                    </p>
                    <div className="row-wrap" style={{ fontSize: 11.4, color: 'var(--emerald)' }}>
                      <ShieldCheck size={13} />
                      <span>{t(lang, '五道本地关联预检已通过：', '5-Gate Verified: ')}</span>
                      <span style={{ color: 'var(--text-secondary)' }}>{t(lang, item.fiveGate.summaryZh, item.fiveGate.summaryEn)}</span>
                    </div>
                  </div>
                </label>

                <button
                  type="button"
                  className="btn btn-sm"
                  disabled={askingItemId === item.id}
                  onClick={() => onAskAI(item)}
                >
                  <Bot size={13} />
                  {askingItemId === item.id
                    ? t(lang, 'AI 研判中…', 'Asking AI…')
                    : item.aiNote
                      ? t(lang, '再问 AI 能不能删', 'Ask AI Again')
                      : t(lang, '问问 AI 能不能删', 'Ask AI if Safe')}
                </button>
              </div>

              {/* AI Feasibility Markdown Output — Note: ZERO "已持久化保存" label per user constraint! */}
              {item.aiNote && (
                <div
                  className="glass-card-sub stack-sm"
                  style={{
                    background: 'rgba(31, 186, 138, 0.08)',
                    borderColor: 'rgba(31, 186, 138, 0.28)',
                  }}
                >
                  <MarkdownView content={item.aiNote.content} />
                  <div className="row" style={{ fontSize: 11.2, color: 'var(--text-muted)' }}>
                    <CheckCircle2 size={12} color="var(--emerald)" />
                    <span className="mono">{item.aiNote.model}</span>
                    <span>·</span>
                    <span className="mono">{item.aiNote.timestamp}</span>
                  </div>
                </div>
              )}

              {/* Transparent Admin PowerShell 5.1 Script + Complete Rollback Command */}
              {item.adminScript && (
                <div className="grid-2">
                  <div className="glass-card-sub stack-sm" style={{ gap: 6 }}>
                    <div className="row-between">
                      <strong style={{ fontSize: 11.8, color: 'var(--amber)' }}>
                        {t(lang, '管理员 PowerShell 5.1 执行脚本（先备份至 backup_YYYYMMDD\\）', 'Admin PowerShell 5.1 Script (Auto-Backups First)')}
                      </strong>
                      <button
                        type="button"
                        className="btn btn-sm"
                        onClick={() => copyScript(`adm-${item.id}`, item.adminScript || '')}
                      >
                        <Copy size={11} />
                        {copiedKey === `adm-${item.id}` ? t(lang, '已复制', 'Copied') : t(lang, '复制脚本', 'Copy')}
                      </button>
                    </div>
                    <div className="code-box">{item.adminScript}</div>
                  </div>
                  <div className="glass-card-sub stack-sm" style={{ gap: 6 }}>
                    <div className="row-between">
                      <strong style={{ fontSize: 11.8, color: 'var(--emerald)' }}>
                        {t(lang, '完整回滚命令 (Rollback)', 'Complete Rollback Command')}
                      </strong>
                      <button
                        type="button"
                        className="btn btn-sm"
                        onClick={() => copyScript(`rb-${item.id}`, item.rollbackScript)}
                      >
                        <Copy size={11} />
                        {copiedKey === `rb-${item.id}` ? t(lang, '已复制', 'Copied') : t(lang, '复制回滚', 'Copy')}
                      </button>
                    </div>
                    <div className="code-box">{item.rollbackScript}</div>
                  </div>
                </div>
              )}
            </div>
          );
        })}
      </div>
    </div>
  );
};
