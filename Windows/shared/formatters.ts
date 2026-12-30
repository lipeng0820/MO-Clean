import type { LLMConfig } from './types';

export function formatBytesCompact(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return '0 B';
  if (bytes >= 1e12) return `${(bytes / 1e12).toFixed(2)} TB`;
  if (bytes >= 1e9) return `${(bytes / 1e9).toFixed(2)} GB`;
  if (bytes >= 1e6) return `${(bytes / 1e6).toFixed(1)} MB`;
  if (bytes >= 1e3) return `${(bytes / 1e3).toFixed(0)} KB`;
  return `${bytes} B`;
}

export const PROVIDER_DEFAULTS: Record<
  LLMConfig['provider'],
  { label: string; baseUrl: string; defaultModel: string; requiresKey: boolean }
> = {
  antigravity_acp: {
    label: 'Antigravity (Official ACP)',
    baseUrl: 'local://agy-acp-sandbox',
    defaultModel: 'gemini-4-neon',
    requiresKey: false,
  },
  gemini: {
    label: 'Google Gemini API',
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
    defaultModel: 'gemini-2.5-pro',
    requiresKey: true,
  },
  utoken: {
    label: 'uToken.me',
    baseUrl: 'https://api.utoken.me/v1',
    defaultModel: 'gemini-4-neon',
    requiresKey: true,
  },
  openai: {
    label: 'OpenAI',
    baseUrl: 'https://api.openai.com/v1',
    defaultModel: 'gpt-4.1',
    requiresKey: true,
  },
  openrouter: {
    label: 'OpenRouter',
    baseUrl: 'https://openrouter.ai/api/v1',
    defaultModel: 'google/gemini-2.5-pro',
    requiresKey: true,
  },
  custom: {
    label: 'Custom OpenAI-Compatible',
    baseUrl: 'https://api.openai.com/v1',
    defaultModel: 'gpt-4o-mini',
    requiresKey: true,
  },
  ollama: {
    label: 'Local Ollama (100% Offline)',
    baseUrl: 'http://127.0.0.1:11434/v1',
    defaultModel: 'qwen2.5:14b',
    requiresKey: false,
  },
};
