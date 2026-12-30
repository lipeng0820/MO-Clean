import React from 'react';
import {
  Activity,
  Bot,
  ClipboardCheck,
  FileBarChart2,
  FolderSearch,
  Leaf,
  Package,
  ShieldCheck,
  Smartphone,
  Sparkles,
  Wrench,
  X,
} from 'lucide-react';
import { MOEmblem } from '../common/MOEmblem';
import { sectionTitle, t } from '../../i18n/translations';
import type { AppLanguage, MOSection, UpdaterState } from '../../../shared/types';

interface SidebarProps {
  visible: boolean;
  activeSection: MOSection;
  onSelect: (s: MOSection) => void;
  lang: AppLanguage;
  appVersion: string;
  updater: UpdaterState;
  onOpenUpdateModal: () => void;
  onDismissTier2: () => void;
  onOpenExternal: (url: string) => void;
  p0Count: number;
}

const NAV_ITEMS: { id: MOSection; icon: React.ReactNode }[] = [
  { id: 'onboarding', icon: <ShieldCheck size={16} /> },
  { id: 'dependencies', icon: <Package size={16} /> },
  { id: 'overview', icon: <Sparkles size={16} /> },
  { id: 'audit', icon: <ClipboardCheck size={16} /> },
  { id: 'fileCleaner', icon: <FolderSearch size={16} /> },
  { id: 'iphoneCare', icon: <Smartphone size={16} /> },
  { id: 'aiForensics', icon: <Bot size={16} /> },
  { id: 'workbench', icon: <Wrench size={16} /> },
  { id: 'report', icon: <FileBarChart2 size={16} /> },
];

export const Sidebar: React.FC<SidebarProps> = ({
  visible,
  activeSection,
  onSelect,
  lang,
  appVersion,
  updater,
  onOpenUpdateModal,
  onDismissTier2,
  onOpenExternal,
  p0Count,
}) => {
  const isHighlighted = updater.reminderTier !== 'none';

  return (
    <>
      <aside className={`mo-sidebar ${visible ? '' : 'collapsed'}`} aria-label="Primary Navigation">
        <div className="mo-brand">
          <MOEmblem size={32} interactive={false} />
          <div>
            <div className="mo-brand-title">MO</div>
            <div className="mo-brand-sub">{t(lang, 'Windows 宁静健康管家', 'Calm Windows Forensics')}</div>
          </div>
        </div>

        <nav className="mo-nav">
          {NAV_ITEMS.map((item) => (
            <button
              key={item.id}
              type="button"
              className={`mo-nav-btn ${activeSection === item.id ? 'active' : ''}`}
              onClick={() => onSelect(item.id)}
            >
              {item.icon}
              <span>{sectionTitle(item.id, lang)}</span>
              {item.id === 'workbench' && p0Count > 0 && <span className="mo-nav-badge">{p0Count} P0</span>}
            </button>
          ))}
        </nav>

        <div className="mo-calm-note">
          <div className="mo-calm-note-head">
            <Leaf size={13} />
            <span>{t(lang, '反焦虑原则', 'Calm Principle')}</span>
          </div>
          <p>
            {t(
              lang,
              '先只读核验、绝不静默弹窗提权、不刻意刷满 5.0 分，只治理真正影响体验的短板。',
              'Read-only first, zero silent UAC prompts, never chasing artificial 5.0 scores.'
            )}
          </p>
        </div>

        <div className="mo-sidebar-footer">
          <button
            type="button"
            className={`mo-update-pill ${isHighlighted ? 'highlighted' : ''}`}
            onClick={onOpenUpdateModal}
            title={t(lang, '点击检查更新或查看版本说明', 'Click to check for updates')}
          >
            {isHighlighted ? <span className="mo-update-dot" /> : <Activity size={12} />}
            <span className="mono">MO v{appVersion}</span>
            {isHighlighted && updater.availableRelease && (
              <span style={{ color: 'var(--emerald)' }}>→ v{updater.availableRelease.version}</span>
            )}
          </button>

          <button
            type="button"
            className="mo-ezmodel-credit"
            onClick={() => onOpenExternal('https://ezmodel.cloud')}
            title="Powered by EZmodel"
          >
            <span>by EZmodel</span>
          </button>
        </div>
      </aside>

      {updater.reminderTier === 'tier2Bubble' && updater.availableRelease && (
        <div className="mo-tier2-bubble" role="dialog" aria-label="Update Reminder">
          <div className="row-between" style={{ marginBottom: 6 }}>
            <span className="pill pill-emerald">
              {t(lang, `新版本 v${updater.availableRelease.version}`, `New v${updater.availableRelease.version}`)}
            </span>
            <button
              type="button"
              className="btn-icon btn"
              style={{ width: 24, height: 24, padding: 0 }}
              onClick={onDismissTier2}
              aria-label="Dismiss"
            >
              <X size={13} />
            </button>
          </div>
          <p style={{ fontSize: 12, color: 'var(--text-secondary)', marginBottom: 10 }}>
            {t(
              lang,
              `当前版本已落后 ${updater.versionsBehind} 个正式版本，可点击查看 Markdown 更新详情并校验下载。`,
              `Your app is ${updater.versionsBehind} releases behind. Review formatted release notes and update.`
            )}
          </p>
          <div className="row">
            <button type="button" className="btn btn-primary btn-sm" onClick={onOpenUpdateModal}>
              {t(lang, '查看更新详情', 'View Update')}
            </button>
            <button type="button" className="btn btn-sm" onClick={onDismissTier2}>
              {t(lang, '稍后提醒', 'Later')}
            </button>
          </div>
        </div>
      )}
    </>
  );
};
