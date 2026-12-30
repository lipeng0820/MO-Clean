import React, { useMemo, useState } from 'react';
import {
  CheckSquare,
  ChevronRight,
  Copy,
  FolderSearch,
  Layers,
  Pause,
  Play,
  RotateCcw,
  ShieldAlert,
  ShieldCheck,
  Square,
  Trash2,
  X,
} from 'lucide-react';
import { formatBytesCompact } from '../../../shared/formatters';
import { t } from '../../i18n/translations';
import type {
  AppLanguage,
  AppUninstallPlan,
  DiskNode,
  EcosystemQuickStatus,
  TrashedFileRecord,
} from '../../../shared/types';

interface FileCleanerViewProps {
  lang: AppLanguage;
  diskRoot: DiskNode | null;
  isScanning: boolean;
  isPaused: boolean;
  ecosystems: EcosystemQuickStatus[];
  trashedRecords: TrashedFileRecord[];
  onStartScan: (rootPath: string) => void;
  onPauseToggle: () => void;
  onCancelScan: () => void;
  onTrashPaths: (paths: string[]) => Promise<void>;
  onOpenClaudeSuite: () => Promise<AppUninstallPlan>;
  onStopProcesses: (pids: number[]) => Promise<void>;
}

const SLICE_COLORS = ['#1FBA8A', '#29A3F0', '#F5AD1F', '#8B5CF6', '#EC4899', '#14B8A6', '#F97316'];

export const FileCleanerView: React.FC<FileCleanerViewProps> = ({
  lang,
  diskRoot,
  isScanning,
  isPaused,
  ecosystems,
  trashedRecords,
  onStartScan,
  onPauseToggle,
  onCancelScan,
  onTrashPaths,
  onOpenClaudeSuite,
  onStopProcesses,
}) => {
  const [chartMode, setChartMode] = useState<'sunburst' | 'treemap'>('sunburst');
  const [pathStack, setPathStack] = useState<DiskNode[]>([]);
  const [selectedPaths, setSelectedPaths] = useState<Set<string>>(new Set());
  const [activeSuitePlan, setActiveSuitePlan] = useState<AppUninstallPlan | null>(null);
  const [showTrashModal, setShowTrashModal] = useState(false);

  const currentNode = pathStack.length > 0 ? pathStack[pathStack.length - 1] : diskRoot;
  const children = useMemo(() => currentNode?.children ?? [], [currentNode]);
  const totalBytes = Math.max(1, currentNode?.sizeBytes ?? 1);

  const toggleSelect = (p: string) => {
    setSelectedPaths((prev) => {
      const next = new Set(prev);
      if (next.has(p)) next.delete(p);
      else next.add(p);
      return next;
    });
  };

  const handleOpenClaude = async () => {
    const plan = await onOpenClaudeSuite();
    setActiveSuitePlan(plan);
  };

  const handleExecuteSuiteTrash = async () => {
    if (!activeSuitePlan) return;
    if (activeSuitePlan.runningProcesses.length > 0) {
      await onStopProcesses(activeSuitePlan.runningProcesses.map((p) => p.pid));
    }
    const targets = activeSuitePlan.artifacts.filter((a) => a.selected).map((a) => a.path);
    if (targets.length > 0) {
      await onTrashPaths(targets);
    }
    setActiveSuitePlan(null);
  };

  const selectedSuiteBytes = activeSuitePlan
    ? activeSuitePlan.artifacts.filter((a) => a.selected).reduce((acc, a) => acc + a.sizeBytes, 0)
    : 0;

  return (
    <div className="stack-lg">
      {/* Top Action Bar + Dedicated Ecosystem Deep Uninstall Entry */}
      <div className="glass-card row-between" style={{ flexWrap: 'wrap', gap: 12 }}>
        <div className="row-wrap">
          <button
            type="button"
            className="btn btn-primary"
            disabled={isScanning}
            onClick={() => {
              setPathStack([]);
              onStartScan('');
            }}
          >
            <FolderSearch size={14} />
            {isScanning ? t(lang, '扫描中…', 'Scanning…') : t(lang, '扫描用户目录 (Space Lens)', 'Scan User Space (Space Lens)')}
          </button>

          {isScanning && (
            <>
              <button type="button" className="btn btn-sm" onClick={onPauseToggle}>
                {isPaused ? <Play size={13} /> : <Pause size={13} />}
                {isPaused ? t(lang, '恢复扫描', 'Resume') : t(lang, '暂停扫描', 'Pause')}
              </button>
              <button type="button" className="btn btn-danger btn-sm" onClick={onCancelScan}>
                <Square size={13} />
                {t(lang, '中止', 'Cancel')}
              </button>
            </>
          )}

          <button type="button" className="btn btn-emerald" onClick={handleOpenClaude}>
            <Layers size={14} />
            {t(lang, '专项深度卸载 · Claude 全家桶', 'Deep Suite Uninstall · Claude')}
          </button>
        </div>

        <div className="row">
          <div className="segmented">
            <button type="button" className={chartMode === 'sunburst' ? 'active' : ''} onClick={() => setChartMode('sunburst')}>
              Sunburst
            </button>
            <button type="button" className={chartMode === 'treemap' ? 'active' : ''} onClick={() => setChartMode('treemap')}>
              Treemap
            </button>
          </div>
          <button type="button" className="btn btn-sm" onClick={() => setShowTrashModal(true)}>
            <RotateCcw size={13} />
            {t(lang, `回收站记录 (${trashedRecords.length})`, `Recycle Ledger (${trashedRecords.length})`)}
          </button>
        </div>
      </div>

      {/* Ecosystem Quick Banner */}
      {ecosystems.map((eco) => (
        <div key={eco.id} className="glass-card row-between" style={{ borderColor: 'rgba(31,186,138,0.34)' }}>
          <div className="stack-sm" style={{ gap: 3 }}>
            <div className="row-wrap">
              <ShieldCheck size={16} color="var(--emerald)" />
              <strong>{t(lang, eco.titleZh, eco.titleEn)}</strong>
              <span className="pill pill-emerald mono">
                {eco.detected ? `${eco.itemCount} 项 · ${formatBytesCompact(eco.totalBytes)}` : t(lang, '本机干净', 'Clean')}
              </span>
            </div>
            <p style={{ fontSize: 12, color: 'var(--text-secondary)' }}>{t(lang, eco.subtitleZh, eco.subtitleEn)}</p>
          </div>
          <button type="button" className="btn btn-emerald btn-sm" onClick={handleOpenClaude}>
            {t(lang, '打开四级核验清单', 'Open 4-Tier Review')}
          </button>
        </div>
      ))}

      {/* Space Lens Visual + Directory List */}
      {currentNode && (
        <div className="grid-2" style={{ alignItems: 'start' }}>
          {/* Visual Sunburst / Treemap */}
          <div className="glass-card stack-md">
            <div className="row-between">
              <div className="row-wrap" style={{ fontSize: 12.5 }}>
                <button type="button" className="btn btn-sm" onClick={() => setPathStack([])}>
                  {diskRoot?.name || 'Root'}
                </button>
                {pathStack.map((node, idx) => (
                  <React.Fragment key={node.id}>
                    <ChevronRight size={13} color="var(--text-muted)" />
                    <button type="button" className="btn btn-sm" onClick={() => setPathStack(pathStack.slice(0, idx + 1))}>
                      {node.name}
                    </button>
                  </React.Fragment>
                ))}
              </div>
              <strong className="mono" style={{ color: 'var(--sky)' }}>{formatBytesCompact(currentNode.sizeBytes)}</strong>
            </div>

            {chartMode === 'sunburst' ? (
              <div style={{ display: 'flex', justifyContent: 'center', padding: '8px 0' }}>
                <svg width="260" height="260" viewBox="0 0 260 260">
                  {(() => {
                    let startAngle = -Math.PI / 2;
                    return children.slice(0, 7).map((ch, idx) => {
                      const frac = Math.max(0.03, ch.sizeBytes / totalBytes);
                      const sweep = frac * Math.PI * 2;
                      const endAngle = startAngle + sweep;
                      const rOut = 112;
                      const rIn = 64;
                      const x1 = 130 + rOut * Math.cos(startAngle);
                      const y1 = 130 + rOut * Math.sin(startAngle);
                      const x2 = 130 + rOut * Math.cos(endAngle);
                      const y2 = 130 + rOut * Math.sin(endAngle);
                      const x3 = 130 + rIn * Math.cos(endAngle);
                      const y3 = 130 + rIn * Math.sin(endAngle);
                      const x4 = 130 + rIn * Math.cos(startAngle);
                      const y4 = 130 + rIn * Math.sin(startAngle);
                      const largeArc = sweep > Math.PI ? 1 : 0;
                      const d = `M ${x1} ${y1} A ${rOut} ${rOut} 0 ${largeArc} 1 ${x2} ${y2} L ${x3} ${y3} A ${rIn} ${rIn} 0 ${largeArc} 0 ${x4} ${y4} Z`;
                      startAngle = endAngle;
                      return (
                        <path
                          key={ch.id}
                          d={d}
                          fill={SLICE_COLORS[idx % SLICE_COLORS.length]}
                          opacity={0.88}
                          stroke="var(--bg-canvas)"
                          strokeWidth="2"
                          style={{ cursor: ch.children && ch.children.length > 0 ? 'pointer' : 'default' }}
                          onClick={() => {
                            if (ch.children && ch.children.length > 0) setPathStack([...pathStack, ch]);
                          }}
                        >
                          <title>{`${ch.name} (${formatBytesCompact(ch.sizeBytes)})`}</title>
                        </path>
                      );
                    });
                  })()}
                  <text x="130" y="124" textAnchor="middle" fill="var(--text-primary)" fontSize="15" fontWeight="700">
                    {formatBytesCompact(currentNode.sizeBytes)}
                  </text>
                  <text x="130" y="144" textAnchor="middle" fill="var(--text-secondary)" fontSize="11">
                    {children.length} {t(lang, '个子项', 'items')}
                  </text>
                </svg>
              </div>
            ) : (
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, minHeight: 240 }}>
                {children.slice(0, 8).map((ch, idx) => {
                  const pct = Math.max(12, Math.round((ch.sizeBytes / totalBytes) * 100));
                  return (
                    <div
                      key={ch.id}
                      onClick={() => {
                        if (ch.children && ch.children.length > 0) setPathStack([...pathStack, ch]);
                      }}
                      style={{
                        flex: `1 1 ${Math.min(48, Math.max(24, pct))}%`,
                        minHeight: 74,
                        borderRadius: 12,
                        padding: 10,
                        background: `${SLICE_COLORS[idx % SLICE_COLORS.length]}26`,
                        border: `1px solid ${SLICE_COLORS[idx % SLICE_COLORS.length]}66`,
                        cursor: ch.children && ch.children.length > 0 ? 'pointer' : 'default',
                      }}
                    >
                      <div style={{ fontWeight: 700, fontSize: 12.2 }}>{ch.name}</div>
                      <div className="mono" style={{ fontSize: 12, color: 'var(--text-secondary)' }}>{formatBytesCompact(ch.sizeBytes)}</div>
                    </div>
                  );
                })}
              </div>
            )}
          </div>

          {/* Interactive Child List with Recycle Bin Action */}
          <div className="glass-card stack-sm">
            <div className="row-between">
              <strong style={{ fontSize: 13.5 }}>{t(lang, '目录明细（移入 Windows 回收站，绝不静默粉碎）', 'Items (Reversible Windows Recycle Bin)')}</strong>
              <button
                type="button"
                className="btn btn-danger btn-sm"
                disabled={selectedPaths.size === 0}
                onClick={async () => {
                  await onTrashPaths(Array.from(selectedPaths));
                  setSelectedPaths(new Set());
                }}
              >
                <Trash2 size={13} />
                {t(lang, `移入回收站 (${selectedPaths.size})`, `Recycle (${selectedPaths.size})`)}
              </button>
            </div>
            <div className="stack-sm" style={{ gap: 6 }}>
              {children.map((ch, idx) => (
                <div key={ch.id} className="glass-card-sub row-between" style={{ padding: '9px 11px' }}>
                  <div className="row" style={{ minWidth: 0 }}>
                    <input
                      type="checkbox"
                      disabled={ch.isProtected}
                      checked={selectedPaths.has(ch.path)}
                      onChange={() => toggleSelect(ch.path)}
                      style={{ accentColor: 'var(--emerald)' }}
                    />
                    <span
                      style={{
                        width: 9,
                        height: 9,
                        borderRadius: 3,
                        background: SLICE_COLORS[idx % SLICE_COLORS.length],
                        flexShrink: 0,
                      }}
                    />
                    <div
                      style={{
                        cursor: ch.children && ch.children.length > 0 ? 'pointer' : 'default',
                        overflow: 'hidden',
                        textOverflow: 'ellipsis',
                        whiteSpace: 'nowrap',
                      }}
                      onClick={() => {
                        if (ch.children && ch.children.length > 0) setPathStack([...pathStack, ch]);
                      }}
                    >
                      <strong style={{ fontSize: 12.6 }}>{ch.name}</strong>
                      {ch.isProtected && <span className="pill pill-amber" style={{ marginLeft: 6 }}>{t(lang, '保护目录', 'Protected')}</span>}
                    </div>
                  </div>
                  <strong className="mono" style={{ fontSize: 12.2 }}>{formatBytesCompact(ch.sizeBytes)}</strong>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}

      {/* 4-Tier Claude Suite Deep Uninstaller Review Modal */}
      {activeSuitePlan && (
        <div className="mo-modal-backdrop" onClick={() => setActiveSuitePlan(null)}>
          <div className="mo-modal stack-md" style={{ width: 'min(740px, 95vw)' }} onClick={(e) => e.stopPropagation()}>
            <div className="row-between">
              <div className="row">
                <Layers size={20} color="var(--emerald)" />
                <div>
                  <h3 style={{ fontSize: 16, fontWeight: 740 }}>{activeSuitePlan.appName}</h3>
                  <div style={{ fontSize: 11.8, color: 'var(--text-secondary)' }}>
                    {t(lang, '五层证据链核验 · 全部安全移入 Windows 系统回收站并支持还原', '5-Layer Evidence Verified · Reversible Move to Windows Recycle Bin')}
                  </div>
                </div>
              </div>
              <button type="button" className="btn btn-icon" onClick={() => setActiveSuitePlan(null)}>
                <X size={15} />
              </button>
            </div>

            {activeSuitePlan.securityAuditNoteZh && (
              <div className="glass-card-sub row" style={{ borderColor: 'rgba(31,186,138,0.4)' }}>
                <ShieldCheck size={16} color="var(--emerald)" style={{ flexShrink: 0 }} />
                <span style={{ fontSize: 12.2 }}>
                  {t(lang, activeSuitePlan.securityAuditNoteZh, activeSuitePlan.securityAuditNoteEn || '')}
                </span>
              </div>
            )}

            {/* Artifacts list */}
            <div className="stack-sm" style={{ maxHeight: 260, overflowY: 'auto' }}>
              {activeSuitePlan.artifacts.map((art) => (
                <div key={art.id} className="glass-card-sub row-between" style={{ padding: '9px 12px' }}>
                  <label className="row" style={{ cursor: 'pointer', flex: 1 }}>
                    <input
                      type="checkbox"
                      checked={art.selected}
                      onChange={() =>
                        setActiveSuitePlan({
                          ...activeSuitePlan,
                          artifacts: activeSuitePlan.artifacts.map((a) =>
                            a.id === art.id ? { ...a, selected: !a.selected } : a
                          ),
                        })
                      }
                      style={{ accentColor: 'var(--emerald)' }}
                    />
                    <div>
                      <div className="row-wrap">
                        <span className="pill pill-sky">{t(lang, art.kindLabelZh, art.kindLabelEn)}</span>
                        <strong style={{ fontSize: 12.6 }}>{art.name}</strong>
                        <span className="pill pill-emerald">{t(lang, art.evidenceBadgeZh, art.evidenceBadgeEn)}</span>
                      </div>
                      <div className="mono" style={{ fontSize: 11.2, color: 'var(--text-muted)' }}>{art.path}</div>
                    </div>
                  </label>
                  <strong className="mono" style={{ fontSize: 12.5 }}>{formatBytesCompact(art.sizeBytes)}</strong>
                </div>
              ))}
            </div>

            {/* Explicitly Protected Third-Party Extensions (Cline & CherryStudio) */}
            {activeSuitePlan.protectedThirdParty.length > 0 && (
              <div className="glass-card-sub stack-sm" style={{ borderColor: 'rgba(41,163,240,0.35)' }}>
                <div className="row">
                  <ShieldAlert size={15} color="var(--sky)" />
                  <strong style={{ fontSize: 12.5 }}>
                    {t(lang, '已识别并隔离保护的第三方同名扩展（绝不误杀）', 'Protected Third-Party Extensions (Never Touched)')}
                  </strong>
                </div>
                {activeSuitePlan.protectedThirdParty.map((tp) => (
                  <div key={tp.path} style={{ fontSize: 11.8, color: 'var(--text-secondary)' }}>
                    <strong>{tp.name}</strong> — {t(lang, tp.reasonZh, tp.reasonEn)}
                  </div>
                ))}
              </div>
            )}

            {/* Package manager commands */}
            {activeSuitePlan.packageManagerCommands.length > 0 && (
              <div className="row-wrap">
                {activeSuitePlan.packageManagerCommands.map((pm) => (
                  <button
                    key={pm.command}
                    type="button"
                    className="btn btn-sm mono"
                    onClick={() => navigator.clipboard?.writeText(pm.command)}
                  >
                    <Copy size={12} /> {pm.manager}: {pm.command}
                  </button>
                ))}
              </div>
            )}

            <div className="row-between">
              <div style={{ fontSize: 12.2, color: 'var(--text-secondary)' }}>
                <CheckSquare size={14} style={{ verticalAlign: 'middle', marginRight: 5 }} />
                {t(
                  lang,
                  `已选 ${activeSuitePlan.artifacts.filter((a) => a.selected).length} 项 · 预计释放 ${formatBytesCompact(selectedSuiteBytes)}`,
                  `Selected ${activeSuitePlan.artifacts.filter((a) => a.selected).length} items · ~${formatBytesCompact(selectedSuiteBytes)}`
                )}
              </div>
              <button
                type="button"
                className="btn btn-danger"
                disabled={selectedSuiteBytes === 0 && activeSuitePlan.artifacts.every((a) => !a.selected)}
                onClick={handleExecuteSuiteTrash}
              >
                <Trash2 size={14} />
                {t(lang, `移入系统回收站 (${formatBytesCompact(selectedSuiteBytes)})`, `Move to Recycle Bin (${formatBytesCompact(selectedSuiteBytes)})`)}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Recycle Ledger Modal */}
      {showTrashModal && (
        <div className="mo-modal-backdrop" onClick={() => setShowTrashModal(false)}>
          <div className="mo-modal stack-md" onClick={(e) => e.stopPropagation()}>
            <div className="row-between">
              <h3 style={{ fontSize: 15.5, fontWeight: 700 }}>{t(lang, '系统回收站移入记录（100% 可逆）', 'Recycle Bin History (100% Reversible)')}</h3>
              <button type="button" className="btn btn-icon" onClick={() => setShowTrashModal(false)}>
                <X size={15} />
              </button>
            </div>
            {trashedRecords.length === 0 ? (
              <div className="glass-card-sub" style={{ color: 'var(--text-secondary)' }}>
                {t(lang, '暂无清理记录。MO-Clean 绝不静默粉碎任何文件。', 'No trashed items yet. MO-Clean never permanently shreds files.')}
              </div>
            ) : (
              trashedRecords.map((r) => (
                <div key={r.id} className="glass-card-sub row-between">
                  <div>
                    <strong>{r.name}</strong>
                    <div className="mono" style={{ fontSize: 11.2, color: 'var(--text-muted)' }}>{r.originalPath}</div>
                  </div>
                  <span className="pill pill-emerald mono">{formatBytesCompact(r.sizeBytes)}</span>
                </div>
              ))
            )}
          </div>
        </div>
      )}
    </div>
  );
};
