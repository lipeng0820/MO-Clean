import React, { useState } from 'react';
import { CheckCircle2, Copy, Download, Package, RefreshCw } from 'lucide-react';
import { t } from '../../i18n/translations';
import type { AppLanguage, DependencyToolStatus } from '../../../shared/types';

interface DependenciesViewProps {
  lang: AppLanguage;
  tools: DependencyToolStatus[];
  loading: boolean;
  onRefresh: () => void;
  onRunCommand: (cmd: string) => Promise<void>;
}

export const DependenciesView: React.FC<DependenciesViewProps> = ({
  lang,
  tools,
  loading,
  onRefresh,
  onRunCommand,
}) => {
  const [busyId, setBusyId] = useState<string | null>(null);
  const [copiedId, setCopiedId] = useState<string | null>(null);

  const handleRun = async (id: string, cmd: string) => {
    setBusyId(id);
    try {
      await onRunCommand(cmd);
      onRefresh();
    } finally {
      setBusyId(null);
    }
  };

  return (
    <div className="stack-lg">
      <div className="glass-card row-between">
        <div className="row">
          <Package size={20} color="var(--sky)" />
          <div>
            <h2 style={{ fontSize: 16, fontWeight: 720 }}>
              {t(lang, 'Windows 扩展依赖与工具管理', 'Windows Optional Dependencies')}
            </h2>
            <p style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
              {t(
                lang,
                'MO-Clean 核心 6 阶段审计开箱即用零依赖；以下工具按需提供 RAID SMART 穿透、离线 AI 推理与 USB iPhone 探针。',
                'Core 6-stage audit works with zero dependencies; optional tools unlock RAID SMART, local Ollama AI & USB iPhone probes.'
              )}
            </p>
          </div>
        </div>
        <button type="button" className="btn" disabled={loading} onClick={onRefresh}>
          <RefreshCw size={14} />
          {t(lang, '重新检测', 'Re-Check')}
        </button>
      </div>

      <div className="stack-md">
        {tools.map((tool) => (
          <div key={tool.id} className="glass-card row-between" style={{ alignItems: 'flex-start', gap: 16 }}>
            <div className="stack-sm" style={{ flex: 1 }}>
              <div className="row-wrap">
                <strong style={{ fontSize: 14.5 }}>{tool.name}</strong>
                {tool.installed ? (
                  <span className="pill pill-emerald">
                    <CheckCircle2 size={12} />
                    {t(lang, '已就绪', 'Installed')} {tool.version ? `· ${tool.version}` : ''}
                  </span>
                ) : (
                  <span className="pill pill-amber">{t(lang, '未安装（可选）', 'Not Installed (Optional)')}</span>
                )}
              </div>
              <p style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
                {t(lang, tool.purposeZh, tool.purposeEn)}
              </p>
              {tool.path && (
                <div className="mono" style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>
                  {tool.path}
                </div>
              )}
              <div className="code-box" style={{ padding: '7px 10px' }}>
                {tool.installed ? tool.upgradeCommand : tool.installCommand}
              </div>
            </div>

            <div className="row">
              <button
                type="button"
                className="btn btn-sm"
                onClick={() => {
                  navigator.clipboard?.writeText(tool.installed ? tool.upgradeCommand : tool.installCommand);
                  setCopiedId(tool.id);
                  setTimeout(() => setCopiedId(null), 1500);
                }}
              >
                <Copy size={13} />
                {copiedId === tool.id ? t(lang, '已复制', 'Copied') : t(lang, '复制命令', 'Copy')}
              </button>
              {!tool.installed && !tool.installCommand.startsWith('ms-windows-store') && (
                <button
                  type="button"
                  className="btn btn-primary btn-sm"
                  disabled={busyId === tool.id}
                  onClick={() => handleRun(tool.id, tool.installCommand)}
                >
                  <Download size={13} />
                  {busyId === tool.id ? t(lang, '安装中…', 'Installing…') : t(lang, '一键安装', 'Install')}
                </button>
              )}
            </div>
          </div>
        ))}
      </div>
    </div>
  );
};
