import type { AppLanguage, MOSection } from '../../shared/types';

export const SUPPORTED_LANGUAGES: { code: AppLanguage; label: string }[] = [
  { code: 'auto', label: 'Auto' },
  { code: 'zh-Hans', label: '简体中文' },
  { code: 'en', label: 'English' },
  { code: 'ja', label: '日本語' },
  { code: 'fr', label: 'Français' },
  { code: 'ru', label: 'Русский' },
  { code: 'es', label: 'Español' },
  { code: 'de', label: 'Deutsch' },
  { code: 'ko', label: '한국어' },
];

export function resolveEffectiveLang(lang: AppLanguage): 'zh' | 'en' {
  if (lang === 'zh-Hans') return 'zh';
  if (lang === 'auto') {
    const nav = typeof navigator !== 'undefined' ? navigator.language.toLowerCase() : 'zh';
    return nav.startsWith('zh') ? 'zh' : 'en';
  }
  return 'en';
}

export const SECTION_LABELS: Record<MOSection, { zh: string; en: string; ja: string; ko: string; de: string; fr: string; es: string; ru: string }> = {
  onboarding: {
    zh: '首次引导与授权',
    en: 'Onboarding & Auth',
    ja: '初期設定と権限',
    ko: '초기 설정 및 권한',
    de: 'Einrichtung & Rechte',
    fr: 'Accueil & Droits',
    es: 'Inicio y Permisos',
    ru: 'Настройка и права',
  },
  dependencies: {
    zh: '依赖与插件',
    en: 'Dependencies',
    ja: '依存関係とプラグイン',
    ko: '의존성 및 플러그인',
    de: 'Abhängigkeiten',
    fr: 'Dépendances',
    es: 'Dependencias',
    ru: 'Зависимости',
  },
  overview: {
    zh: '体检总览',
    en: 'Overview',
    ja: '診断サマリー',
    ko: '진단 개요',
    de: 'Übersicht',
    fr: 'Vue d’ensemble',
    es: 'Resumen',
    ru: 'Обзор',
  },
  audit: {
    zh: '分板块体检清单',
    en: 'Audit Checklist',
    ja: '詳細診断リスト',
    ko: '상세 진단 목록',
    de: 'Diagnose-Module',
    fr: 'Audit détaillé',
    es: 'Lista de auditoría',
    ru: 'Детальный аудит',
  },
  fileCleaner: {
    zh: '文件清理',
    en: 'File Cleaner',
    ja: 'ファイル整理',
    ko: '파일 정리',
    de: 'Speicher-Cleaner',
    fr: 'Nettoyage disque',
    es: 'Limpiador de disco',
    ru: 'Очистка диска',
  },
  iphoneCare: {
    zh: 'iPhone 体检',
    en: 'iPhone Care',
    ja: 'iPhone 診断',
    ko: 'iPhone 진단',
    de: 'iPhone-Pflege',
    fr: 'Soin iPhone',
    es: 'Salud de iPhone',
    ru: 'Диагностика iPhone',
  },
  aiForensics: {
    zh: 'AI 辅助诊断',
    en: 'AI Forensics',
    ja: 'AI 深度診断',
    ko: 'AI 심층 진단',
    de: 'AI-Forensik',
    fr: 'Diagnostic IA',
    es: 'Forense IA',
    ru: 'ИИ-диагностика',
  },
  workbench: {
    zh: '安全干预工作台',
    en: 'Safe Workbench',
    ja: '安全修復ワークベンチ',
    ko: '안전 복구 워크벤치',
    de: 'Sicherheits-Workbench',
    fr: 'Atelier sécurisé',
    es: 'Mesa segura',
    ru: 'Безопасный ремонт',
  },
  report: {
    zh: '执行报告与回滚',
    en: 'Report & Rollback',
    ja: 'レポートと復元',
    ko: '리포트 및 롤백',
    de: 'Bericht & Rollback',
    fr: 'Rapport & Retour',
    es: 'Informe y Reversión',
    ru: 'Отчёт и откат',
  },
};

export function sectionTitle(section: MOSection, lang: AppLanguage): string {
  const row = SECTION_LABELS[section];
  if (lang === 'zh-Hans') return row.zh;
  if (lang === 'en') return row.en;
  if (lang === 'ja') return row.ja;
  if (lang === 'ko') return row.ko;
  if (lang === 'de') return row.de;
  if (lang === 'fr') return row.fr;
  if (lang === 'es') return row.es;
  if (lang === 'ru') return row.ru;
  return resolveEffectiveLang(lang) === 'zh' ? row.zh : row.en;
}

export function t(lang: AppLanguage, zh: string, en: string): string {
  return resolveEffectiveLang(lang) === 'zh' ? zh : en;
}
