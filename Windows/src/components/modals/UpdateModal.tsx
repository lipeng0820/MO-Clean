import React from 'react';
import { CheckCircle2, Download, ExternalLink, RefreshCw, ShieldCheck, X } from 'lucide-react';
import { MarkdownView } from '../common/MarkdownView';
import { t } from '../../i18n/translations';
import { formatBytesCompact } from '../../../shared/formatters';
import type { AppLanguage, UpdaterState } from '../../../shared/types';

interface UpdateModalProps {
  open: boolean;
  onClose: () => void;
  lang: AppLanguage;
  updater: UpdaterState;
  onCheckAgain: () => void;
  onDownload: () => void;
  onInstall: () => void;
  onOpenExternal: (url: string) => void;
}

export const UpdateModal: React.FC<UpdateModalProps> = ({
  open,
  onClose,
  lang,
  updater,
  onCheckAgain,
  onDownload,
  onInstall,
  onOpenExternal,
}) => {
  if (!open) return null;
  const rel = updater.availableRelease;

  return (
    <div className="mo-modal-backdrop" onClick={onClose}>
      <div className="mo-modal stack-md" onClick={(e) => e.stopPropagation()}>
        <div className="row-between">
          <div className="row">
            <ShieldCheck size={20} color="var(--emerald)" />
            <div>
              <h3 style={{ fontSize: 15.5, fontWeight: 700 }}>{t(lang, 'MO-Clean 软件更新', 'MO-Clean Software Update')}</h3>
              <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                {t(lang, `当前本地版本：v${updater.currentVersion}（Windows x64）`, `Installed: v${updater.currentVersion} (Windows x64)`)}
              </div>
            </div>
          </div>
          <button type="button" className="btn btn-icon" onClick={onClose} aria-label="Close">
            <X size={15} />
          </button>
        </div>

        {updater.phase === 'checking' && (
          <div className="glass-card-sub row">
            <RefreshCw size={16} className="spin" />
            <span>{t(lang, '正在连接 GitHub Releases 检查最新版本…', 'Checking GitHub Releases…')}</span>
          </div>
        )}

        {updater.phase === 'upToDate' && (
          <div className="glass-card-sub stack-sm">
            <div className="row">
              <CheckCircle2 size={20} color="var(--emerald)" />
              <div>
                <div style={{ fontWeight: 650 }}>
                  {t(lang, `当前已是最新版本（v${updater.currentVersion}）`, `You are up to date (v${updater.currentVersion})`)}
                </div>
                <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                  {t(lang, '每次启动均静默检测，不会弹窗打扰工作。', 'Silent startup check runs without nagging modals.')}
                </div>
              </div>
            </div>
            <div className="row" style={{ marginTop: 4 }}>
              <button type="button" className="btn btn-sm" onClick={onCheckAgain}>
                <RefreshCw size={13} />
                {t(lang, '重新检查', 'Check Again')}
              </button>
              <button
                type="button"
                className="btn btn-sm"
                onClick={() => onOpenExternal('https://github.com/lipeng0820/MO-Clean/releases')}
              >
                <ExternalLink size={13} />
                {t(lang, '查看 GitHub 发布页', 'Open GitHub Releases')}
              </button>
            </div>
          </div>
        )}

        {(updater.phase === 'available' || updater.phase === 'readyToInstall') && rel && (
          <div className="stack-md">
            <div className="row-between">
              <div className="row">
                <span className="pill pill-emerald mono">v{rel.version}</span>
                <span style={{ fontWeight: 650 }}>{rel.title}</span>
              </div>
              {rel.installerSizeBytes > 0 && (
                <span className="mono" style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                  {formatBytesCompact(rel.installerSizeBytes)}
                </span>
              )}
            </div>

            {rel.releaseNotes && (
              <div
                className="glass-card-sub"
                style={{ maxHeight: 280, overflowY: 'auto', padding: '14px 16px' }}
              >
                <MarkdownView content={rel.releaseNotes} />
              </div>
            )}

            <div className="row-wrap">
              {updater.phase === 'readyToInstall' ? (
                <button type="button" className="btn btn-primary" onClick={onInstall}>
                  <Download size={14} />
                  {t(lang, 'SHA-256 已验真 · 启动新版安装程序', 'Verified · Launch Installer')}
                </button>
              ) : (
                <button type="button" className="btn btn-primary" onClick={onDownload}>
                  <Download size={14} />
                  {t(lang, '校验并下载 Windows 安装包', 'Download & Verify Windows Setup')}
                </button>
              )}
              <button type="button" className="btn" onClick={() => onOpenExternal(rel.htmlUrl)}>
                <ExternalLink size={14} />
                {t(lang, '在 GitHub 查看', 'View on GitHub')}
              </button>
            </div>
          </div>
        )}

        {(updater.phase === 'downloading' || updater.phase === 'verifying') && (
          <div className="glass-card-sub stack-sm">
            <div className="row-between">
              <span style={{ fontWeight: 600 }}>{updater.statusDetail}</span>
              <span className="mono" style={{ color: 'var(--sky)' }}>{Math.round(updater.progress * 100)}%</span>
            </div>
            <div className="progress-track">
              <div className="progress-fill" style={{ width: `${Math.round(updater.progress * 100)}%` }} />
            </div>
            <div className="mono" style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
              {formatBytesCompact(updater.receivedBytes)} / {formatBytesCompact(updater.totalBytes)}
            </div>
          </div>
        )}

        {updater.phase === 'failed' && (
          <div className="glass-card-sub stack-sm">
            <div style={{ color: 'var(--coral)', fontWeight: 600 }}>{updater.errorMessage}</div>
            <div className="row">
              <button type="button" className="btn btn-sm" onClick={onCheckAgain}>
                {t(lang, '重试', 'Retry')}
              </button>
              <button
                type="button"
                className="btn btn-primary btn-sm"
                onClick={() => onOpenExternal('https://github.com/lipeng0820/MO-Clean/releases')}
              >
                {t(lang, '打开 GitHub 手动下载', 'Open GitHub Releases')}
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
};
