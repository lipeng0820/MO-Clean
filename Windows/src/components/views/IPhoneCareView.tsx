import React, { useState } from 'react';
import { BatteryCharging, CheckCircle2, RefreshCw, Smartphone, Terminal, Trash2 } from 'lucide-react';
import { formatBytesCompact } from '../../../shared/formatters';
import { t } from '../../i18n/translations';
import type { AppLanguage, IPhoneWindowsSnapshot } from '../../../shared/types';

interface IPhoneCareViewProps {
  lang: AppLanguage;
  snapshot: IPhoneWindowsSnapshot | null;
  loading: boolean;
  onScan: () => void;
  onTrashBackup: (path: string) => Promise<void>;
}

export const IPhoneCareView: React.FC<IPhoneCareViewProps> = ({
  lang,
  snapshot,
  loading,
  onScan,
  onTrashBackup,
}) => {
  const [showLogs, setShowLogs] = useState(false);

  return (
    <div className="stack-lg">
      <div className="glass-card row-between">
        <div className="row">
          <Smartphone size={20} color="var(--sky)" />
          <div>
            <h2 style={{ fontSize: 16, fontWeight: 720 }}>{t(lang, 'iPhone 深度体检与 Windows 备份减负', 'iPhone Care & Windows Backup Relief')}</h2>
            <p style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
              {t(
                lang,
                '免越狱只读检测 USB iPhone 状态、清理 C: 盘沉重的历史 MobileSync 整机备份（安全移入回收站），并提供手机端减负清单。',
                'Jailbreak-free USB telemetry, safe C: drive MobileSync backup cleanup via Recycle Bin, plus guided on-device relief.'
              )}
            </p>
          </div>
        </div>
        <div className="row">
          <button type="button" className="btn btn-sm" onClick={() => setShowLogs(!showLogs)}>
            <Terminal size={13} /> {t(lang, '诊断日志', 'Debug Log')}
          </button>
          <button type="button" className="btn btn-primary" disabled={loading} onClick={onScan}>
            <RefreshCw size={14} /> {loading ? t(lang, '检测中…', 'Scanning…') : t(lang, '检测 iPhone 与本机备份', 'Scan iPhone & Backups')}
          </button>
        </div>
      </div>

      {snapshot && (
        <>
          <div className="grid-2">
            <div className="glass-card stack-sm">
              <div className="row-between">
                <strong>{snapshot.deviceConnected ? snapshot.deviceName : t(lang, '未连接 USB iPhone', 'No USB iPhone Detected')}</strong>
                <span className={`pill ${snapshot.appleDriverInstalled ? 'pill-emerald' : 'pill-amber'}`}>
                  Apple Mobile Device: {snapshot.appleDriverInstalled ? 'Ready' : 'Not Installed'}
                </span>
              </div>
              {snapshot.deviceConnected ? (
                <div className="row-wrap mono" style={{ fontSize: 12.2, color: 'var(--text-secondary)' }}>
                  <span>{snapshot.productType}</span>
                  <span>·</span>
                  <span>iOS {snapshot.iosVersion}</span>
                  {snapshot.batteryHealthPct !== null && (
                    <>
                      <span>·</span>
                      <span className="row" style={{ gap: 4 }}>
                        <BatteryCharging size={14} color="var(--emerald)" /> {snapshot.batteryHealthPct}% ({snapshot.batteryCycles} cycles)
                      </span>
                    </>
                  )}
                </div>
              ) : (
                <p style={{ fontSize: 12.2, color: 'var(--text-secondary)' }}>
                  {t(
                    lang,
                    '如需在 Windows 读取 USB iPhone 信息，请在 Microsoft Store 安装 Apple Devices，并在「依赖与插件」安装可选的 libimobiledevice。',
                    'Install Apple Devices from Microsoft Store and optional libimobiledevice from Dependencies for USB iPhone telemetry.'
                  )}
                </p>
              )}
              {snapshot.storageTotalBytes > 0 && (
                <div className="stack-sm" style={{ gap: 4 }}>
                  <div className="progress-track">
                    <div
                      className="progress-fill"
                      style={{
                        width: `${Math.round(((snapshot.storageTotalBytes - snapshot.storageFreeBytes) / snapshot.storageTotalBytes) * 100)}%`,
                      }}
                    />
                  </div>
                  <div className="mono" style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>
                    {t(
                      lang,
                      `剩余可用 ${formatBytesCompact(snapshot.storageFreeBytes)} / 总计 ${formatBytesCompact(snapshot.storageTotalBytes)}`,
                      `${formatBytesCompact(snapshot.storageFreeBytes)} free of ${formatBytesCompact(snapshot.storageTotalBytes)}`
                    )}
                  </div>
                </div>
              )}
            </div>

            <div className="glass-card stack-sm">
              <strong style={{ fontSize: 14 }}>{t(lang, 'Windows 本机历史 iOS 备份（常占 C: 盘数十 GB）', 'Local Windows iOS Backups (Often Tens of GB on C:)')}</strong>
              {snapshot.localWindowsBackups.length === 0 ? (
                <div className="glass-card-sub" style={{ color: 'var(--emerald)' }}>
                  <CheckCircle2 size={14} style={{ verticalAlign: 'middle', marginRight: 6 }} />
                  {t(lang, 'C: 盘未发现冗余的 MobileSync 历史备份。', 'No obsolete MobileSync backups found on C: drive.')}
                </div>
              ) : (
                snapshot.localWindowsBackups.map((bk) => (
                  <div key={bk.id} className="glass-card-sub row-between">
                    <div>
                      <strong>{bk.deviceName}</strong>
                      <div className="mono" style={{ fontSize: 11.2, color: 'var(--text-muted)' }}>{bk.path}</div>
                    </div>
                    <div className="row">
                      <strong className="mono" style={{ color: 'var(--amber)' }}>{formatBytesCompact(bk.sizeBytes)}</strong>
                      <button type="button" className="btn btn-danger btn-sm" onClick={() => onTrashBackup(bk.path)}>
                        <Trash2 size={12} /> {t(lang, '移入回收站', 'Recycle')}
                      </button>
                    </div>
                  </div>
                ))
              )}
            </div>
          </div>

          <div className="glass-card stack-sm">
            <h3 style={{ fontSize: 14, fontWeight: 700 }}>{t(lang, '手机端空间减负安全指南', 'Safe On-Device iPhone Relief Checklist')}</h3>
            {snapshot.guidedStepsZh.map((step, i) => (
              <div key={i} className="glass-card-sub" style={{ fontSize: 12.5 }}>
                {i + 1}. {t(lang, step, snapshot.guidedStepsEn[i] || step)}
              </div>
            ))}
          </div>

          {showLogs && (
            <div className="code-box">{snapshot.debugLogs.join('\n')}</div>
          )}
        </>
      )}
    </div>
  );
};
