import React, { useState } from 'react';
import {
  Bot,
  Eye,
  KeyRound,
  Send,
  ShieldCheck,
  Sparkles,
  Wifi,
  X,
} from 'lucide-react';
import { MarkdownView } from '../common/MarkdownView';
import { PROVIDER_DEFAULTS } from '../../../shared/formatters';
import { t } from '../../i18n/translations';
import type {
  AIChatMessage,
  AntigravityStatus,
  AppLanguage,
  AuditSnapshot,
  LLMConfig,
  LLMProviderId,
} from '../../../shared/types';

interface AIForensicsViewProps {
  lang: AppLanguage;
  snapshot: AuditSnapshot | null;
  config: LLMConfig;
  antigravityStatus: AntigravityStatus | null;
  deepReport: string;
  isRunningAI: boolean;
  aiError: string | null;
  chatMessages: AIChatMessage[];
  onChangeConfig: (c: LLMConfig) => void;
  onSaveKey: (provider: string, key: string) => Promise<void>;
  onTestConnection: () => Promise<{ ok: boolean; message: string }>;
  onPreviewPayload: () => Promise<string>;
  onGenerateDeepReport: () => Promise<void>;
  onSendChat: (q: string) => Promise<void>;
  onOpenExternal: (url: string) => void;
}

const API_PROVIDERS: LLMProviderId[] = ['utoken', 'gemini', 'openai', 'openrouter', 'ollama', 'custom'];

export const AIForensicsView: React.FC<AIForensicsViewProps> = ({
  lang,
  snapshot,
  config,
  antigravityStatus,
  deepReport,
  isRunningAI,
  aiError,
  chatMessages,
  onChangeConfig,
  onSaveKey,
  onTestConnection,
  onPreviewPayload,
  onGenerateDeepReport,
  onSendChat,
  onOpenExternal,
}) => {
  const [apiKeyInput, setApiKeyInput] = useState('');
  const [connMsg, setConnMsg] = useState<string | null>(null);
  const [payloadPreview, setPayloadPreview] = useState<string | null>(null);
  const [question, setQuestion] = useState('');

  const handleModeSwitch = (mode: 'acp' | 'api') => {
    if (mode === 'acp') {
      onChangeConfig({ ...config, mode: 'acp', provider: 'antigravity_acp', model: 'gemini-4-neon' });
    } else {
      const nextProv: LLMProviderId = config.provider === 'antigravity_acp' ? 'utoken' : config.provider;
      const def = PROVIDER_DEFAULTS[nextProv];
      onChangeConfig({ ...config, mode: 'api', provider: nextProv, baseUrl: def.baseUrl, model: def.defaultModel });
    }
  };

  const handleProviderChange = (provider: LLMProviderId) => {
    const def = PROVIDER_DEFAULTS[provider];
    onChangeConfig({ ...config, mode: 'api', provider, baseUrl: def.baseUrl, model: def.defaultModel });
  };

  return (
    <div className="stack-lg">
      {/* Mutually Exclusive Dual-Mode AI Selector */}
      <div className="glass-card stack-md">
        <div className="row-between">
          <div className="row">
            <Bot size={19} color="var(--emerald)" />
            <div>
              <h2 style={{ fontSize: 15.5, fontWeight: 720 }}>{t(lang, 'AI 辅助深度取证引擎', 'AI Forensic Diagnostics Engine')}</h2>
              <p style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                {t(
                  lang,
                  '发送前强制经过本地 PrivacyRedactor 脱敏用户名、主机名、IP 与 SID；API Key 经 Windows DPAPI 加密存储（零启动弹窗）。',
                  'PrivacyRedactor strips username, hostname, IPs & SIDs locally before any request; keys stored in Windows DPAPI.'
                )}
              </p>
            </div>
          </div>

          <div className="segmented">
            <button type="button" className={config.mode === 'acp' ? 'active' : ''} onClick={() => handleModeSwitch('acp')}>
              {t(lang, '本机 Antigravity (官方 ACP)', 'Local Antigravity (ACP)')}
            </button>
            <button type="button" className={config.mode === 'api' ? 'active' : ''} onClick={() => handleModeSwitch('api')}>
              {t(lang, 'API Key / 本地 Ollama', 'API Key / Local Ollama')}
            </button>
          </div>
        </div>

        {config.mode === 'acp' ? (
          <div className="glass-card-sub row-between" style={{ gap: 16 }}>
            <div className="stack-sm" style={{ gap: 4 }}>
              <div className="row-wrap">
                <ShieldCheck size={16} color="var(--emerald)" />
                <strong>{antigravityStatus?.modelLabel || 'Gemini 4 Neon · Extra High (ACP)'}</strong>
                <span className={`pill ${antigravityStatus?.installed ? 'pill-emerald' : 'pill-amber'}`}>
                  {antigravityStatus?.installed ? t(lang, '官方 ACP 已就绪', 'ACP Ready') : t(lang, '未检测到 agy', 'agy Not Found')}
                </span>
              </div>
              <p style={{ fontSize: 12.2, color: 'var(--text-secondary)' }}>
                {t(
                  lang,
                  antigravityStatus?.statusTextZh || '通过官方 agy acp --sandbox 只读协议调用，零接触 OAuth 凭证。',
                  antigravityStatus?.statusTextEn || 'Invokes official read-only agy acp --sandbox with zero OAuth touch.'
                )}
              </p>
            </div>
            <button
              type="button"
              className="btn btn-sm"
              onClick={async () => {
                const res = await onTestConnection();
                setConnMsg(res.message);
              }}
            >
              <Wifi size={13} /> {t(lang, '测试连通性', 'Test Connection')}
            </button>
          </div>
        ) : (
          <div className="glass-card-sub stack-md">
            <div className="row-wrap">
              {API_PROVIDERS.map((p) => (
                <button
                  key={p}
                  type="button"
                  className={`btn btn-sm ${config.provider === p ? 'btn-emerald' : ''}`}
                  onClick={() => handleProviderChange(p)}
                >
                  {PROVIDER_DEFAULTS[p].label}
                </button>
              ))}
            </div>

            {config.provider === 'utoken' && (
              <div className="row-between" style={{ fontSize: 12.2, padding: '8px 10px', borderRadius: 9, background: 'rgba(31,186,138,0.1)' }}>
                <span>
                  {t(
                    lang,
                    '新用户通过 MO-Clean 应用内通道注册 uToken.me 可获赠 $1 体验金，直连体验 Gemini 4 Neon 系统诊断。',
                    'New MO-Clean users receive $1 starter credit on uToken.me to try Gemini 4 Neon diagnostics.'
                  )}
                </span>
                <button
                  type="button"
                  className="btn btn-emerald btn-sm"
                  onClick={() => onOpenExternal('https://www.utoken.me/sign-up?aff=j7Rn')}
                >
                  {t(lang, '应用内领取 $1 体验金', 'Claim $1 Credit')}
                </button>
              </div>
            )}

            <div className="grid-3">
              <div className="stack-sm" style={{ gap: 4 }}>
                <label style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>Base URL</label>
                <input
                  className="mo-input mono"
                  value={config.baseUrl}
                  onChange={(e) => onChangeConfig({ ...config, baseUrl: e.target.value })}
                />
              </div>
              <div className="stack-sm" style={{ gap: 4 }}>
                <label style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>Model</label>
                <input
                  className="mo-input mono"
                  value={config.model}
                  onChange={(e) => onChangeConfig({ ...config, model: e.target.value })}
                />
              </div>
              <div className="stack-sm" style={{ gap: 4 }}>
                <label style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>
                  API Key {config.hasSavedApiKey ? t(lang, '（已加密保存）', '(Saved in DPAPI)') : ''}
                </label>
                <div className="row" style={{ gap: 6 }}>
                  <input
                    type="password"
                    className="mo-input"
                    style={{ flex: 1 }}
                    placeholder={config.provider === 'ollama' ? 'Ollama 本地无需 Key' : 'sk-...'}
                    value={apiKeyInput}
                    onChange={(e) => setApiKeyInput(e.target.value)}
                  />
                  <button
                    type="button"
                    className="btn btn-sm"
                    onClick={async () => {
                      await onSaveKey(config.provider, apiKeyInput);
                      setApiKeyInput('');
                      setConnMsg(t(lang, 'API Key 已通过 DPAPI 加密保存', 'Key saved securely via DPAPI'));
                    }}
                  >
                    <KeyRound size={13} /> {t(lang, '保存', 'Save')}
                  </button>
                </div>
              </div>
            </div>

            <div className="row-between">
              <span style={{ fontSize: 12, color: 'var(--emerald)' }}>{connMsg || ''}</span>
              <button
                type="button"
                className="btn btn-sm"
                onClick={async () => {
                  const res = await onTestConnection();
                  setConnMsg(res.message);
                }}
              >
                <Wifi size={13} /> {t(lang, '测试连通性', 'Test Connection')}
              </button>
            </div>
          </div>
        )}

        <div className="row-wrap">
          <button
            type="button"
            className="btn btn-primary"
            disabled={!snapshot || isRunningAI}
            onClick={onGenerateDeepReport}
          >
            <Sparkles size={14} />
            {isRunningAI ? t(lang, 'AI 正在关联根因…', 'Analyzing Snapshot…') : t(lang, '生成脱敏 AI 深度取证报告', 'Generate Redacted AI Report')}
          </button>
          <button
            type="button"
            className="btn"
            disabled={!snapshot}
            onClick={async () => setPayloadPreview(await onPreviewPayload())}
          >
            <Eye size={14} />
            {t(lang, '预览脱敏 JSON 载荷', 'Preview Redacted JSON')}
          </button>
        </div>

        {aiError && <div style={{ color: 'var(--coral)', fontSize: 12.5 }}>{aiError}</div>}
      </div>

      {/* Rendered Markdown Deep Report */}
      {deepReport && (
        <div className="glass-card stack-sm">
          <MarkdownView content={deepReport} />
        </div>
      )}

      {/* Contextual Follow-Up Chat */}
      <div className="glass-card stack-md">
        <strong style={{ fontSize: 14 }}>{t(lang, '上下文追问（基于脱敏系统快照）', 'Contextual Follow-Up Q&A')}</strong>
        {chatMessages.length > 0 && (
          <div className="stack-sm">
            {chatMessages.map((m) => (
              <div
                key={m.id}
                className="glass-card-sub"
                style={{
                  borderColor: m.role === 'user' ? 'rgba(41,163,240,0.35)' : 'rgba(31,186,138,0.35)',
                }}
              >
                <div className="row-between" style={{ marginBottom: 6, fontSize: 11.2, color: 'var(--text-muted)' }}>
                  <strong>{m.role === 'user' ? t(lang, '你', 'You') : `MO AI · ${m.model || config.model}`}</strong>
                  <span className="mono">{m.timestamp}</span>
                </div>
                <MarkdownView content={m.content} />
              </div>
            ))}
          </div>
        )}
        <form
          className="row"
          onSubmit={async (e) => {
            e.preventDefault();
            if (!question.trim() || isRunningAI) return;
            const q = question.trim();
            setQuestion('');
            await onSendChat(q);
          }}
        >
          <input
            className="mo-input"
            style={{ flex: 1 }}
            placeholder={t(lang, '例如：KillerAnalyticsService 禁用后会影响有线网速吗？', 'e.g. Will disabling KillerAnalyticsService affect Ethernet speed?')}
            value={question}
            onChange={(e) => setQuestion(e.target.value)}
          />
          <button type="submit" className="btn btn-primary" disabled={isRunningAI || !question.trim()}>
            <Send size={14} /> {t(lang, '发送', 'Send')}
          </button>
        </form>
      </div>

      {/* Redacted Payload Preview Modal */}
      {payloadPreview && (
        <div className="mo-modal-backdrop" onClick={() => setPayloadPreview(null)}>
          <div className="mo-modal stack-md" style={{ width: 'min(740px, 95vw)' }} onClick={(e) => e.stopPropagation()}>
            <div className="row-between">
              <strong style={{ fontSize: 15 }}>{t(lang, '发送前脱敏 JSON 全文预览（PrivacyRedactor）', 'Pre-Send Redacted JSON Payload Preview')}</strong>
              <button type="button" className="btn btn-icon" onClick={() => setPayloadPreview(null)}>
                <X size={15} />
              </button>
            </div>
            <div className="code-box" style={{ maxHeight: '62vh', overflowY: 'auto' }}>
              {payloadPreview}
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
