import Foundation
import Observation

public enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case system = "system"
    case zhHans = "zh-Hans"
    case english = "en"
    case japanese = "ja"
    case french = "fr"
    case russian = "ru"
    case spanish = "es"
    case german = "de"
    case korean = "ko"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "Auto (System)"
        case .zhHans: return "简体中文"
        case .english: return "English"
        case .japanese: return "日本語"
        case .french: return "Français"
        case .russian: return "Русский"
        case .spanish: return "Español"
        case .german: return "Deutsch"
        case .korean: return "한국어"
        }
    }

    public var shortToolbarLabel: String {
        switch self {
        case .system: return "Auto"
        case .zhHans: return "中文"
        case .english: return "EN"
        case .japanese: return "日本語"
        case .french: return "FR"
        case .russian: return "RU"
        case .spanish: return "ES"
        case .german: return "DE"
        case .korean: return "한국어"
        }
    }

    public var resolvedLanguage: AppLanguage {
        switch self {
        case .system:
            let preferred = (Locale.preferredLanguages.first ?? "en").lowercased()
            if preferred.hasPrefix("zh") { return .zhHans }
            if preferred.hasPrefix("ja") { return .japanese }
            if preferred.hasPrefix("fr") { return .french }
            if preferred.hasPrefix("ru") { return .russian }
            if preferred.hasPrefix("es") { return .spanish }
            if preferred.hasPrefix("de") { return .german }
            if preferred.hasPrefix("ko") { return .korean }
            return .english
        default:
            return self
        }
    }

    public var resolvedCode: String {
        resolvedLanguage.rawValue
    }
}

@MainActor
@Observable
public final class LocalizationManager {
    public static let shared = LocalizationManager()

    public var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: "mo.app.language")
        }
    }

    private init() {
        if let raw = UserDefaults.standard.string(forKey: "mo.app.language"),
           let saved = AppLanguage(rawValue: raw) {
            self.language = saved
        } else {
            self.language = .system
        }
    }

    public var resolvedLanguage: AppLanguage {
        language.resolvedLanguage
    }

    public var isChinese: Bool {
        resolvedLanguage == .zhHans
    }

    public var aiReplyLanguageInstruction: String {
        switch resolvedLanguage {
        case .zhHans: return "请使用简洁自然的简体中文回答。"
        case .english, .system: return "Respond in clear, concise English."
        case .japanese: return "自然で簡潔な日本語で回答してください。"
        case .french: return "Répondez en français clair et concis."
        case .russian: return "Отвечайте ясно и кратко на русском языке."
        case .spanish: return "Responde en español claro y conciso."
        case .german: return "Antworte auf klarem, prägnantem Deutsch."
        case .korean: return "명확하고 간결한 한국어로 답변해 주세요."
        }
    }

    public func t(_ zh: String, _ en: String) -> String {
        let lang = resolvedLanguage
        switch lang {
        case .zhHans:
            return zh
        case .english, .system:
            return en
        default:
            return L10nPhraseBook.translate(english: en, to: lang)
        }
    }

    public func s(_ key: L10nKey) -> String {
        let lang = resolvedLanguage
        if let localized = L10nCatalog.localized[key]?[lang] {
            return localized
        }
        let pair = L10nCatalog.table[key] ?? (key.rawValue, key.rawValue)
        return lang == .zhHans ? pair.0 : pair.1
    }
}

public enum L10nKey: String, Sendable {
    case navOnboarding
    case navDependencies
    case navOverview
    case navAudit
    case navFileCleaner
    case navIPhoneCare
    case navAIForensics
    case navWorkbench
    case navReport

    case safeModeBadge
    case runSafeAudit
    case stopAudit
    case auditIdle
    case auditRunning
    case auditDone

    case onboardingTitle
    case onboardingSubtitle
    case onboardingStartBtn
    case onboardingInstallSmartctl
    case onboardingOpenFDA

    case calmIndexTitle
    case experienceGapLabel
    case antiAnxietyNote
    case goToWorkbench
    case goToAI

    case workbenchTitle
    case workbenchSubtitle
    case inspectorTitle
    case executeSelected
    case authTitle
    case authSubtitle
    case authPasswordPlaceholder
    case authConfirmRun
    case authCancel
    case interruptNow
    case executionReportTitle
    case backupVaultTitle
    case rollbackAction
    case thinSnapshotsBtn
    case exportMarkdownBtn
}

public enum L10nCatalog {
    public static let table: [L10nKey: (String, String)] = [
        .navOnboarding: ("首次引导与授权", "Onboarding & Access"),
        .navDependencies: ("依赖与插件", "Dependencies & Plugins"),
        .navOverview: ("体检总览", "Overview"),
        .navAudit: ("分板块体检清单", "Audit Findings"),
        .navFileCleaner: ("文件清理", "File Cleaner"),
        .navIPhoneCare: ("iPhone 体检", "iPhone Care"),
        .navAIForensics: ("AI 辅助诊断", "AI Diagnostics"),
        .navWorkbench: ("安全干预工作台", "Intervention Workbench"),
        .navReport: ("执行报告与回滚", "Execution & Rollback"),

        .safeModeBadge: ("Safe-Mode 防卡死只读引擎", "Safe-Mode Freeze-Proof Engine"),
        .runSafeAudit: ("开始安全只读体检", "Run Safe Audit"),
        .stopAudit: ("立即停止体检", "Stop Audit"),
        .auditIdle: ("准备就绪", "Ready"),
        .auditRunning: ("正在安全采样...", "Sampling Safely..."),
        .auditDone: ("体检已完成", "Audit Complete"),

        .onboardingTitle: ("欢迎使用 MO — 让你的 Mac 回归宁静与从容", "Welcome to MO — Calm Care for Your Mac"),
        .onboardingSubtitle: ("所有检测严格只读且防卡死；所有权限与 AI 模型均透明可选，可随时跳过或在设置中微调。", "Strict read-only, freeze-proof diagnostics. Permissions and AI settings are transparent, skippable, and editable anytime."),
        .onboardingStartBtn: ("开始使用 MO", "Get Started"),
        .onboardingInstallSmartctl: ("通过 Homebrew 安装 smartmontools", "Install smartmontools via Homebrew"),
        .onboardingOpenFDA: ("打开系统隐私设置", "Open Full Disk Access"),

        .calmIndexTitle: ("五星平静体验指数", "Calm Health Index"),
        .experienceGapLabel: ("体验差距解读", "Experience Gap"),
        .antiAnxietyNote: ("MO 不追求刻意刷满 5.0★ —— 只要你的 Mac 流畅安静，保留你需要的常驻工具完全合理。", "MO never pushes you to chase 5.0★ — if your Mac feels calm and responsive, keeping the tools you rely on is completely fine."),
        .goToWorkbench: ("前往安全干预工作台", "Open Intervention Workbench"),
        .goToAI: ("进入 AI 辅助诊断", "Open AI Diagnostics"),

        .workbenchTitle: ("交互式安全干预工作台", "Interactive Intervention Workbench"),
        .workbenchSubtitle: ("由你精确决定清理什么、保留什么；五道本地关联预检已自动锁定受保护资产。", "Full control over what gets cleaned or kept. Five local pre-flight guardrails automatically protect active & user assets."),
        .inspectorTitle: ("执行前透明审查", "Pre-Flight Inspector"),
        .executeSelected: ("逐步验证密码并执行所选项", "Authenticate & Execute Selected"),
        .authTitle: ("执行前本机密码验证", "Local Administrator Verification"),
        .authSubtitle: ("为确保零误操作，MO 在每一项清理动作执行前都会重新校验你的本机登录密码，并实时展示命令输出，全程可一键打断。", "Before each action, MO freshly verifies your Mac login password, streams live terminal output, and allows immediate interruption at any second."),
        .authPasswordPlaceholder: ("输入本机登录密码", "Enter your Mac login password"),
        .authConfirmRun: ("验证密码并执行此项", "Verify & Run Action"),
        .authCancel: ("取消", "Cancel"),
        .interruptNow: ("立即打断执行", "Interrupt Immediately"),
        .executionReportTitle: ("执行复验报告与回滚保险箱", "Post-Execution Report & Rollback Vault"),
        .backupVaultTitle: ("配置回滚保险箱", "Backup & Rollback Vault"),
        .rollbackAction: ("一键还原", "Restore"),
        .thinSnapshotsBtn: ("安全瘦身 APFS 本地快照以立刻兑现空间", "Thin APFS Local Snapshots Now"),
        .exportMarkdownBtn: ("导出 Markdown 报告", "Export Markdown Report")
    ]

    /// Full 8-language catalog for every structured `L10nKey`.
    public static let localized: [L10nKey: [AppLanguage: String]] = [
        .navOnboarding: [
            .zhHans: "首次引导与授权", .english: "Onboarding & Access",
            .japanese: "初期設定と権限", .french: "Accueil & Accès",
            .russian: "Начало и права", .spanish: "Inicio y Permisos",
            .german: "Start & Rechte", .korean: "시작 및 권한"
        ],
        .navDependencies: [
            .zhHans: "依赖与插件", .english: "Dependencies & Plugins",
            .japanese: "依存関係とプラグイン", .french: "Dépendances & Plugins",
            .russian: "Плагины и утилиты", .spanish: "Dependencias y Plugins",
            .german: "Plugins & Tools", .korean: "의존성 및 플러그인"
        ],
        .navOverview: [
            .zhHans: "体检总览", .english: "Overview",
            .japanese: "診断サマリー", .french: "Vue d’ensemble",
            .russian: "Обзор системы", .spanish: "Resumen",
            .german: "Übersicht", .korean: "진단 요약"
        ],
        .navAudit: [
            .zhHans: "分板块体检清单", .english: "Audit Findings",
            .japanese: "詳細診断リスト", .french: "Résultats d’audit",
            .russian: "Детали проверки", .spanish: "Hallazgos",
            .german: "Prüfergebnisse", .korean: "상세 진단 목록"
        ],
        .navFileCleaner: [
            .zhHans: "文件清理", .english: "File Cleaner",
            .japanese: "ファイル整理", .french: "Nettoyeur",
            .russian: "Очистка файлов", .spanish: "Limpiador",
            .german: "Dateibereinigung", .korean: "파일 정리"
        ],
        .navIPhoneCare: [
            .zhHans: "iPhone 体检", .english: "iPhone Care",
            .japanese: "iPhone 診断", .french: "Diagnostic iPhone",
            .russian: "Проверка iPhone", .spanish: "Salud de iPhone",
            .german: "iPhone-Check", .korean: "iPhone 진단"
        ],
        .navAIForensics: [
            .zhHans: "AI 辅助诊断", .english: "AI Diagnostics",
            .japanese: "AI 診断", .french: "Diagnostic IA",
            .russian: "ИИ-диагностика", .spanish: "Diagnóstico IA",
            .german: "KI-Diagnose", .korean: "AI 진단"
        ],
        .navWorkbench: [
            .zhHans: "安全干预工作台", .english: "Intervention Workbench",
            .japanese: "安全メンテナンス", .french: "Atelier d’action",
            .russian: "Безопасная очистка", .spanish: "Panel de Intervención",
            .german: "Eingriffs-Werkbank", .korean: "안전 작업대"
        ],
        .navReport: [
            .zhHans: "执行报告与回滚", .english: "Execution & Rollback",
            .japanese: "実行レポートと復元", .french: "Rapport & Restauration",
            .russian: "Отчёт и откат", .spanish: "Informe y Reversión",
            .german: "Bericht & Rollback", .korean: "실행 보고 및 복원"
        ],
        .safeModeBadge: [
            .zhHans: "Safe-Mode 防卡死只读引擎", .english: "Safe-Mode Freeze-Proof Engine",
            .japanese: "Safe-Mode 読取専用エンジン", .french: "Moteur lecture seule sécurisé",
            .russian: "Безопасный движок чтения", .spanish: "Motor seguro de solo lectura",
            .german: "Schreibgeschützte Safe-Engine", .korean: "안전 읽기 전용 엔진"
        ],
        .runSafeAudit: [
            .zhHans: "开始安全只读体检", .english: "Run Safe Audit",
            .japanese: "安全診断を開始", .french: "Lancer l’audit",
            .russian: "Запустить проверку", .spanish: "Iniciar auditoría",
            .german: "Sicheren Scan starten", .korean: "안전 진단 시작"
        ],
        .stopAudit: [
            .zhHans: "立即停止体检", .english: "Stop Audit",
            .japanese: "診断を停止", .french: "Arrêter l’audit",
            .russian: "Остановить", .spanish: "Detener",
            .german: "Scan stoppen", .korean: "진단 중지"
        ],
        .auditIdle: [
            .zhHans: "准备就绪", .english: "Ready",
            .japanese: "準備完了", .french: "Prêt",
            .russian: "Готово", .spanish: "Listo",
            .german: "Bereit", .korean: "준비됨"
        ],
        .auditRunning: [
            .zhHans: "正在安全采样...", .english: "Sampling Safely...",
            .japanese: "安全にスキャン中...", .french: "Analyse en cours...",
            .russian: "Безопасный сбор...", .spanish: "Analizando...",
            .german: "Sichere Analyse...", .korean: "안전하게 분석 중..."
        ],
        .auditDone: [
            .zhHans: "体检已完成", .english: "Audit Complete",
            .japanese: "診断完了", .french: "Audit terminé",
            .russian: "Проверка завершена", .spanish: "Auditoría completa",
            .german: "Analyse abgeschlossen", .korean: "진단 완료"
        ],
        .onboardingTitle: [
            .zhHans: "欢迎使用 MO — 让你的 Mac 回归宁静与从容",
            .english: "Welcome to MO — Calm Care for Your Mac",
            .japanese: "MO へようこそ — Mac に静けさと安心を",
            .french: "Bienvenue dans MO — Sérénité pour votre Mac",
            .russian: "Добро пожаловать в MO — спокойная забота о Mac",
            .spanish: "Bienvenido a MO — Cuidado sereno para tu Mac",
            .german: "Willkommen bei MO — Ruhige Pflege für Ihren Mac",
            .korean: "MO에 오신 것을 환영합니다 — Mac을 평온하고 쾌적하게"
        ],
        .onboardingSubtitle: [
            .zhHans: "所有检测严格只读且防卡死；所有权限与 AI 模型均透明可选，可随时跳过或在设置中微调。",
            .english: "Strict read-only, freeze-proof diagnostics. Permissions and AI settings are transparent, skippable, and editable anytime.",
            .japanese: "すべての診断は読取専用でフリーズ防止。権限と AI 設定はいつでもスキップ・変更できます。",
            .french: "Diagnostics strictement en lecture seule. Autorisations et IA sont transparentes, facultatives et modifiables à tout moment.",
            .russian: "Диагностика строго только для чтения без зависаний. Права и ИИ прозрачны и настраиваются в любой момент.",
            .spanish: "Diagnósticos estrictos de solo lectura. Los permisos e IA son transparentes, opcionales y editables en cualquier momento.",
            .german: "Strikt schreibgeschützte Diagnose ohne Hänger. Rechte und KI sind transparent, überspringbar und jederzeit anpassbar.",
            .korean: "모든 진단은 읽기 전용이며 멈춤을 방지합니다. 권한과 AI 설정은 언제든 건너뛰거나 변경할 수 있습니다."
        ],
        .onboardingStartBtn: [
            .zhHans: "开始使用 MO", .english: "Get Started",
            .japanese: "MO を始める", .french: "Commencer",
            .russian: "Начать работу", .spanish: "Comenzar",
            .german: "Jetzt starten", .korean: "MO 시작하기"
        ],
        .onboardingInstallSmartctl: [
            .zhHans: "通过 Homebrew 安装 smartmontools", .english: "Install smartmontools via Homebrew",
            .japanese: "Homebrew で smartmontools をインストール", .french: "Installer smartmontools via Homebrew",
            .russian: "Установить smartmontools через Homebrew", .spanish: "Instalar smartmontools con Homebrew",
            .german: "smartmontools über Homebrew installieren", .korean: "Homebrew로 smartmontools 설치"
        ],
        .onboardingOpenFDA: [
            .zhHans: "打开系统隐私设置", .english: "Open Full Disk Access",
            .japanese: "フルディスクアクセスを開く", .french: "Ouvrir Accès complet au disque",
            .russian: "Открыть Доступ к диску", .spanish: "Abrir Acceso total al disco",
            .german: "Festplattenvollzugriff öffnen", .korean: "전체 디스크 접근 열기"
        ],
        .calmIndexTitle: [
            .zhHans: "五星平静体验指数", .english: "Calm Health Index",
            .japanese: "5つ星コンフォート指数", .french: "Indice de sérénité",
            .russian: "Индекс спокойствия", .spanish: "Índice de salud serena",
            .german: "Ruhe-Gesundheitsindex", .korean: "5성 평온 건강 지수"
        ],
        .experienceGapLabel: [
            .zhHans: "体验差距解读", .english: "Experience Gap",
            .japanese: "体感ギャップ解説", .french: "Analyse du ressenti",
            .russian: "Оценка комфорта", .spanish: "Análisis de experiencia",
            .german: "Erlebnis-Einordnung", .korean: "체감 차이 해설"
        ],
        .antiAnxietyNote: [
            .zhHans: "MO 不追求刻意刷满 5.0★ —— 只要你的 Mac 流畅安静，保留你需要的常驻工具完全合理。",
            .english: "MO never pushes you to chase 5.0★ — if your Mac feels calm and responsive, keeping the tools you rely on is completely fine.",
            .japanese: "MO は 5.0★ の満点を強制しません。Mac が静かで快適なら、普段使う常駐ツールはそのままで大丈夫です。",
            .french: "MO ne vous pousse pas vers 5.0★ — si votre Mac reste fluide et silencieux, garder vos outils habituels est tout à fait sain.",
            .russian: "MO не заставляет гнаться за 5.0★ — если Mac работает тихо и плавно, нужные фоновые утилиты можно смело оставить.",
            .spanish: "MO no te empuja a buscar 5.0★ — si tu Mac va fluido y silencioso, conservar tus herramientas habituales es totalmente válido.",
            .german: "MO zwingt nicht zu 5.0★ — wenn Ihr Mac ruhig und flüssig läuft, dürfen Ihre gewohnten Hintergrund-Tools gerne bleiben.",
            .korean: "MO는 5.0★ 만점을 강요하지 않습니다. Mac이 쾌적하고 조용하다면 평소 쓰는 상주 도구는 그대로 두셔도 됩니다."
        ],
        .goToWorkbench: [
            .zhHans: "前往安全干预工作台", .english: "Open Intervention Workbench",
            .japanese: "安全メンテナンスを開く", .french: "Ouvrir l’atelier d’action",
            .russian: "Открыть безопасную очистку", .spanish: "Abrir Panel de Intervención",
            .german: "Eingriffs-Werkbank öffnen", .korean: "안전 작업대 열기"
        ],
        .goToAI: [
            .zhHans: "进入 AI 辅助诊断", .english: "Open AI Diagnostics",
            .japanese: "AI 診断を開く", .french: "Ouvrir Diagnostic IA",
            .russian: "Открыть ИИ-диагностику", .spanish: "Abrir Diagnóstico IA",
            .german: "KI-Diagnose öffnen", .korean: "AI 진단 열기"
        ],
        .workbenchTitle: [
            .zhHans: "交互式安全干预工作台", .english: "Interactive Intervention Workbench",
            .japanese: "インタラクティブ安全メンテナンス", .french: "Atelier d’intervention sécurisé",
            .russian: "Интерактивная безопасная очистка", .spanish: "Panel interactivo de intervención",
            .german: "Interaktive Eingriffs-Werkbank", .korean: "대화형 안전 작업대"
        ],
        .workbenchSubtitle: [
            .zhHans: "由你精确决定清理什么、保留什么；五道本地关联预检已自动锁定受保护资产。",
            .english: "Full control over what gets cleaned or kept. Five local pre-flight guardrails automatically protect active & user assets.",
            .japanese: "削除と保持を細かく選択可能。5重の事前ガードが稼働中アプリとユーザー資産を自動保護します。",
            .french: "Contrôle total sur ce qui est nettoyé ou conservé. Cinq garde-fous locaux protègent vos actifs automatiquement.",
            .russian: "Полный контроль над очисткой и сохранением. Пять локальных защитных барьеров автоматически оберегают ваши данные.",
            .spanish: "Control total sobre qué limpiar o conservar. Cinco barreras locales protegen automáticamente tus activos.",
            .german: "Volle Kontrolle über Bereinigung und Erhalt. Fünf lokale Schutzprüfungen sichern aktive Nutzerdaten automatisch.",
            .korean: "정리할 항목과 유지할 항목을 직접 선택합니다. 5단계 로컬 사전 보호 장치가 사용자 자산을 자동 보호합니다."
        ],
        .inspectorTitle: [
            .zhHans: "执行前透明审查", .english: "Pre-Flight Inspector",
            .japanese: "実行前の詳細確認", .french: "Inspecteur pré-exécution",
            .russian: "Проверка перед запуском", .spanish: "Inspector previo",
            .german: "Vorab-Prüfung", .korean: "실행 전 투명 검토"
        ],
        .executeSelected: [
            .zhHans: "逐步验证密码并执行所选项", .english: "Authenticate & Execute Selected",
            .japanese: "パスワード認証して選択項目を実行", .french: "Authentifier et exécuter la sélection",
            .russian: "Подтвердить паролем и выполнить", .spanish: "Autenticar y ejecutar selección",
            .german: "Authentifizieren & Auswahl ausführen", .korean: "암호 인증 후 선택 항목 실행"
        ],
        .authTitle: [
            .zhHans: "执行前本机密码验证", .english: "Local Administrator Verification",
            .japanese: "実行前のローカルパスワード認証", .french: "Vérification du mot de passe local",
            .russian: "Проверка локального пароля Mac", .spanish: "Verificación local de administrador",
            .german: "Lokale Passwortbestätigung", .korean: "로컬 관리자 암호 확인"
        ],
        .authSubtitle: [
            .zhHans: "为确保零误操作，MO 在每一项清理动作执行前都会重新校验你的本机登录密码，并实时展示命令输出，全程可一键打断。",
            .english: "Before each action, MO freshly verifies your Mac login password, streams live terminal output, and allows immediate interruption at any second.",
            .japanese: "誤操作防止のため、各アクション前に Mac ログインパスワードを確認し、出力をリアルタイム表示（いつでも即時中断可能）。",
            .french: "Avant chaque action, MO vérifie votre mot de passe Mac, affiche la sortie en direct et permet une interruption immédiate.",
            .russian: "Перед каждым действием MO заново проверяет пароль Mac, показывает вывод терминала в реальном времени и позволяет прервать процесс.",
            .spanish: "Antes de cada acción, MO verifica tu contraseña de Mac, muestra la salida en vivo y permite interrumpir al instante.",
            .german: "Vor jeder Aktion prüft MO Ihr Mac-Passwort neu, zeigt Live-Terminal-Ausgaben und erlaubt jederzeitigen Abbruch.",
            .korean: "오작동 방지를 위해 각 작업 전 Mac 암호를 새로 확인하며, 실시간 출력을 표시하고 언제든 즉시 중단할 수 있습니다."
        ],
        .authPasswordPlaceholder: [
            .zhHans: "输入本机登录密码", .english: "Enter your Mac login password",
            .japanese: "Mac のログインパスワードを入力", .french: "Saisissez votre mot de passe Mac",
            .russian: "Введите пароль входа Mac", .spanish: "Introduce tu contraseña de Mac",
            .german: "Mac-Anmeldepasswort eingeben", .korean: "Mac 로그인 암호 입력"
        ],
        .authConfirmRun: [
            .zhHans: "验证密码并执行此项", .english: "Verify & Run Action",
            .japanese: "認証して実行", .french: "Vérifier et exécuter",
            .russian: "Проверить и выполнить", .spanish: "Verificar y ejecutar",
            .german: "Prüfen & ausführen", .korean: "확인 후 실행"
        ],
        .authCancel: [
            .zhHans: "取消", .english: "Cancel",
            .japanese: "キャンセル", .french: "Annuler",
            .russian: "Отмена", .spanish: "Cancelar",
            .german: "Abbrechen", .korean: "취소"
        ],
        .interruptNow: [
            .zhHans: "立即打断执行", .english: "Interrupt Immediately",
            .japanese: "今すぐ中断", .french: "Interrompre immédiatement",
            .russian: "Прервать немедленно", .spanish: "Interrumpir ahora",
            .german: "Sofort abbrechen", .korean: "즉시 중단"
        ],
        .executionReportTitle: [
            .zhHans: "执行复验报告与回滚保险箱", .english: "Post-Execution Report & Rollback Vault",
            .japanese: "実行後レポートと復元ボックス", .french: "Rapport post-exécution & coffre de restauration",
            .russian: "Отчёт проверки и хранилище отката", .spanish: "Informe posterior y bóveda de reversión",
            .german: "Nachprüfungsbericht & Rollback-Tresor", .korean: "실행 검증 보고서 및 복원 금고"
        ],
        .backupVaultTitle: [
            .zhHans: "配置回滚保险箱", .english: "Backup & Rollback Vault",
            .japanese: "バックアップ・復元ボックス", .french: "Coffre de sauvegarde et restauration",
            .russian: "Хранилище резервных копий", .spanish: "Bóveda de respaldo y reversión",
            .german: "Backup- & Rollback-Tresor", .korean: "백업 및 복원 금고"
        ],
        .rollbackAction: [
            .zhHans: "一键还原", .english: "Restore",
            .japanese: "復元", .french: "Restaurer",
            .russian: "Восстановить", .spanish: "Restaurar",
            .german: "Wiederherstellen", .korean: "복원"
        ],
        .thinSnapshotsBtn: [
            .zhHans: "安全瘦身 APFS 本地快照以立刻兑现空间", .english: "Thin APFS Local Snapshots Now",
            .japanese: "APFS ローカルスナップショットを安全に整理", .french: "Alléger les instantanés locaux APFS",
            .russian: "Очистить локальные снимки APFS", .spanish: "Reducir instantáneas locales APFS",
            .german: "Lokale APFS-Snapshots sicher ausdünnen", .korean: "APFS 로컬 스냅샷 안전 정리"
        ],
        .exportMarkdownBtn: [
            .zhHans: "导出 Markdown 报告", .english: "Export Markdown Report",
            .japanese: "Markdown レポートを出力", .french: "Exporter le rapport Markdown",
            .russian: "Экспорт отчёта Markdown", .spanish: "Exportar informe Markdown",
            .german: "Markdown-Bericht exportieren", .korean: "Markdown 보고서 내보내기"
        ]
    ]
}

/// Idiomatic phrase-book lookup translating `l10n.t(zh, en)` UI strings cleanly into
/// Japanese, French, Russian, Spanish, German, and Korean (with graceful English fallback).
public enum L10nPhraseBook {
    public static func translate(english: String, to lang: AppLanguage) -> String {
        if let entry = phrases[english], let hit = entry[lang] {
            return hit
        }
        return english
    }

    private static let phrases: [String: [AppLanguage: String]] = [
        // Sidebar & Toolbar
        "Calm Mac Forensics": [
            .japanese: "Mac 静音ヘルスケア", .french: "Santé Mac sereine", .russian: "Спокойный доктор Mac",
            .spanish: "Salud serena de Mac", .german: "Ruhige Mac-Diagnose", .korean: "Mac 평온 건강 집사"
        ],
        "Calm Principle": [
            .japanese: "アンチ不安ポリシー", .french: "Principe anti-anxiété", .russian: "Без лишней тревоги",
            .spanish: "Principio anti-ansiedad", .german: "Anti-Angst-Prinzip", .korean: "불안 제로 원칙"
        ],
        "Hide Sidebar (⌥⌘S)": [
            .japanese: "サイドバーを隠す (⌥⌘S)", .french: "Masquer la barre latérale (⌥⌘S)", .russian: "Скрыть боковую панель (⌥⌘S)",
            .spanish: "Ocultar barra lateral (⌥⌘S)", .german: "Seitenleiste ausblenden (⌥⌘S)", .korean: "사이드바 숨기기 (⌥⌘S)"
        ],
        "Show Sidebar (⌥⌘S)": [
            .japanese: "サイドバーを表示 (⌥⌘S)", .french: "Afficher la barre latérale (⌥⌘S)", .russian: "Показать боковую панель (⌥⌘S)",
            .spanish: "Mostrar barra lateral (⌥⌘S)", .german: "Seitenleiste einblenden (⌥⌘S)", .korean: "사이드바 표시 (⌥⌘S)"
        ],
        "Switch Interface Language": [
            .japanese: "表示言語を切り替え", .french: "Changer la langue", .russian: "Сменить язык интерфейса",
            .spanish: "Cambiar idioma", .german: "Sprache wechseln", .korean: "인터페이스 언어 전환"
        ],
        "Stop Running Audit": [
            .japanese: "実行中の診断を停止", .french: "Arrêter l’audit en cours", .russian: "Остановить проверку",
            .spanish: "Detener auditoría actual", .german: "Laufenden Scan stoppen", .korean: "진행 중인 진단 중지"
        ],
        "Run Freeze-Proof Read-Only System Audit": [
            .japanese: "読取専用の安全システム診断を実行", .french: "Lancer l’audit système en lecture seule", .russian: "Запустить безопасную проверку (только чтение)",
            .spanish: "Ejecutar auditoría de solo lectura", .german: "Schreibgeschützte Systemprüfung starten", .korean: "읽기 전용 안전 시스템 진단 실행"
        ],
        "Visit EZmodel Official Website (https://ezmodel.cloud)": [
            .japanese: "EZmodel 公式サイトへ (https://ezmodel.cloud)", .french: "Visiter le site EZmodel (https://ezmodel.cloud)", .russian: "Открыть сайт EZmodel (https://ezmodel.cloud)",
            .spanish: "Visitar sitio oficial EZmodel (https://ezmodel.cloud)", .german: "EZmodel Website öffnen (https://ezmodel.cloud)", .korean: "EZmodel 공식 웹사이트 방문 (https://ezmodel.cloud)"
        ],

        // Onboarding & System Permissions Hub
        "Replay Intro": [
            .japanese: "イントロを再再生", .french: "Rejouer l’intro", .russian: "Повторить заставку",
            .spanish: "Repetir intro", .german: "Intro abspielen", .korean: "인트로 다시 보기"
        ],
        "3-Step Guide": [
            .japanese: "3ステップ", .french: "Guide 3 étapes", .russian: "3 шага",
            .spanish: "Guía 3 pasos", .german: "3-Schritte", .korean: "3단계 안내"
        ],
        "All Settings": [
            .japanese: "すべて展開", .french: "Tout afficher", .russian: "Все сразу",
            .spanish: "Todo visible", .german: "Alle Optionen", .korean: "모두 펼치기"
        ],
        "Back": [
            .japanese: "戻る", .french: "Précédent", .russian: "Назад",
            .spanish: "Atrás", .german: "Zurück", .korean: "이전"
        ],
        "Skip Step": [
            .japanese: "スキップ", .french: "Ignorer", .russian: "Пропустить",
            .spanish: "Omitir", .german: "Überspringen", .korean: "건너뛰기"
        ],
        "Next Step": [
            .japanese: "次へ", .french: "Suivant", .russian: "Далее",
            .spanish: "Siguiente", .german: "Weiter", .korean: "다음"
        ],
        "Finish & Run First Safe Audit": [
            .japanese: "設定を完了して初回診断を開始", .french: "Terminer et lancer le premier audit", .russian: "Завершить и запустить проверку",
            .spanish: "Finalizar e iniciar auditoría", .german: "Abschließen & ersten Scan starten", .korean: "안내 완료 후 첫 안전 진단 시작"
        ],
        "Got It": [
            .japanese: "了解しました", .french: "Compris", .russian: "Понятно",
            .spanish: "Entendido", .german: "Verstanden", .korean: "확인했습니다"
        ],
        "1 · System Permissions": [
            .japanese: "1 · システム権限", .french: "1 · Autorisations", .russian: "1 · Права системы",
            .spanish: "1 · Permisos", .german: "1 · Systemrechte", .korean: "1 · 시스템 권한"
        ],
        "2 · AI Model Setup": [
            .japanese: "2 · AI モデル設定", .french: "2 · Modèle IA", .russian: "2 · Настройка ИИ",
            .spanish: "2 · Modelo IA", .german: "2 · KI-Modell", .korean: "2 · AI 모델 설정"
        ],
        "3 · Intent & Start": [
            .japanese: "3 · 運用スタイル", .french: "3 · Préférences", .russian: "3 · Сценарий и старт",
            .spanish: "3 · Preferencias", .german: "3 · Profil & Start", .korean: "3 · 환경 설정 및 시작"
        ],
        "Quick Grant Tip: Drag MO.app Directly into System Settings": [
            .japanese: "かんたん権限付与：MO.app アイコンをシステム設定へ直接ドラッグ",
            .french: "Astuce rapide : glissez MO.app directement dans Réglages Système",
            .russian: "Быстрая выдача прав: перетащите значок MO.app прямо в Системные настройки",
            .spanish: "Consejo rápido: arrastra MO.app directamente a Ajustes del Sistema",
            .german: "Schnell-Tipp: MO.app-Symbol direkt in die Systemeinstellungen ziehen",
            .korean: "빠른 권한 부여: MO.app 아이콘을 시스템 설정 목록으로 직접 드래그하세요"
        ],
        "FDA Active": [
            .japanese: "全ディスク権限有効", .french: "Accès disque actif", .russian: "Доступ к диску выдан",
            .spanish: "Acceso total activo", .german: "Vollzugriff aktiv", .korean: "전체 디스크 권한 활성"
        ],
        "Optional Setup": [
            .japanese: "任意設定", .french: "Configuration optionnelle", .russian: "Опционально",
            .spanish: "Opcional", .german: "Optional", .korean: "선택 설정"
        ],
        "Reveal MO.app in Finder": [
            .japanese: "Finder で MO.app を表示", .french: "Afficher MO.app dans le Finder", .russian: "Показать MO.app в Finder",
            .spanish: "Mostrar MO.app en Finder", .german: "MO.app im Finder zeigen", .korean: "Finder에서 MO.app 보기"
        ],
        "✓ App Path Copied": [
            .japanese: "✓ パスをコピー済", .french: "✓ Chemin copié", .russian: "✓ Путь скопирован",
            .spanish: "✓ Ruta copiada", .german: "✓ Pfad kopiert", .korean: "✓ 경로 복사됨"
        ],
        "Copy Path (⌘⇧G)": [
            .japanese: "パスをコピー (⌘⇧G)", .french: "Copier le chemin (⌘⇧G)", .russian: "Копировать путь (⌘⇧G)",
            .spanish: "Copiar ruta (⌘⇧G)", .german: "Pfad kopieren (⌘⇧G)", .korean: "경로 복사 (⌘⇧G)"
        ],
        "Re-check": [
            .japanese: "再確認", .french: "Actualiser", .russian: "Обновить",
            .spanish: "Actualizar", .german: "Prüfen", .korean: "다시 확인"
        ],
        "Full Disk Access": [
            .japanese: "フルディスクアクセス", .french: "Accès complet au disque", .russian: "Доступ к диску",
            .spanish: "Acceso total al disco", .german: "Festplattenvollzugriff", .korean: "전체 디스크 접근 권한"
        ],
        "Granted": [
            .japanese: "許可済み", .french: "Autorisé", .russian: "Выдано",
            .spanish: "Concedido", .german: "Erteilt", .korean: "허용됨"
        ],
        "Recommended": [
            .japanese: "強く推奨", .french: "Recommandé", .russian: "Рекомендуется",
            .spanish: "Recomendado", .german: "Empfohlen", .korean: "권장"
        ],
        "Open Full Disk Access": [
            .japanese: "「フルディスクアクセス」を開く", .french: "Ouvrir Accès complet au disque", .russian: "Открыть «Доступ к диску»",
            .spanish: "Abrir Acceso total al disco", .german: "Festplattenvollzugriff öffnen", .korean: "「전체 디스크 접근」 열기"
        ],
        "App Management": [
            .japanese: "アプリ管理権限", .french: "Gestion des apps", .russian: "Управление приложениями",
            .spanish: "Gestión de apps", .german: "App-Verwaltung", .korean: "앱 관리 권한"
        ],
        "For App Cleanup": [
            .japanese: "アプリ整理時に推奨", .french: "Pour nettoyer les apps", .russian: "Для очистки программ",
            .spanish: "Para limpiar apps", .german: "Für App-Bereinigung", .korean: "앱 정리 시 권장"
        ],
        "Open App Management": [
            .japanese: "「アプリ管理」を開く", .french: "Ouvrir Gestion des apps", .russian: "Открыть «Управление ПО»",
            .spanish: "Abrir Gestión de apps", .german: "App-Verwaltung öffnen", .korean: "「앱 관리」 열기"
        ],
        "Files & Folders": [
            .japanese: "ファイルとフォルダ", .french: "Fichiers et dossiers", .russian: "Файлы и папки",
            .spanish: "Archivos y carpetas", .german: "Dateien & Ordner", .korean: "파일 및 폴더"
        ],
        "Covered by FDA": [
            .japanese: "全ディスク権限で包含済", .french: "Couvert par l’accès disque", .russian: "Покрыто доступом к диску",
            .spanish: "Cubierto por Acceso total", .german: "Durch Vollzugriff abgedeckt", .korean: "전체 디스크 권한에 포함됨"
        ],
        "Prompted on Scan": [
            .japanese: "スキャン時に確認", .french: "Demandé à l’analyse", .russian: "Запрос при скане",
            .spanish: "Solicitado al escanear", .german: "Bei Scan angefragt", .korean: "스캔 시 요청"
        ],
        "Open Files & Folders": [
            .japanese: "「ファイルとフォルダ」を開く", .french: "Ouvrir Fichiers et dossiers", .russian: "Открыть «Файлы и папки»",
            .spanish: "Abrir Archivos y carpetas", .german: "Dateien & Ordner öffnen", .korean: "「파일 및 폴더」 열기"
        ],
        "Automation (Terminal)": [
            .japanese: "オートメーション (ターミナル)", .french: "Automatisation (Terminal)", .russian: "Автоматизация (Терминал)",
            .spanish: "Automatización (Terminal)", .german: "Automation (Terminal)", .korean: "자동화 (터미널)"
        ],
        "Not Needed Now": [
            .japanese: "現在不要", .french: "Non requis", .russian: "Сейчас не нужно",
            .spanish: "No necesario", .german: "Nicht nötig", .korean: "현재 불필요"
        ],
        "Homebrew Install Only": [
            .japanese: "Homebrew 導入時のみ", .french: "Installation Homebrew uniq.", .russian: "Только для Homebrew",
            .spanish: "Solo instalar Homebrew", .german: "Nur für Homebrew", .korean: "Homebrew 설치 시에만"
        ],
        "Open Automation": [
            .japanese: "「オートメーション」を開く", .french: "Ouvrir Automatisation", .russian: "Открыть «Автоматизацию»",
            .spanish: "Abrir Automatización", .german: "Automation öffnen", .korean: "「자동화」 열기"
        ],
        "Manage smartctl & Ollama in Dependencies →": [
            .japanese: "依存関係タブで smartctl / Ollama を管理 →", .french: "Gérer smartctl / Ollama dans Dépendances →", .russian: "Управление smartctl и Ollama в Плагинах →",
            .spanish: "Gestionar smartctl / Ollama en Dependencias →", .german: "smartctl & Ollama unter Plugins verwalten →", .korean: "의존성 탭에서 smartctl / Ollama 관리 →"
        ],
        "Drag Me": [
            .japanese: "ドラッグ", .french: "Glisser", .russian: "Тащи",
            .spanish: "Arrastra", .german: "Ziehen", .korean: "드래그"
        ],
        "Follow on X": [
            .japanese: "X で連絡する", .french: "Contacter sur X", .russian: "Написать в X",
            .spanish: "Contactar en X", .german: "Auf X kontaktieren", .korean: "X에서 연락하기"
        ],
        "Email Feedback": [
            .japanese: "メールでフィードバック", .french: "Envoyer un e-mail", .russian: "Написать на почту",
            .spanish: "Enviar correo", .german: "Feedback per Mail", .korean: "이메일 피드백 보내기"
        ],
        "Hover for feedback options · Drag vertically to reposition": [
            .japanese: "ホバーで連絡先を表示・上下ドラッグで位置調整",
            .french: "Survolez pour contacter · Glissez verticalement pour déplacer",
            .russian: "Наведите для связи · Перетащите вверх/вниз",
            .spanish: "Pasa el cursor para contactar · Arrastra verticalmente",
            .german: "Zum Kontaktieren hovern · Vertikal verschiebbar",
            .korean: "마우스를 올려 피드백 열기 · 위아래로 드래그 이동"
        ],

        // AI Diagnostics
        "Provider": [
            .japanese: "モデルプロバイダー", .french: "Fournisseur", .russian: "Провайдер модели",
            .spanish: "Proveedor", .german: "Anbieter", .korean: "모델 제공자"
        ],
        "Website": [
            .japanese: "公式サイト", .french: "Site web", .russian: "Сайт",
            .spanish: "Sitio web", .german: "Website", .korean: "공식 사이트"
        ],
        "Save Key": [
            .japanese: "キーを保存", .french: "Enregistrer", .russian: "Сохранить ключ",
            .spanish: "Guardar clave", .german: "Speichern", .korean: "키 저장"
        ],
        "Unsaved": [
            .japanese: "未保存", .french: "Non enregistré", .russian: "Не сохр.",
            .spanish: "Sin guardar", .german: "Ungespeichert", .korean: "미저장"
        ],
        "Model Selection": [
            .japanese: "モデル選択", .french: "Modèle", .russian: "Выбор модели",
            .spanish: "Modelo", .german: "Modellwahl", .korean: "모델 선택"
        ],
        "Fetch Model List": [
            .japanese: "モデル一覧を取得", .french: "Charger les modèles", .russian: "Загрузить модели",
            .spanish: "Cargar modelos", .german: "Modelle laden", .korean: "모델 목록 불러오기"
        ],
        "Fetch Models": [
            .japanese: "モデル一覧取得", .french: "Lister modèles", .russian: "Список моделей",
            .spanish: "Obtener modelos", .german: "Modelle abrufen", .korean: "모델 불러오기"
        ],
        "Reasoning Effort": [
            .japanese: "推論強度 (Reasoning Effort)", .french: "Effort de raisonnement", .russian: "Глубина рассуждения",
            .spanish: "Nivel de razonamiento", .german: "Denktiefe (Reasoning)", .korean: "추론 강도 (Reasoning Effort)"
        ],
        "Run AI Deep Diagnosis": [
            .japanese: "AI 深層診断を開始", .french: "Lancer le diagnostic IA", .russian: "Запустить ИИ-диагностику",
            .spanish: "Iniciar diagnóstico IA", .german: "KI-Tiefendiagnose starten", .korean: "AI 심층 진단 시작"
        ],
        "Analyzing...": [
            .japanese: "推論中...", .french: "Analyse en cours...", .russian: "Анализ...",
            .spanish: "Analizando...", .german: "Analysiere...", .korean: "심층 추론 중..."
        ],
        "Test Connection": [
            .japanese: "接続テスト", .french: "Tester la connexion", .russian: "Проверить связь",
            .spanish: "Probar conexión", .german: "Verbindung testen", .korean: "연결 테스트"
        ],
        "Inspect Payload": [
            .japanese: "匿名化データをプレビュー", .french: "Aperçu anonymisé", .russian: "Предпросмотр данных",
            .spanish: "Ver datos anonimizados", .german: "Anonymisierte Daten prüfen", .korean: "비식별 데이터 미리보기"
        ],
        "Hide Payload": [
            .japanese: "プレビューを閉じる", .french: "Masquer l’aperçu", .russian: "Скрыть данные",
            .spanish: "Ocultar vista previa", .german: "Vorschau ausblenden", .korean: "미리보기 닫기"
        ],
        "Clear Config": [
            .japanese: "設定をクリア", .french: "Effacer la config", .russian: "Очистить настройки",
            .spanish: "Borrar configuración", .german: "Zurücksetzen", .korean: "설정 초기화"
        ],
        "Apply Preset": [
            .japanese: "推奨設定を適用", .french: "Appliquer le preset", .russian: "Применить пресет",
            .spanish: "Aplicar recomendado", .german: "Vorlage anwenden", .korean: "추천 프리셋 적용"
        ],
        "Open AI Diagnostics →": [
            .japanese: "「AI 診断」で詳細設定 →", .french: "Ouvrir Diagnostic IA →", .russian: "Открыть «ИИ-диагностика» →",
            .spanish: "Ir a Diagnóstico IA →", .german: "Zu KI-Diagnose →", .korean: "「AI 진단」 상세 설정 →"
        ],
        "Send": [
            .japanese: "送信", .french: "Envoyer", .russian: "Отправить",
            .spanish: "Enviar", .german: "Senden", .korean: "전송"
        ],
        "Ask a question about your Mac...": [
            .japanese: "Mac の状態について質問を入力...", .french: "Posez une question sur votre Mac...", .russian: "Задайте вопрос о вашем Mac...",
            .spanish: "Pregunta sobre tu Mac...", .german: "Frage zu Ihrem Mac stellen...", .korean: "Mac 상태에 대해 질문해 보세요..."
        ],

        // File Cleaner / Space Lens
        "Space Lens & Visual File Cleaner": [
            .japanese: "スペースレンズ・視覚的ファイル整理", .french: "Space Lens et nettoyeur visuel", .russian: "Анализатор диска и очистка",
            .spanish: "Space Lens y limpiador visual", .german: "Space Lens & Dateibereinigung", .korean: "공간 렌즈 · 시각화 파일 정리"
        ],
        "Trash & Restore": [
            .japanese: "ゴミ箱・復元", .french: "Corbeille & Rest.", .russian: "Корзина и возврат",
            .spanish: "Papelera y restaurar", .german: "Papierkorb & Rettung", .korean: "휴지통 및 복원"
        ],
        "Scan Space": [
            .japanese: "スキャン開始", .french: "Analyser", .russian: "Сканировать",
            .spanish: "Escanear", .german: "Scannen", .korean: "스캔 시작"
        ],
        "Rescan": [
            .japanese: "再スキャン", .french: "Réanalyser", .russian: "Повторить скан",
            .spanish: "Reescanear", .german: "Neu scannen", .korean: "다시 스캔"
        ],
        "Pause": [
            .japanese: "一時停止", .french: "Pause", .russian: "Пауза",
            .spanish: "Pausar", .german: "Pause", .korean: "일시정지"
        ],
        "Resume": [
            .japanese: "再開", .french: "Reprendre", .russian: "Продолжить",
            .spanish: "Reanudar", .german: "Fortsetzen", .korean: "재개"
        ],
        "Stop Scan": [
            .japanese: "スキャン停止", .french: "Arrêter", .russian: "Остановить",
            .spanish: "Detener", .german: "Stoppen", .korean: "스캔 중지"
        ],
        "Pause Scan": [
            .japanese: "スキャン一時停止", .french: "Mettre en pause", .russian: "Пауза скана",
            .spanish: "Pausar escaneo", .german: "Scan pausieren", .korean: "스캔 일시정지"
        ],
        "Resume Scan": [
            .japanese: "スキャンを再開", .french: "Reprendre l’analyse", .russian: "Продолжить скан",
            .spanish: "Reanudar escaneo", .german: "Scan fortsetzen", .korean: "스캔 재개"
        ],
        "Choose Folder…": [
            .japanese: "フォルダを選択…", .french: "Choisir un dossier…", .russian: "Выбрать папку…",
            .spanish: "Elegir carpeta…", .german: "Ordner wählen…", .korean: "폴더 선택…"
        ],
        "Up": [
            .japanese: "上へ", .french: "Parent", .russian: "Вверх",
            .spanish: "Subir", .german: "Hoch", .korean: "상위"
        ],
        "Select All": [
            .japanese: "すべて選択", .french: "Tout sélect.", .russian: "Выбрать все",
            .spanish: "Selec. todo", .german: "Alle wählen", .korean: "전체 선택"
        ],
        "Invert": [
            .japanese: "選択を反転", .french: "Inverser", .russian: "Инвертировать",
            .spanish: "Invertir", .german: "Umkehren", .korean: "선택 반전"
        ],
        "Clear": [
            .japanese: "解除", .french: "Effacer", .russian: "Сбросить",
            .spanish: "Limpiar", .german: "Leeren", .korean: "해제"
        ],
        "Move to Trash": [
            .japanese: "ゴミ箱へ移動", .french: "Mettre à la corbeille", .russian: "В корзину",
            .spanish: "Mover a la papelera", .german: "In den Papierkorb", .korean: "휴지통으로 이동"
        ],
        "Restore": [
            .japanese: "元に戻す", .french: "Restaurer", .russian: "Восстановить",
            .spanish: "Restaurar", .german: "Wiederherstellen", .korean: "복원"
        ],
        "Close": [
            .japanese: "閉じる", .french: "Fermer", .russian: "Закрыть",
            .spanish: "Cerrar", .german: "Schließen", .korean: "닫기"
        ],
        "Done": [
            .japanese: "完了", .french: "Terminé", .russian: "Готово",
            .spanish: "Listo", .german: "Fertig", .korean: "완료"
        ],
        "Cancel": [
            .japanese: "キャンセル", .french: "Annuler", .russian: "Отмена",
            .spanish: "Cancelar", .german: "Abbrechen", .korean: "취소"
        ],
        "Largest First": [
            .japanese: "大きい順", .french: "Plus volumineux", .russian: "Сначала крупные",
            .spanish: "Mayor primero", .german: "Größte zuerst", .korean: "큰 파일 순"
        ],
        "Name A → Z": [
            .japanese: "名前順 A → Z", .french: "Nom A → Z", .russian: "Имя A → Z",
            .spanish: "Nombre A → Z", .german: "Name A → Z", .korean: "이름순 A → Z"
        ],
        "Newest Modified": [
            .japanese: "更新日が新しい順", .french: "Plus récents", .russian: "Сначала новые",
            .spanish: "Más recientes", .german: "Neueste zuerst", .korean: "최신 수정순"
        ],
        "Scan Home Directory (~)": [
            .japanese: "ホームフォルダ (~) をスキャン", .french: "Analyser le dossier utilisateur (~)", .russian: "Сканировать домашнюю папку (~)",
            .spanish: "Escanear carpeta personal (~)", .german: "Benutzerordner (~) scannen", .korean: "홈 폴더(~) 스캔"
        ],
        "Pick Custom Folder…": [
            .japanese: "任意のフォルダを選択…", .french: "Choisir un dossier…", .russian: "Выбрать любую папку…",
            .spanish: "Elegir carpeta…", .german: "Beliebigen Ordner wählen…", .korean: "임의 폴더 선택…"
        ],

        // Dependencies & Plugins
        "Dependency Completeness & Plugin Manager": [
            .japanese: "依存関係の完全性とプラグイン管理", .french: "Gestionnaire de dépendances et plugins", .russian: "Управление зависимостями и плагинами",
            .spanish: "Gestor de dependencias y plugins", .german: "Abhängigkeiten & Plugin-Verwaltung", .korean: "의존성 무결성 및 플러그인 관리"
        ],
        "Check Completeness & Updates": [
            .japanese: "完全性と更新を確認", .french: "Vérifier état et mises à jour", .russian: "Проверить обновления",
            .spanish: "Comprobar estado y actualizaciones", .german: "Status & Updates prüfen", .korean: "무결성 및 업데이트 확인"
        ],
        "Upgrade All Managed Plugins": [
            .japanese: "全プラグインを一括更新", .french: "Tout mettre à jour", .russian: "Обновить все плагины",
            .spanish: "Actualizar todos", .german: "Alle Plugins aktualisieren", .korean: "전체 플러그인 업데이트"
        ],
        "Install": [
            .japanese: "インストール", .french: "Installer", .russian: "Установить",
            .spanish: "Instalar", .german: "Installieren", .korean: "설치"
        ],
        "Upgrade": [
            .japanese: "更新", .french: "Mettre à jour", .russian: "Обновить",
            .spanish: "Actualizar", .german: "Aktualisieren", .korean: "업데이트"
        ],
        "Uninstall": [
            .japanese: "アンインストール", .french: "Désinstaller", .russian: "Удалить",
            .spanish: "Desinstalar", .german: "Deinstallieren", .korean: "제거"
        ],
        "Check Updates": [
            .japanese: "更新確認", .french: "Mises à jour", .russian: "Обновления",
            .spanish: "Buscar updates", .german: "Updates prüfen", .korean: "업데이트 확인"
        ],
        "Not Installed": [
            .japanese: "未インストール", .french: "Non installé", .russian: "Не установлено",
            .spanish: "No instalado", .german: "Nicht installiert", .korean: "미설치"
        ],

        // Audit Modules, Overview & Workbench
        "Hardware & SSD": [
            .japanese: "ハードウェア・SSD", .french: "Matériel & SSD", .russian: "Железо и SSD",
            .spanish: "Hardware y SSD", .german: "Hardware & SSD", .korean: "하드웨어 및 SSD"
        ],
        "Storage & APFS": [
            .japanese: "ストレージ・APFS", .french: "Stockage & APFS", .russian: "Диск и APFS",
            .spanish: "Almacenamiento APFS", .german: "Speicher & APFS", .korean: "저장 공간 및 APFS"
        ],
        "Logs & Processes": [
            .japanese: "ログ・プロセス", .french: "Journaux & Processus", .russian: "Логи и процессы",
            .spanish: "Registros y procesos", .german: "Logs & Prozesse", .korean: "로그 및 프로세스"
        ],
        "Overnight & Launchd": [
            .japanese: "夜間動作・常駐", .french: "Nuit & Launchd", .russian: "Ночью и Launchd",
            .spanish: "Nocturno y Launchd", .german: "Nacht & Launchd", .korean: "야간 활동 및 상주"
        ],
        "Zombie Junk": [
            .japanese: "不要キャッシュ", .french: "Fichiers résiduels", .russian: "Мусор и кэш",
            .spanish: "Residuos y caché", .german: "Datenmüll", .korean: "잔여 캐시"
        ],
        "Ask AI if Safe": [
            .japanese: "AI に削除可否を相談", .french: "Demander à l’IA", .russian: "Спросить ИИ о безопасности",
            .spanish: "Preguntar a la IA", .german: "KI zur Sicherheit fragen", .korean: "AI에게 삭제 가능 여부 묻기"
        ],
        "Re-ask AI": [
            .japanese: "AI に再確認", .french: "Redemander à l’IA", .russian: "Спросить ИИ снова",
            .spanish: "Volver a consultar IA", .german: "KI erneut fragen", .korean: "AI에게 다시 묻기"
        ],
        "Whitelist": [
            .japanese: "ホワイトリスト追加", .french: "Liste blanche", .russian: "В белый список",
            .spanish: "Lista blanca", .german: "Auf Whitelist", .korean: "화이트리스트 추가"
        ],
        "Un-whitelist": [
            .japanese: "ホワイトリスト解除", .french: "Retirer de la liste", .russian: "Убрать из белого списка",
            .spanish: "Quitar de lista", .german: "Von Whitelist entfernen", .korean: "화이트리스트 해제"
        ],
        "Five Experience Dimensions": [
            .japanese: "5つの体験評価軸", .french: "Cinq dimensions d’expérience", .russian: "Пять показателей комфорта",
            .spanish: "Cinco dimensiones de experiencia", .german: "Fünf Erlebnis-Dimensionen", .korean: "5대 체감 건강 지표"
        ],
        "Skip": [
            .japanese: "スキップ", .french: "Passer", .russian: "Пропустить",
            .spanish: "Omitir", .german: "Überspringen", .korean: "건너뛰기"
        ],
        "Mute": [
            .japanese: "ミュート", .french: "Muet", .russian: "Без звука",
            .spanish: "Silenciar", .german: "Stumm", .korean: "음소거"
        ],
        "Unmute": [
            .japanese: "音声オン", .french: "Activer le son", .russian: "Включить звук",
            .spanish: "Activar sonido", .german: "Ton an", .korean: "음소거 해제"
        ],

        // Online Hot-Updater
        "Check for Updates…": [
            .japanese: "アップデートを確認…", .french: "Rechercher des mises à jour…", .russian: "Проверить обновления…",
            .spanish: "Buscar actualizaciones…", .german: "Nach Updates suchen…", .korean: "업데이트 확인…"
        ],
        "MO-Clean Software Update": [
            .japanese: "MO-Clean オンライン更新", .french: "Mise à jour MO-Clean", .russian: "Обновление MO-Clean",
            .spanish: "Actualización de MO-Clean", .german: "MO-Clean Software-Update", .korean: "MO-Clean 온라인 업데이트"
        ],
        "Click to check for updates (GitHub Releases)": [
            .japanese: "クリックしてアップデート確認 (GitHub Releases)", .french: "Cliquer pour vérifier les mises à jour (GitHub)", .russian: "Нажмите для проверки обновлений (GitHub)",
            .spanish: "Clic para buscar actualizaciones (GitHub)", .german: "Klicken für Update-Prüfung (GitHub Releases)", .korean: "클릭하여 업데이트 확인 (GitHub Releases)"
        ],
        "Check Again": [
            .japanese: "再確認", .french: "Revérifier", .russian: "Проверить снова",
            .spanish: "Comprobar de nuevo", .german: "Erneut prüfen", .korean: "다시 확인"
        ],
        "View GitHub Releases": [
            .japanese: "GitHub リリースを見る", .french: "Voir sur GitHub", .russian: "Открыть GitHub Releases",
            .spanish: "Ver en GitHub", .german: "Auf GitHub ansehen", .korean: "GitHub 릴리스 보기"
        ],
        "Download & Hot-Update Now": [
            .japanese: "今すぐダウンロード＆再起動更新", .french: "Télécharger et mettre à jour", .russian: "Скачать и обновить сейчас",
            .spanish: "Descargar y actualizar ahora", .german: "Jetzt laden & aktualisieren", .korean: "지금 다운로드 및 바로 업데이트"
        ],
        "Cancel Download": [
            .japanese: "ダウンロード中止", .french: "Annuler le téléchargement", .russian: "Отменить загрузку",
            .spanish: "Cancelar descarga", .german: "Download abbrechen", .korean: "다운로드 취소"
        ],
        "Retry": [
            .japanese: "再試行", .french: "Réessayer", .russian: "Повторить",
            .spanish: "Reintentar", .german: "Wiederholen", .korean: "다시 시도"
        ]
    ]
}
