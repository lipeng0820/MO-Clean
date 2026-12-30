import React, { useState } from 'react';
import { Copy, Download, FileBarChart2, RefreshCw, RotateCcw } from 'lucide-react';
import { t } from '../../i18n/translations';
import type {
  AppLanguage,
  AuditSnapshot,
  BackupVaultRecord,
  BeforeAfterComparison,
  ExecutionLogEntry,
} from '../../../shared/types';

interface ExecutionReportViewProps {
  lang: AppLanguage;
  snapshot: AuditSnapshot | null;
  comparison: BeforeAfterComparison | null;
  backups: BackupVaultRecord[];
  logs: ExecutionLogEntry[];
  onReverify: () => Promise<void>;
  onExportMarkdown: () => Promise<string | null>;
}

export const ExecutionReportView: React.FC<ExecutionReportViewProps> = ({
  lang,
  snapshot,
  comparison,
  backups,
  logs,
  onReverify,
  onExportMarkdown,
}) => {
  const [exportStatus, setExportStatus] = useState<string | null>(null);
  const [verifying, setVerifying] = useState(false);

  return (
    <div className="stack-lg">
      <div className="glass-card row-between">
        <div className="row">
          <FileBarChart2 size={20} color="var(--emerald)" />
          <div>
            <h2 style={{ fontSize: 15.5, fontWeight: 720 }}>
              {t(lang, '阶段六：执行报告、量化复验与回滚保险箱', 'Stage 6: Report, Before/After Verification & Backup Vault')}
            </h2>
            <p style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
              {t(
                lang,
                '支持导出含 Mermaid 因果图与五维评分的 Markdown 体检报告、清理前后指标量化对比及 backup_YYYYMMDD\\ 一键回滚。',
                'Export Markdown audit reports with Mermaid causal graphs, quantify before/after gains, and inspect backup_YYYYMMDD\\ rollback records.'
              )}
            </p>
          </div>
        </div>
        <div className="row">
          <button
            type="button"
            className="btn"
            disabled={!snapshot || verifying}
            onClick={async () => {
              setVerifying(true);
              try {
                await onReverify();
              } finally {
                setVerifying(false);
              }
            }}
          >
            <RefreshCw size={14} /> {verifying ? t(lang, '复验中…', 'Verifying…') : t(lang, '运行治理后复验对比', 'Run Post-Fix Verification')}
          </button>
          <button
            type="button"
            className="btn btn-primary"
            disabled={!snapshot}
            onClick={async () => {
              const p = await onExportMarkdown();
              if (p) setExportStatus(t(lang, `已导出 Markdown 报告：${p}`, `Exported report: ${p}`));
            }}
          >
            <Download size={14} /> {t(lang, '导出 Markdown 报告', 'Export Markdown Report')}
          </button>
        </div>
      </div>

      {exportStatus && <div className="pill pill-emerald">{exportStatus}</div>}

      {/* Quantified Before/After Comparison */}
      {comparison && (
        <div className="glass-card stack-md">
          <h3 style={{ fontSize: 14.5, fontWeight: 700 }}>{t(lang, '治理前后量化验收对比表', 'Before / After Quantified Verification')}</h3>
          <div className="mo-md">
            <table>
              <thead>
                <tr>
                  <th>{t(lang, '核心指标', 'Metric')}</th>
                  <th>{t(lang, '治理前', 'Before')}</th>
                  <th>{t(lang, '治理后', 'After')}</th>
                  <th>{t(lang, '变化幅度', 'Delta')}</th>
                </tr>
              </thead>
              <tbody>
                {comparison.metrics.map((m) => (
                  <tr key={m.labelZh}>
                    <td><strong>{t(lang, m.labelZh, m.labelEn)}</strong></td>
                    <td className="mono">{m.before}</td>
                    <td className="mono">{m.after}</td>
                    <td className="mono" style={{ color: m.improved ? 'var(--emerald)' : 'var(--amber)', fontWeight: 700 }}>
                      {m.delta}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <div className="glass-card-sub" style={{ fontSize: 12.2, color: 'var(--text-secondary)' }}>
            {t(lang, comparison.vssWinSxSReTrimNoteZh, comparison.vssWinSxSReTrimNoteEn)}
          </div>
        </div>
      )}

      {/* Backup Vault (backup_YYYYMMDD\) */}
      <div className="glass-card stack-sm">
        <div className="row">
          <RotateCcw size={16} color="var(--sky)" />
          <h3 style={{ fontSize: 14, fontWeight: 700 }}>
            {t(lang, `回滚保险箱 (backup_YYYYMMDD\\ · ${backups.length} 条记录)`, `Rollback Backup Vault (${backups.length})`)}
          </h3>
        </div>
        {backups.length === 0 ? (
          <div className="glass-card-sub" style={{ color: 'var(--text-secondary)', fontSize: 12.5 }}>
            {t(lang, '尚未执行任何系统修改。每次停用或清理前均会自动生成带时间戳的配置备份与回滚命令。', 'No mutations yet. Every cleanup automatically writes a timestamped backup and rollback script first.')}
          </div>
        ) : (
          backups.map((b) => (
            <div key={b.id} className="glass-card-sub stack-sm" style={{ gap: 5 }}>
              <div className="row-between">
                <strong>{b.itemTitle}</strong>
                <button
                  type="button"
                  className="btn btn-sm"
                  onClick={() => navigator.clipboard?.writeText(b.rollbackCommand)}
                >
                  <Copy size={12} /> {t(lang, '复制回滚命令', 'Copy Rollback')}
                </button>
              </div>
              <div className="mono" style={{ fontSize: 11.2, color: 'var(--text-muted)' }}>{b.backupArtifactPath}</div>
              <div className="code-box">{b.rollbackCommand}</div>
            </div>
          ))
        )}
      </div>

      {/* Execution History */}
      {logs.length > 0 && (
        <div className="glass-card stack-sm">
          <h3 style={{ fontSize: 14, fontWeight: 700 }}>{t(lang, '执行流水日志', 'Execution Logs')}</h3>
          {logs.map((l) => (
            <div key={l.id} className="glass-card-sub row-between" style={{ fontSize: 12 }}>
              <div>
                <strong>{l.title}</strong>
                <div style={{ color: 'var(--text-muted)', fontSize: 11.2 }}>{l.output}</div>
              </div>
              <span className={`pill ${l.status === 'success' ? 'pill-emerald' : 'pill-amber'}`}>{l.status}</span>
            </div>
          ))}
        </div>
      )}
    </div>
  );
};
