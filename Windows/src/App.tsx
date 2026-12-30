import React, { useEffect, useState } from 'react';
import {
  Globe,
  Mail,
  MessageCircle,
  Moon,
  PanelLeft,
  Play,
  Sun,
} from 'lucide-react';
import { moBridge } from './bridge/moBridge';
import { Sidebar } from './components/layout/Sidebar';
import { UpdateModal } from './components/modals/UpdateModal';
import { OnboardingView } from './components/views/OnboardingView';
import { DependenciesView } from './components/views/DependenciesView';
import { OverviewView } from './components/views/OverviewView';
import { AuditModulesView } from './components/views/AuditModulesView';
import { FileCleanerView } from './components/views/FileCleanerView';
import { IPhoneCareView } from './components/views/IPhoneCareView';
import { AIForensicsView } from './components/views/AIForensicsView';
import { WorkbenchView } from './components/views/WorkbenchView';
import { ExecutionReportView } from './components/views/ExecutionReportView';
import { sectionTitle, SUPPORTED_LANGUAGES, t } from './i18n/translations';
import type {
  AIChatMessage,
  AntigravityStatus,
  AppLanguage,
  AuditSnapshot,
  AuditSubTab,
  BackupVaultRecord,
  BeforeAfterComparison,
  DependencyToolStatus,
  DiskNode,
  EcosystemQuickStatus,
  ExecutionLogEntry,
  IPhoneWindowsSnapshot,
  InterventionItem,
  LLMConfig,
  MOSection,
  PermissionBoundaryInfo,
  ThemeMode,
  TrashedFileRecord,
  UpdaterState,
  UserIntentProfile,
} from '../shared/types';

export const App: React.FC = () => {
  const [theme, setTheme] = useState<ThemeMode>('dark');
  const [lang, setLang] = useState<AppLanguage>('zh-Hans');
  const [sidebarVisible, setSidebarVisible] = useState(true);
  const [section, setSection] = useState<MOSection>('overview');
  const [auditTab, setAuditTab] = useState<AuditSubTab>('hardware');

  const [appVersion, setAppVersion] = useState('1.5.0');
  const [isPreviewMode, setIsPreviewMode] = useState(false);
  const [permission, setPermission] = useState<PermissionBoundaryInfo | null>(null);

  const [intent, setIntent] = useState<UserIntentProfile>({
    isDeveloper: true,
    isCreativeEditor: true,
    isHeavyGamer: true,
    usesRemoteControlOrProxy: true,
    suppressNormalBackgroundAlerts: false,
  });

  const [isAuditing, setIsAuditing] = useState(false);
  const [auditProgress, setAuditProgress] = useState(0);
  const [auditPhaseText, setAuditPhaseText] = useState('');
  const [snapshot, setSnapshot] = useState<AuditSnapshot | null>(null);
  const [preSnapshot, setPreSnapshot] = useState<AuditSnapshot | null>(null);
  const [comparison, setComparison] = useState<BeforeAfterComparison | null>(null);
  const [interventions, setInterventions] = useState<InterventionItem[]>([]);

  const [isExecuting, setIsExecuting] = useState(false);
  const [liveConsoleLines, setLiveConsoleLines] = useState<string[]>([]);
  const [backups, setBackups] = useState<BackupVaultRecord[]>([]);
  const [execLogs, setExecLogs] = useState<ExecutionLogEntry[]>([]);
  const [askingItemId, setAskingItemId] = useState<string | null>(null);

  // Space Lens & Deep Uninstaller
  const [diskRoot, setDiskRoot] = useState<DiskNode | null>(null);
  const [isScanningDisk, setIsScanningDisk] = useState(false);
  const [isPausedDisk, setIsPausedDisk] = useState(false);
  const [ecosystems, setEcosystems] = useState<EcosystemQuickStatus[]>([]);
  const [trashedRecords, setTrashedRecords] = useState<TrashedFileRecord[]>([]);

  // Dependencies & iPhone
  const [deps, setDeps] = useState<DependencyToolStatus[]>([]);
  const [loadingDeps, setLoadingDeps] = useState(false);
  const [iphoneSnap, setIphoneSnap] = useState<IPhoneWindowsSnapshot | null>(null);
  const [loadingIphone, setLoadingIphone] = useState(false);

  // AI Forensics
  const [llmConfig, setLlmConfig] = useState<LLMConfig>({
    mode: 'acp',
    provider: 'antigravity_acp',
    baseUrl: 'local://agy-acp-sandbox',
    model: 'gemini-4-neon',
    reasoningEffort: 'xhigh',
    customRedactTerms: [],
    hasSavedApiKey: false,
  });
  const [antigravityStatus, setAntigravityStatus] = useState<AntigravityStatus | null>(null);
  const [deepReport, setDeepReport] = useState('');
  const [isRunningAI, setIsRunningAI] = useState(false);
  const [aiError, setAiError] = useState<string | null>(null);
  const [chatMessages, setChatMessages] = useState<AIChatMessage[]>([]);

  // Updater
  const [updater, setUpdater] = useState<UpdaterState>({
    currentVersion: '1.5.0',
    phase: 'idle',
    availableRelease: null,
    versionsBehind: 0,
    reminderTier: 'none',
    progress: 0,
    receivedBytes: 0,
    totalBytes: 0,
    statusDetail: '',
    downloadedInstallerPath: null,
    errorMessage: null,
    checkedAt: null,
  });
  const [showUpdateModal, setShowUpdateModal] = useState(false);

  // Y-only draggable feedback orb
  const [orbBottomPx, setOrbBottomPx] = useState(22);
  const [showFeedbackMenu, setShowFeedbackMenu] = useState(false);

  useEffect(() => {
    document.documentElement.setAttribute('data-theme', theme);
  }, [theme]);

  useEffect(() => {
    // Allow URL query parameters for deterministic visual QA screenshots (?tab=audit&theme=light&modal=update)
    const params = new URLSearchParams(window.location.search);
    const qTheme = params.get('theme');
    if (qTheme === 'light' || qTheme === 'dark') setTheme(qTheme);
    const qTab = params.get('tab') as MOSection | null;
    if (qTab) setSection(qTab);
    const qAuditTab = params.get('auditTab') as AuditSubTab | null;
    if (qAuditTab) setAuditTab(qAuditTab);
    if (params.get('modal') === 'update') {
      void moBridge.checkForUpdates(true).then((st) => {
        setUpdater(st);
        setShowUpdateModal(true);
      });
    }

    const unsubAudit = moBridge.onAuditProgress((p) => {
      setAuditProgress(p.progress);
      setAuditPhaseText(t(lang, p.phaseZh, p.phaseEn));
    });
    const unsubLog = moBridge.onExecLogLine((line) => {
      setLiveConsoleLines((prev) => [...prev.slice(-140), line]);
    });
    const unsubUpd = moBridge.onUpdaterState((st) => setUpdater(st));

    void (async () => {
      const [info, perm, agy, depList, ecoList, upd] = await Promise.all([
        moBridge.getAppInfo(),
        moBridge.getPermissionBoundary(),
        moBridge.probeAntigravity(),
        moBridge.checkDependencies(),
        moBridge.listEcosystems(),
        moBridge.getUpdaterState(),
      ]);
      setAppVersion(info.version);
      setIsPreviewMode(info.isPreviewMode);
      setPermission(perm);
      setAntigravityStatus(agy);
      setDeps(depList);
      setEcosystems(ecoList);
      setUpdater(upd);

      // In preview mode, auto-populate initial read-only audit + Space Lens + iPhone preview so every tab is immediately inspectable
      if (info.isPreviewMode) {
        const res = await moBridge.runFullAudit(intent, true);
        setSnapshot(res.snapshot);
        setPreSnapshot(res.snapshot);
        setInterventions(res.interventions);
        const tree = await moBridge.startSpaceLensScan('');
        setDiskRoot(tree);
        const iph = await moBridge.scanIPhone();
        setIphoneSnap(iph);
      }
    })();

    return () => {
      unsubAudit();
      unsubLog();
      unsubUpd();
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const handleRunAudit = async () => {
    setIsAuditing(true);
    setAuditProgress(0.05);
    try {
      const res = await moBridge.runFullAudit(intent);
      if (!preSnapshot) setPreSnapshot(res.snapshot);
      setSnapshot(res.snapshot);
      setInterventions(res.interventions);
      if (section === 'onboarding') setSection('overview');
    } finally {
      setIsAuditing(false);
    }
  };

  const handleAskItemAI = async (item: InterventionItem) => {
    setAskingItemId(item.id);
    try {
      const res = await moBridge.askAiFeasibility(llmConfig, item, lang);
      const ts = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
      setInterventions((prev) =>
        prev.map((it) =>
          it.id === item.id ? { ...it, aiNote: { content: res.content, model: res.model, timestamp: ts } } : it
        )
      );
    } finally {
      setAskingItemId(null);
    }
  };

  const handleExecuteNonAdmin = async () => {
    const queue = interventions.filter((i) => i.selected && !i.requiresAdmin && !i.isLockedReadOnly);
    if (queue.length === 0) return;
    setIsExecuting(true);
    setLiveConsoleLines([]);
    try {
      for (const item of queue) {
        const res = await moBridge.executeNonAdminIntervention(item);
        if (res.backupRecord) {
          setBackups((prev) => [res.backupRecord!, ...prev]);
        }
        setExecLogs((prev) => [
          {
            id: `log-${Date.now()}-${item.id}`,
            timestamp: new Date().toISOString(),
            itemId: item.id,
            title: item.titleZh,
            status: res.ok ? 'success' : 'failed',
            output: res.output,
          },
          ...prev,
        ]);
      }
    } finally {
      setIsExecuting(false);
    }
  };

  const handleReverify = async () => {
    if (!preSnapshot) return;
    const afterRes = await moBridge.runFullAudit(intent);
    setSnapshot(afterRes.snapshot);
    setInterventions(afterRes.interventions);
    const cmp = await moBridge.computeComparison(preSnapshot, afterRes.snapshot);
    setComparison(cmp);
  };

  const p0Count = interventions.filter((i) => i.priority === 'P0').length;

  return (
    <div className="mo-shell">
      <Sidebar
        visible={sidebarVisible}
        activeSection={section}
        onSelect={setSection}
        lang={lang}
        appVersion={appVersion}
        updater={updater}
        onOpenUpdateModal={() => {
          setShowUpdateModal(true);
          if (updater.phase === 'idle') {
            void moBridge.checkForUpdates(true).then(setUpdater);
          }
        }}
        onDismissTier2={() => void moBridge.dismissTier2Bubble().then(setUpdater)}
        onOpenExternal={(url) => void moBridge.openExternal(url)}
        p0Count={p0Count}
      />

      <div className="mo-main">
        {/* Unified Spatial Top Bar */}
        <header className="mo-topbar">
          <div className="mo-topbar-left">
            <button
              type="button"
              className="btn btn-icon"
              onClick={() => setSidebarVisible(!sidebarVisible)}
              title={t(lang, '折叠 / 展开侧边栏', 'Toggle Sidebar')}
            >
              <PanelLeft size={16} />
            </button>
            <span className="mo-page-title">{sectionTitle(section, lang)}</span>
            {isPreviewMode && (
              <span className="pill pill-sky">{t(lang, 'Windows 11 架构预览基线', 'Win11 Preview Baseline')}</span>
            )}
          </div>

          <div className="mo-topbar-right">
            <button
              type="button"
              className="btn btn-primary btn-sm"
              disabled={isAuditing}
              onClick={handleRunAudit}
            >
              <Play size={13} />
              {isAuditing ? t(lang, '体检中…', 'Auditing…') : t(lang, '一键只读体检', 'Read-Only Audit')}
            </button>

            <div className="row" style={{ gap: 6 }}>
              <Globe size={14} color="var(--text-secondary)" />
              <select
                aria-label="Language"
                className="mo-select"
                style={{ padding: '4px 8px', fontSize: 12 }}
                value={lang}
                onChange={(e) => setLang(e.target.value as AppLanguage)}
              >
                {SUPPORTED_LANGUAGES.map((l) => (
                  <option key={l.code} value={l.code}>
                    {l.label}
                  </option>
                ))}
              </select>
            </div>

            <button
              type="button"
              className="btn btn-icon"
              onClick={() => setTheme(theme === 'dark' ? 'light' : 'dark')}
              title={t(lang, '切换深色 / 浅色外观', 'Toggle Theme')}
            >
              {theme === 'dark' ? <Sun size={15} /> : <Moon size={15} />}
            </button>
          </div>
        </header>

        <main className="mo-content">
          {section === 'onboarding' && (
            <OnboardingView
              lang={lang}
              permission={permission}
              isAuditing={isAuditing}
              onStartAudit={handleRunAudit}
              onGoToAI={() => setSection('aiForensics')}
            />
          )}

          {section === 'dependencies' && (
            <DependenciesView
              lang={lang}
              tools={deps}
              loading={loadingDeps}
              onRefresh={async () => {
                setLoadingDeps(true);
                try {
                  setDeps(await moBridge.checkDependencies());
                } finally {
                  setLoadingDeps(false);
                }
              }}
              onRunCommand={async (cmd) => {
                await moBridge.runDependencyCommand(cmd);
              }}
            />
          )}

          {section === 'overview' && (
            <OverviewView
              lang={lang}
              snapshot={snapshot}
              intent={intent}
              onChangeIntent={setIntent}
              isAuditing={isAuditing}
              auditProgress={auditProgress}
              auditPhaseText={auditPhaseText}
              onRunAudit={handleRunAudit}
              onNavigate={setSection}
            />
          )}

          {section === 'audit' && (
            <AuditModulesView
              lang={lang}
              snapshot={snapshot}
              activeTab={auditTab}
              onTabChange={setAuditTab}
            />
          )}

          {section === 'fileCleaner' && (
            <FileCleanerView
              lang={lang}
              diskRoot={diskRoot}
              isScanning={isScanningDisk}
              isPaused={isPausedDisk}
              ecosystems={ecosystems}
              trashedRecords={trashedRecords}
              onStartScan={async (rootPath) => {
                setIsScanningDisk(true);
                setIsPausedDisk(false);
                try {
                  setDiskRoot(await moBridge.startSpaceLensScan(rootPath));
                } finally {
                  setIsScanningDisk(false);
                }
              }}
              onPauseToggle={async () => {
                if (isPausedDisk) {
                  await moBridge.resumeSpaceLensScan();
                  setIsPausedDisk(false);
                } else {
                  await moBridge.pauseSpaceLensScan();
                  setIsPausedDisk(true);
                }
              }}
              onCancelScan={async () => {
                await moBridge.cancelSpaceLensScan();
                setIsScanningDisk(false);
              }}
              onTrashPaths={async (paths) => {
                const res = await moBridge.trashPaths(paths);
                setTrashedRecords((prev) => [...res.moved, ...prev]);
              }}
              onOpenClaudeSuite={() => moBridge.scanClaudeSuite()}
              onStopProcesses={async (pids) => {
                await moBridge.gracefulStopProcesses(pids);
              }}
            />
          )}

          {section === 'iphoneCare' && (
            <IPhoneCareView
              lang={lang}
              snapshot={iphoneSnap}
              loading={loadingIphone}
              onScan={async () => {
                setLoadingIphone(true);
                try {
                  setIphoneSnap(await moBridge.scanIPhone());
                } finally {
                  setLoadingIphone(false);
                }
              }}
              onTrashBackup={async (p) => {
                const res = await moBridge.trashPaths([p]);
                setTrashedRecords((prev) => [...res.moved, ...prev]);
                setIphoneSnap((prev) =>
                  prev ? { ...prev, localWindowsBackups: prev.localWindowsBackups.filter((b) => b.path !== p) } : prev
                );
              }}
            />
          )}

          {section === 'aiForensics' && (
            <AIForensicsView
              lang={lang}
              snapshot={snapshot}
              config={llmConfig}
              antigravityStatus={antigravityStatus}
              deepReport={deepReport}
              isRunningAI={isRunningAI}
              aiError={aiError}
              chatMessages={chatMessages}
              onChangeConfig={setLlmConfig}
              onSaveKey={async (prov, key) => {
                await moBridge.saveApiKey(prov, key);
                setLlmConfig((c) => ({ ...c, hasSavedApiKey: true }));
              }}
              onTestConnection={() => moBridge.testAiConnection(llmConfig)}
              onPreviewPayload={async () =>
                snapshot ? moBridge.buildRedactedPreview(snapshot, llmConfig.customRedactTerms) : '{}'
              }
              onGenerateDeepReport={async () => {
                if (!snapshot) return;
                setIsRunningAI(true);
                setAiError(null);
                try {
                  const res = await moBridge.askAiDeepReport(llmConfig, snapshot, lang);
                  setDeepReport(res.content);
                } catch (err) {
                  setAiError(err instanceof Error ? err.message : String(err));
                } finally {
                  setIsRunningAI(false);
                }
              }}
              onSendChat={async (q) => {
                const now = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
                setChatMessages((prev) => [...prev, { id: `u-${Date.now()}`, role: 'user', content: q, timestamp: now }]);
                setIsRunningAI(true);
                try {
                  const res = await moBridge.askAiChat(llmConfig, snapshot, q, lang);
                  setChatMessages((prev) => [
                    ...prev,
                    { id: `a-${Date.now()}`, role: 'assistant', content: res.content, model: res.model, timestamp: now },
                  ]);
                } catch (err) {
                  setAiError(err instanceof Error ? err.message : String(err));
                } finally {
                  setIsRunningAI(false);
                }
              }}
              onOpenExternal={(url) => void moBridge.openExternal(url)}
            />
          )}

          {section === 'workbench' && (
            <WorkbenchView
              lang={lang}
              interventions={interventions}
              isExecuting={isExecuting}
              liveConsoleLines={liveConsoleLines}
              askingItemId={askingItemId}
              onToggleSelect={(id) =>
                setInterventions((prev) => prev.map((it) => (it.id === id ? { ...it, selected: !it.selected } : it)))
              }
              onAskAI={handleAskItemAI}
              onExecuteSelectedNonAdmin={handleExecuteNonAdmin}
              onCancelExecution={() => void moBridge.cancelActiveExecution()}
            />
          )}

          {section === 'report' && (
            <ExecutionReportView
              lang={lang}
              snapshot={snapshot}
              comparison={comparison}
              backups={backups}
              logs={execLogs}
              onReverify={handleReverify}
              onExportMarkdown={async () => {
                if (!snapshot) return null;
                const res = await moBridge.exportMarkdownReport(snapshot, interventions, comparison);
                return res.savedPath;
              }}
            />
          )}
        </main>
      </div>

      {/* Y-Only Draggable Feedback Orb (Parity with macOS MO feedback bubble) */}
      <div
        className="mo-feedback-orb"
        style={{ bottom: orbBottomPx }}
        onPointerDown={(e) => {
          const startY = e.clientY;
          const startBottom = orbBottomPx;
          let moved = false;
          const onMove = (ev: PointerEvent) => {
            const dy = startY - ev.clientY;
            if (Math.abs(dy) > 4) moved = true;
            setOrbBottomPx(Math.max(16, Math.min(window.innerHeight - 90, startBottom + dy)));
          };
          const onUp = () => {
            window.removeEventListener('pointermove', onMove);
            window.removeEventListener('pointerup', onUp);
            if (!moved) setShowFeedbackMenu((v) => !v);
          };
          window.addEventListener('pointermove', onMove);
          window.addEventListener('pointerup', onUp);
        }}
        title={t(lang, '沿垂直方向拖动防遮挡 · 点击打开反馈入口', 'Drag vertically · Click for feedback')}
      >
        <MessageCircle size={15} color="var(--emerald)" />
        <span style={{ fontSize: 12, fontWeight: 600 }}>{t(lang, '反馈', 'Feedback')}</span>
        {showFeedbackMenu && (
          <div className="row" style={{ gap: 6, marginLeft: 4 }} onClick={(e) => e.stopPropagation()}>
            <button
              type="button"
              className="btn btn-sm"
              onClick={() => void moBridge.openExternal('https://x.com/lipeng0820')}
            >
              X
            </button>
            <button
              type="button"
              className="btn btn-sm"
              onClick={() => void moBridge.openExternal('mailto:hi@ezmodel.cloud?subject=MO-Clean%20Windows%20Feedback')}
            >
              <Mail size={12} /> Email
            </button>
          </div>
        )}
      </div>

      <UpdateModal
        open={showUpdateModal}
        onClose={() => setShowUpdateModal(false)}
        lang={lang}
        updater={updater}
        onCheckAgain={() => void moBridge.checkForUpdates(true).then(setUpdater)}
        onDownload={() => void moBridge.downloadUpdate().then(setUpdater)}
        onInstall={() => void moBridge.launchDownloadedInstaller()}
        onOpenExternal={(url) => void moBridge.openExternal(url)}
      />
    </div>
  );
};
