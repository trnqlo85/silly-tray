import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
    case system
    case english = "en"
    case spanish = "es"
    case german = "de"
    case french = "fr"
    case portuguese = "pt"
    case italian = "it"
    case japanese = "ja"
    case chineseSimplified = "zh-Hans"
    case korean = "ko"

    public static let supportedLanguages: [AppLanguage] = [
        .english,
        .spanish,
        .german,
        .french,
        .portuguese,
        .italian,
        .japanese,
        .chineseSimplified,
        .korean
    ]

    public var nativeName: String {
        switch self {
        case .system:
            L10n(language: .system).systemDefaultLanguage
        case .english:
            "English"
        case .spanish:
            "Español"
        case .german:
            "Deutsch"
        case .french:
            "Français"
        case .portuguese:
            "Português"
        case .italian:
            "Italiano"
        case .japanese:
            "日本語"
        case .chineseSimplified:
            "简体中文"
        case .korean:
            "한국어"
        }
    }

    public var localeIdentifier: String {
        switch self {
        case .system:
            resolved().localeIdentifier
        case .english:
            "en"
        case .spanish:
            "es"
        case .german:
            "de"
        case .french:
            "fr"
        case .portuguese:
            "pt"
        case .italian:
            "it"
        case .japanese:
            "ja"
        case .chineseSimplified:
            "zh-Hans"
        case .korean:
            "ko"
        }
    }

    public func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        if self != .system {
            return self
        }

        for raw in preferredLanguages {
            let normalized = raw.lowercased().replacingOccurrences(of: "_", with: "-")
            if normalized == "zh-hans" || normalized == "zh-cn" || normalized == "zh-sg" || normalized.hasPrefix("zh") {
                return .chineseSimplified
            }
            if normalized.hasPrefix("es") {
                return .spanish
            }
            if normalized.hasPrefix("de") {
                return .german
            }
            if normalized.hasPrefix("fr") {
                return .french
            }
            if normalized.hasPrefix("pt") {
                return .portuguese
            }
            if normalized.hasPrefix("it") {
                return .italian
            }
            if normalized.hasPrefix("ja") {
                return .japanese
            }
            if normalized.hasPrefix("ko") {
                return .korean
            }
            if normalized.hasPrefix("en") {
                return .english
            }
        }

        return .english
    }

    public var resolvedLocale: Locale {
        if self == .system {
            let resolvedLanguage = resolved()
            if let firstPreferred = Locale.preferredLanguages.first,
               AppLanguage.system.resolved(preferredLanguages: [firstPreferred]) == resolvedLanguage
            {
                return .current
            }
            return Locale(identifier: resolvedLanguage.localeIdentifier)
        }
        return Locale(identifier: localeIdentifier)
    }
}

public struct L10n: Sendable {
    public let language: AppLanguage

    public init(language: AppLanguage = .system, preferredLanguages: [String] = Locale.preferredLanguages) {
        self.language = language.resolved(preferredLanguages: preferredLanguages)
    }

    // MARK: - Folders & Display Modes

    public var downloads: String {
        switch language {
        case .system, .english: "Downloads"
        case .spanish: "Descargas"
        case .german: "Downloads"
        case .french: "Téléchargements"
        case .portuguese: "Transferências"
        case .italian: "Download"
        case .japanese: "ダウンロード"
        case .chineseSimplified: "下载"
        case .korean: "다운로드"
        }
    }

    public var desktop: String {
        switch language {
        case .system, .english: "Desktop"
        case .spanish: "Escritorio"
        case .german: "Schreibtisch"
        case .french: "Bureau"
        case .portuguese: "Secretária"
        case .italian: "Scrivania"
        case .japanese: "デスクトップ"
        case .chineseSimplified: "桌面"
        case .korean: "데스크탑"
        }
    }

    public var folder: String {
        switch language {
        case .system, .english: "Folder"
        case .spanish: "Carpeta"
        case .german: "Ordner"
        case .french: "Dossier"
        case .portuguese: "Pasta"
        case .italian: "Cartella"
        case .japanese: "フォルダ"
        case .chineseSimplified: "文件夹"
        case .korean: "폴더"
        }
    }

    public func tabTitle(_ tab: FolderTab) -> String {
        switch tab {
        case .downloads: downloads
        case .desktop: desktop
        }
    }

    public func displayModeTitle(_ mode: DisplayMode) -> String {
        switch mode {
        case .compact:
            switch language {
            case .system, .english: "Compact (Latest 8)"
            case .spanish: "Compacto (Últimos 8)"
            case .german: "Kompakt (Letzte 8)"
            case .french: "Compact (8 derniers)"
            case .portuguese: "Compacto (Últimos 8)"
            case .italian: "Compatto (Ultimi 8)"
            case .japanese: "コンパクト (最新8件)"
            case .chineseSimplified: "紧凑 (最近 8 项)"
            case .korean: "간략히 (최근 8개)"
            }
        case .recent:
            switch language {
            case .system, .english: "Recent (Latest 20)"
            case .spanish: "Recientes (Últimos 20)"
            case .german: "Aktuell (Letzte 20)"
            case .french: "Récents (20 derniers)"
            case .portuguese: "Recentes (Últimos 20)"
            case .italian: "Recenti (Ultimi 20)"
            case .japanese: "最近 (最新20件)"
            case .chineseSimplified: "最近 (最近 20 项)"
            case .korean: "최근 항목 (최근 20개)"
            }
        case .all:
            switch language {
            case .system, .english: "All Files (Scrollable)"
            case .spanish: "Todos los archivos (Desplazable)"
            case .german: "Alle Dateien (Scrollbar)"
            case .french: "Tous les fichiers (Défilement)"
            case .portuguese: "Todos os ficheiros (Deslocável)"
            case .italian: "Tutti i file (Scorrevole)"
            case .japanese: "すべて (スクロール)"
            case .chineseSimplified: "全部文件 (可滚动)"
            case .korean: "모든 파일 (스크롤)"
            }
        }
    }

    // MARK: - Relative Dates

    public var unknownDate: String {
        switch language {
        case .system, .english: "Unknown date"
        case .spanish: "Fecha desconocida"
        case .german: "Unbekanntes Datum"
        case .french: "Date inconnue"
        case .portuguese: "Data desconhecida"
        case .italian: "Data sconosciuta"
        case .japanese: "日付不明"
        case .chineseSimplified: "未知日期"
        case .korean: "날짜 알 수 없음"
        }
    }

    public var justNow: String {
        switch language {
        case .system, .english: "Just now"
        case .spanish: "Hace un momento"
        case .german: "Gerade eben"
        case .french: "À l'instant"
        case .portuguese: "Agora mesmo"
        case .italian: "Proprio ora"
        case .japanese: "たった今"
        case .chineseSimplified: "刚刚"
        case .korean: "방금 전"
        }
    }

    public func minutesAgo(_ minutes: Int) -> String {
        switch language {
        case .system, .english: "\(minutes)m ago"
        case .spanish: "Hace \(minutes) min"
        case .german: "Vor \(minutes) Min."
        case .french: "Il y a \(minutes) min"
        case .portuguese: "Há \(minutes) min"
        case .italian: "\(minutes) min fa"
        case .japanese: "\(minutes)分前"
        case .chineseSimplified: "\(minutes) 分钟前"
        case .korean: "\(minutes)분 전"
        }
    }

    public func hoursAgo(_ hours: Int) -> String {
        switch language {
        case .system, .english: "\(hours)h ago"
        case .spanish: "Hace \(hours) h"
        case .german: "Vor \(hours) Std."
        case .french: "Il y a \(hours) h"
        case .portuguese: "Há \(hours) h"
        case .italian: "\(hours) h fa"
        case .japanese: "\(hours)時間前"
        case .chineseSimplified: "\(hours) 小时前"
        case .korean: "\(hours)시간 전"
        }
    }

    public func yesterday(time: String) -> String {
        switch language {
        case .system, .english: "Yesterday, \(time)"
        case .spanish: "Ayer, \(time)"
        case .german: "Gestern, \(time)"
        case .french: "Hier à \(time)"
        case .portuguese: "Ontem, \(time)"
        case .italian: "Ieri, \(time)"
        case .japanese: "昨日 \(time)"
        case .chineseSimplified: "昨天 \(time)"
        case .korean: "어제 \(time)"
        }
    }

    // MARK: - Settings & Menu

    public var settingsTooltip: String {
        switch language {
        case .system, .english: "Settings"
        case .spanish: "Ajustes"
        case .german: "Einstellungen"
        case .french: "Réglages"
        case .portuguese: "Definições"
        case .italian: "Impostazioni"
        case .japanese: "設定"
        case .chineseSimplified: "设置"
        case .korean: "설정"
        }
    }

    public var itemsToShow: String {
        switch language {
        case .system, .english: "Items to Show"
        case .spanish: "Elementos a mostrar"
        case .german: "Anzuzeigende Objekte"
        case .french: "Éléments à afficher"
        case .portuguese: "Itens a mostrar"
        case .italian: "Elementi da mostrare"
        case .japanese: "表示件数"
        case .chineseSimplified: "显示数量"
        case .korean: "표시할 항목"
        }
    }

    public func openFolderInFinder(_ folderName: String) -> String {
        switch language {
        case .system, .english: "Open \(folderName) in Finder"
        case .spanish: "Abrir \(folderName) en Finder"
        case .german: "\(folderName) im Finder öffnen"
        case .french: "Ouvrir \(folderName) dans le Finder"
        case .portuguese: "Abrir \(folderName) no Finder"
        case .italian: "Apri \(folderName) nel Finder"
        case .japanese: "Finderで\(folderName)を開く"
        case .chineseSimplified: "在访达中打开\(folderName)"
        case .korean: "Finder에서 \(folderName) 열기"
        }
    }

    public var launchAtLogin: String {
        switch language {
        case .system, .english: "Launch at Login"
        case .spanish: "Abrir al iniciar sesión"
        case .german: "Bei Anmeldung starten"
        case .french: "Ouvrir à la connexion"
        case .portuguese: "Abrir ao iniciar sessão"
        case .italian: "Avvia al login"
        case .japanese: "ログイン時に開く"
        case .chineseSimplified: "登录时打开"
        case .korean: "로그인 시 실행"
        }
    }

    public var languageMenuTitle: String {
        switch language {
        case .system, .english: "Language"
        case .spanish: "Idioma"
        case .german: "Sprache"
        case .french: "Langue"
        case .portuguese: "Idioma"
        case .italian: "Lingua"
        case .japanese: "言語"
        case .chineseSimplified: "语言"
        case .korean: "언어"
        }
    }

    public var systemDefaultLanguage: String {
        switch language {
        case .system, .english: "System Default"
        case .spanish: "Idioma del sistema"
        case .german: "Systemstandard"
        case .french: "Langue du système"
        case .portuguese: "Predefinição do sistema"
        case .italian: "Lingua di sistema"
        case .japanese: "システムデフォルト"
        case .chineseSimplified: "跟随系统"
        case .korean: "시스템 기본값"
        }
    }

    public var checkForUpdates: String {
        switch language {
        case .system, .english: "Check for Updates…"
        case .spanish: "Buscar actualizaciones…"
        case .german: "Nach Updates suchen…"
        case .french: "Rechercher des mises à jour…"
        case .portuguese: "Procurar atualizações…"
        case .italian: "Verifica aggiornamenti…"
        case .japanese: "アップデートを確認…"
        case .chineseSimplified: "检查更新…"
        case .korean: "업데이트 확인…"
        }
    }

    public var checkUpdatesAutomatically: String {
        switch language {
        case .system, .english: "Check for Updates Automatically"
        case .spanish: "Buscar actualizaciones automáticamente"
        case .german: "Automatisch nach Updates suchen"
        case .french: "Rechercher automatiquement les mises à jour"
        case .portuguese: "Procurar atualizações automaticamente"
        case .italian: "Verifica automaticamente gli aggiornamenti"
        case .japanese: "自動的にアップデートを確認"
        case .chineseSimplified: "自动检查更新"
        case .korean: "자동으로 업데이트 확인"
        }
    }

    public func updateAvailableMenuItem(_ version: String) -> String {
        switch language {
        case .system, .english: "Update Available (v\(version))…"
        case .spanish: "Actualización disponible (v\(version))…"
        case .german: "Update verfügbar (v\(version))…"
        case .french: "Mise à jour disponible (v\(version))…"
        case .portuguese: "Atualização disponível (v\(version))…"
        case .italian: "Aggiornamento disponibile (v\(version))…"
        case .japanese: "アップデートあり (v\(version))…"
        case .chineseSimplified: "有可用更新 (v\(version))…"
        case .korean: "업데이트 사용 가능 (v\(version))…"
        }
    }

    public var quitApp: String {
        switch language {
        case .system, .english: "Quit Silly Tray"
        case .spanish: "Salir de Silly Tray"
        case .german: "Silly Tray beenden"
        case .french: "Quitter Silly Tray"
        case .portuguese: "Sair do Silly Tray"
        case .italian: "Esci da Silly Tray"
        case .japanese: "Silly Trayを終了"
        case .chineseSimplified: "退出 Silly Tray"
        case .korean: "Silly Tray 종료"
        }
    }

    // MARK: - Footer

    public var openFolderButton: String {
        switch language {
        case .system, .english: "Open Folder"
        case .spanish: "Abrir carpeta"
        case .german: "Ordner öffnen"
        case .french: "Ouvrir le dossier"
        case .portuguese: "Abrir pasta"
        case .italian: "Apri cartella"
        case .japanese: "フォルダを開く"
        case .chineseSimplified: "打开文件夹"
        case .korean: "폴더 열기"
        }
    }

    public var permissionRequiredFooter: String {
        switch language {
        case .system, .english: "Permission required"
        case .spanish: "Permiso requerido"
        case .german: "Berechtigung erforderlich"
        case .french: "Autorisation requise"
        case .portuguese: "Permissão necessária"
        case .italian: "Autorizzazione richiesta"
        case .japanese: "アクセス許可が必要です"
        case .chineseSimplified: "需要文件夹权限"
        case .korean: "권한이 필요합니다"
        }
    }

    public var zeroItemsFooter: String {
        switch language {
        case .system, .english: "0 items"
        case .spanish: "0 elementos"
        case .german: "0 Objekte"
        case .french: "0 élément"
        case .portuguese: "0 itens"
        case .italian: "0 elementi"
        case .japanese: "0件"
        case .chineseSimplified: "0 项"
        case .korean: "0개 항목"
        }
    }

    public func selectedFooter(_ count: Int) -> String {
        switch language {
        case .system, .english: "\(count) selected · ⌘⌫ to trash"
        case .spanish: "\(count) seleccionados · ⌘⌫ papelera"
        case .german: "\(count) ausgewählt · ⌘⌫ Papierkorb"
        case .french: "\(count) sélectionnés · ⌘⌫ corbeille"
        case .portuguese: "\(count) selecionados · ⌘⌫ lixo"
        case .italian: "\(count) selezionati · ⌘⌫ cestino"
        case .japanese: "\(count)件選択中 · ⌘⌫でゴミ箱へ"
        case .chineseSimplified: "已选 \(count) 项 · ⌘⌫ 移到废纸篓"
        case .korean: "\(count)개 선택됨 · ⌘⌫ 휴지통"
        }
    }

    public func showingOfTotalFooter(shown: Int, total: Int) -> String {
        switch language {
        case .system, .english: "Showing \(shown) of \(total) · Space to preview"
        case .spanish: "Mostrando \(shown) de \(total) · Espacio vista previa"
        case .german: "\(shown) von \(total) · Leertaste für Vorschau"
        case .french: "\(shown) sur \(total) · Espace pour aperçu"
        case .portuguese: "A mostrar \(shown) de \(total) · Espaço pré-visualizar"
        case .italian: "\(shown) di \(total) · Spazio per anteprima"
        case .japanese: "\(total)件中\(shown)件表示 · スペースでプレビュー"
        case .chineseSimplified: "显示 \(shown)/\(total) 项 · 空格键预览"
        case .korean: "\(total)개 중 \(shown)개 표시 · 스페이스바로 미리보기"
        }
    }

    public func itemCountFooter(_ count: Int) -> String {
        switch language {
        case .system, .english:
            let noun = count == 1 ? "item" : "items"
            return "\(count) \(noun) · Space to preview"
        case .spanish:
            let noun = count == 1 ? "elemento" : "elementos"
            return "\(count) \(noun) · Espacio vista previa"
        case .german:
            let noun = count == 1 ? "Objekt" : "Objekte"
            return "\(count) \(noun) · Leertaste für Vorschau"
        case .french:
            let noun = count == 1 ? "élément" : "éléments"
            return "\(count) \(noun) · Espace pour aperçu"
        case .portuguese:
            let noun = count == 1 ? "item" : "itens"
            return "\(count) \(noun) · Espaço pré-visualizar"
        case .italian:
            let noun = count == 1 ? "elemento" : "elementi"
            return "\(count) \(noun) · Spazio per anteprima"
        case .japanese:
            return "\(count)件 · スペースでプレビュー"
        case .chineseSimplified:
            return "\(count) 项 · 空格键预览"
        case .korean:
            return "\(count)개 항목 · 스페이스바로 미리보기"
        }
    }

    // MARK: - Empty / Error / Permission States

    public var permissionRequiredAccessibility: String {
        switch language {
        case .system, .english: "Permission Required"
        case .spanish: "Permiso requerido"
        case .german: "Berechtigung erforderlich"
        case .french: "Autorisation requise"
        case .portuguese: "Permissão necessária"
        case .italian: "Autorizzazione richiesta"
        case .japanese: "アクセス許可が必要です"
        case .chineseSimplified: "需要权限"
        case .korean: "권한 필요"
        }
    }

    public var folderAccessNeededTitle: String {
        switch language {
        case .system, .english: "Folder Access Needed"
        case .spanish: "Acceso a la carpeta necesario"
        case .german: "Ordnerzugriff erforderlich"
        case .french: "Accès au dossier requis"
        case .portuguese: "Acesso à pasta necessário"
        case .italian: "Accesso alla cartella necessario"
        case .japanese: "フォルダへのアクセス権が必要です"
        case .chineseSimplified: "需要文件夹访问权限"
        case .korean: "폴더 접근 권한 필요"
        }
    }

    public func folderAccessNeededSubtitle(_ folderName: String) -> String {
        switch language {
        case .system, .english:
            "Allow Silly Tray to access your \(folderName) folder in System Settings."
        case .spanish:
            "Permite que Silly Tray acceda a tu carpeta \(folderName) en Ajustes del Sistema."
        case .german:
            "Erlaube Silly Tray in den Systemeinstellungen den Zugriff auf „\(folderName)“."
        case .french:
            "Autorisez Silly Tray à accéder à votre dossier \(folderName) dans Réglages Système."
        case .portuguese:
            "Permita que o Silly Tray aceda à pasta \(folderName) nas Definições do Sistema."
        case .italian:
            "Consenti a Silly Tray di accedere alla cartella \(folderName) in Impostazioni di Sistema."
        case .japanese:
            "システム設定で Silly Tray に「\(folderName)」フォルダへのアクセスを許可してください。"
        case .chineseSimplified:
            "请在系统设置中允许 Silly Tray 访问你的「\(folderName)」文件夹。"
        case .korean:
            "시스템 설정에서 Silly Tray의 \(folderName) 폴더 접근을 허용해 주세요."
        }
    }

    public var openPrivacySettings: String {
        switch language {
        case .system, .english: "Open Privacy Settings"
        case .spanish: "Abrir Privacidad"
        case .german: "Datenschutz öffnen"
        case .french: "Ouvrir Confidentialité"
        case .portuguese: "Abrir Privacidade"
        case .italian: "Apri impostazioni privacy"
        case .japanese: "プライバシー設定を開く"
        case .chineseSimplified: "打开隐私设置"
        case .korean: "개인정보 보호 설정 열기"
        }
    }

    public var retry: String {
        switch language {
        case .system, .english: "Retry"
        case .spanish: "Reintentar"
        case .german: "Erneut versuchen"
        case .french: "Réessayer"
        case .portuguese: "Tentar novamente"
        case .italian: "Riprova"
        case .japanese: "再試行"
        case .chineseSimplified: "重试"
        case .korean: "다시 시도"
        }
    }

    public var errorAccessibility: String {
        switch language {
        case .system, .english: "Error"
        case .spanish: "Error"
        case .german: "Fehler"
        case .french: "Erreur"
        case .portuguese: "Erro"
        case .italian: "Errore"
        case .japanese: "エラー"
        case .chineseSimplified: "错误"
        case .korean: "오류"
        }
    }

    public var couldNotReadFolderTitle: String {
        switch language {
        case .system, .english: "Could Not Read Folder"
        case .spanish: "No se pudo leer la carpeta"
        case .german: "Ordner konnte nicht gelesen werden"
        case .french: "Impossible de lire le dossier"
        case .portuguese: "Não foi possível ler a pasta"
        case .italian: "Impossibile leggere la cartella"
        case .japanese: "フォルダを読み込めませんでした"
        case .chineseSimplified: "无法读取文件夹"
        case .korean: "폴더를 읽을 수 없음"
        }
    }

    public func couldNotLocateFolder(_ folderName: String) -> String {
        switch language {
        case .system, .english: "Could not locate the \(folderName) folder."
        case .spanish: "No se pudo encontrar la carpeta \(folderName)."
        case .german: "Der Ordner „\(folderName)“ wurde nicht gefunden."
        case .french: "Impossible de localiser le dossier \(folderName)."
        case .portuguese: "Não foi possível localizar a pasta \(folderName)."
        case .italian: "Impossibile trovare la cartella \(folderName)."
        case .japanese: "「\(folderName)」フォルダが見つかりませんでした。"
        case .chineseSimplified: "找不到「\(folderName)」文件夹。"
        case .korean: "\(folderName) 폴더를 찾을 수 없습니다."
        }
    }

    public var emptyAccessibility: String {
        switch language {
        case .system, .english: "Empty"
        case .spanish: "Vacío"
        case .german: "Leer"
        case .french: "Vide"
        case .portuguese: "Vazio"
        case .italian: "Vuoto"
        case .japanese: "空"
        case .chineseSimplified: "空"
        case .korean: "비어 있음"
        }
    }

    public var noFilesInDownloads: String {
        switch language {
        case .system, .english: "No files in Downloads"
        case .spanish: "No hay archivos en Descargas"
        case .german: "Keine Dateien in Downloads"
        case .french: "Aucun fichier dans Téléchargements"
        case .portuguese: "Sem ficheiros em Transferências"
        case .italian: "Nessun file in Download"
        case .japanese: "ダウンロードにファイルはありません"
        case .chineseSimplified: "下载文件夹中没有文件"
        case .korean: "다운로드 폴더에 파일이 없습니다"
        }
    }

    public var noFilesOnDesktop: String {
        switch language {
        case .system, .english: "No files on Desktop"
        case .spanish: "No hay archivos en el Escritorio"
        case .german: "Keine Dateien auf dem Schreibtisch"
        case .french: "Aucun fichier sur le Bureau"
        case .portuguese: "Sem ficheiros na Secretária"
        case .italian: "Nessun file sulla Scrivania"
        case .japanese: "デスクトップにファイルはありません"
        case .chineseSimplified: "桌面上没有文件"
        case .korean: "데스크탑에 파일이 없습니다"
        }
    }

    public var emptySubtitle: String {
        switch language {
        case .system, .english: "New downloads or screenshots will appear here automatically."
        case .spanish: "Las nuevas descargas o capturas aparecerán aquí automáticamente."
        case .german: "Neue Downloads oder Bildschirmfotos erscheinen hier automatisch."
        case .french: "Les nouveaux téléchargements ou captures apparaîtront ici automatiquement."
        case .portuguese: "Novas transferências ou capturas aparecerão aqui automaticamente."
        case .italian: "I nuovi download o screenshot appariranno qui automaticamente."
        case .japanese: "新しいダウンロードやスクリーンショットがここに自動表示されます。"
        case .chineseSimplified: "新的下载或截屏会自动显示在这里。"
        case .korean: "새로운 다운로드나 스크린샷이 여기에 자동으로 표시됩니다."
        }
    }

    // MARK: - Context Menu

    public func quickLook(count: Int) -> String {
        if count > 1 {
            return switch language {
            case .system, .english: "Quick Look (\(count) items)"
            case .spanish: "Vista rápida (\(count) elementos)"
            case .german: "Übersicht (\(count) Objekte)"
            case .french: "Coup d'œil (\(count) éléments)"
            case .portuguese: "Vista rápida (\(count) itens)"
            case .italian: "Visualizzazione rapida (\(count) elementi)"
            case .japanese: "クイックルック (\(count)件)"
            case .chineseSimplified: "快速查看 (\(count) 项)"
            case .korean: "훑어보기 (\(count)개)"
            }
        }
        return switch language {
        case .system, .english: "Quick Look"
        case .spanish: "Vista rápida"
        case .german: "Übersicht"
        case .french: "Coup d'œil"
        case .portuguese: "Vista rápida"
        case .italian: "Visualizzazione rapida"
        case .japanese: "クイックルック"
        case .chineseSimplified: "快速查看"
        case .korean: "훑어보기"
        }
    }

    public func openItem(count: Int) -> String {
        if count > 1 {
            return switch language {
            case .system, .english: "Open (\(count) items)"
            case .spanish: "Abrir (\(count) elementos)"
            case .german: "Öffnen (\(count) Objekte)"
            case .french: "Ouvrir (\(count) éléments)"
            case .portuguese: "Abrir (\(count) itens)"
            case .italian: "Apri (\(count) elementi)"
            case .japanese: "開く (\(count)件)"
            case .chineseSimplified: "打开 (\(count) 项)"
            case .korean: "열기 (\(count)개)"
            }
        }
        return switch language {
        case .system, .english: "Open"
        case .spanish: "Abrir"
        case .german: "Öffnen"
        case .french: "Ouvrir"
        case .portuguese: "Abrir"
        case .italian: "Apri"
        case .japanese: "開く"
        case .chineseSimplified: "打开"
        case .korean: "열기"
        }
    }

    public var revealInFinder: String {
        switch language {
        case .system, .english: "Reveal in Finder"
        case .spanish: "Mostrar en Finder"
        case .german: "Im Finder zeigen"
        case .french: "Afficher dans le Finder"
        case .portuguese: "Mostrar no Finder"
        case .italian: "Mostra nel Finder"
        case .japanese: "Finderに表示"
        case .chineseSimplified: "在访达中显示"
        case .korean: "Finder에서 보기"
        }
    }

    public func copyFile(count: Int) -> String {
        if count > 1 {
            return switch language {
            case .system, .english: "Copy \(count) Files"
            case .spanish: "Copiar \(count) archivos"
            case .german: "\(count) Dateien kopieren"
            case .french: "Copier \(count) fichiers"
            case .portuguese: "Copiar \(count) ficheiros"
            case .italian: "Copia \(count) file"
            case .japanese: "\(count)個のファイルをコピー"
            case .chineseSimplified: "拷贝 \(count) 个文件"
            case .korean: "파일 \(count)개 복사"
            }
        }
        return switch language {
        case .system, .english: "Copy File"
        case .spanish: "Copiar archivo"
        case .german: "Datei kopieren"
        case .french: "Copier le fichier"
        case .portuguese: "Copiar ficheiro"
        case .italian: "Copia file"
        case .japanese: "ファイルをコピー"
        case .chineseSimplified: "拷贝文件"
        case .korean: "파일 복사"
        }
    }

    public func moveToTrash(count: Int) -> String {
        if count > 1 {
            return switch language {
            case .system, .english: "Move \(count) Items to Trash"
            case .spanish: "Mover \(count) elementos a la Papelera"
            case .german: "\(count) Objekte in den Papierkorb legen"
            case .french: "Placer \(count) éléments dans la Corbeille"
            case .portuguese: "Mover \(count) itens para o Lixo"
            case .italian: "Sposta \(count) elementi nel Cestino"
            case .japanese: "\(count)件をゴミ箱に入れる"
            case .chineseSimplified: "将 \(count) 项移到废纸篓"
            case .korean: "\(count)개 항목을 휴지통으로 이동"
            }
        }
        return switch language {
        case .system, .english: "Move to Trash"
        case .spanish: "Mover a la Papelera"
        case .german: "In den Papierkorb legen"
        case .french: "Placer dans la Corbeille"
        case .portuguese: "Mover para o Lixo"
        case .italian: "Sposta nel Cestino"
        case .japanese: "ゴミ箱に入れる"
        case .chineseSimplified: "移到废纸篓"
        case .korean: "휴지통으로 이동"
        }
    }

    // MARK: - Update Banner & Alerts

    public func updateBannerTitle(_ version: String) -> String {
        switch language {
        case .system, .english: "Silly Tray v\(version) is available"
        case .spanish: "Silly Tray v\(version) está disponible"
        case .german: "Silly Tray v\(version) ist verfügbar"
        case .french: "Silly Tray v\(version) est disponible"
        case .portuguese: "Silly Tray v\(version) disponível"
        case .italian: "Silly Tray v\(version) è disponibile"
        case .japanese: "Silly Tray v\(version) が利用可能です"
        case .chineseSimplified: "Silly Tray v\(version) 已发布"
        case .korean: "Silly Tray v\(version) 업데이트 있음"
        }
    }

    public var updateBannerAction: String {
        switch language {
        case .system, .english: "Get Update"
        case .spanish: "Actualizar"
        case .german: "Laden"
        case .french: "Télécharger"
        case .portuguese: "Atualizar"
        case .italian: "Scarica"
        case .japanese: "入手"
        case .chineseSimplified: "获取更新"
        case .korean: "업데이트"
        }
    }

    public var updateBannerDismissTooltip: String {
        switch language {
        case .system, .english: "Dismiss"
        case .spanish: "Cerrar"
        case .german: "Ausblenden"
        case .french: "Ignorer"
        case .portuguese: "Dispensar"
        case .italian: "Ignora"
        case .japanese: "閉じる"
        case .chineseSimplified: "忽略"
        case .korean: "닫기"
        }
    }

    public func updateAlertNewVersionTitle(_ version: String) -> String {
        switch language {
        case .system, .english: "Silly Tray v\(version) Available"
        case .spanish: "Silly Tray v\(version) disponible"
        case .german: "Silly Tray v\(version) verfügbar"
        case .french: "Silly Tray v\(version) disponible"
        case .portuguese: "Silly Tray v\(version) disponível"
        case .italian: "Silly Tray v\(version) disponibile"
        case .japanese: "Silly Tray v\(version) が利用可能です"
        case .chineseSimplified: "发现新版本 Silly Tray v\(version)"
        case .korean: "Silly Tray v\(version) 사용 가능"
        }
    }

    public func updateAlertNewVersionMessage(current: String, latest: String) -> String {
        switch language {
        case .system, .english:
            "You are running v\(current). A new release (v\(latest)) is available on GitHub."
        case .spanish:
            "Estás usando v\(current). Hay una nueva versión (v\(latest)) disponible en GitHub."
        case .german:
            "Du verwendest v\(current). Eine neue Version (v\(latest)) ist auf GitHub verfügbar."
        case .french:
            "Vous utilisez la v\(current). Une nouvelle version (v\(latest)) est disponible sur GitHub."
        case .portuguese:
            "Está a usar a v\(current). Uma nova versão (v\(latest)) está disponível no GitHub."
        case .italian:
            "Stai usando la v\(current). Una nuova versione (v\(latest)) è disponibile su GitHub."
        case .japanese:
            "現在のバージョンは v\(current) です。GitHub で新しいリリース (v\(latest)) が公開されています。"
        case .chineseSimplified:
            "当前版本为 v\(current)。GitHub 上有新版本 (v\(latest)) 可供下载。"
        case .korean:
            "현재 v\(current) 버전을 사용 중입니다. GitHub에 새 버전(v\(latest))이 출시되었습니다."
        }
    }

    public var updateAlertDownloadButton: String {
        switch language {
        case .system, .english: "Download Update"
        case .spanish: "Descargar actualización"
        case .german: "Update laden"
        case .french: "Télécharger la mise à jour"
        case .portuguese: "Transferir atualização"
        case .italian: "Scarica aggiornamento"
        case .japanese: "アップデートをダウンロード"
        case .chineseSimplified: "下载更新"
        case .korean: "업데이트 다운로드"
        }
    }

    public var updateAlertReleaseNotesButton: String {
        switch language {
        case .system, .english: "View Release Notes"
        case .spanish: "Ver notas de la versión"
        case .german: "Versionshinweise"
        case .french: "Notes de version"
        case .portuguese: "Ver notas da versão"
        case .italian: "Note di rilascio"
        case .japanese: "リリースノートを見る"
        case .chineseSimplified: "查看发行说明"
        case .korean: "릴리스 노트 보기"
        }
    }

    public var updateAlertLaterButton: String {
        switch language {
        case .system, .english: "Later"
        case .spanish: "Más tarde"
        case .german: "Später"
        case .french: "Plus tard"
        case .portuguese: "Mais tarde"
        case .italian: "Più tardi"
        case .japanese: "あとで"
        case .chineseSimplified: "稍后"
        case .korean: "나중에"
        }
    }

    public var updateAlertUpToDateTitle: String {
        switch language {
        case .system, .english: "You’re Up to Date"
        case .spanish: "Estás al día"
        case .german: "Alles aktuell"
        case .french: "Vous êtes à jour"
        case .portuguese: "Está atualizado"
        case .italian: "App aggiornata"
        case .japanese: "最新バージョンです"
        case .chineseSimplified: "已是最新版本"
        case .korean: "최신 버전입니다"
        }
    }

    public func updateAlertUpToDateMessage(_ version: String) -> String {
        switch language {
        case .system, .english:
            "Silly Tray v\(version) is currently the latest version."
        case .spanish:
            "Silly Tray v\(version) es actualmente la versión más reciente."
        case .german:
            "Silly Tray v\(version) ist derzeit die neueste Version."
        case .french:
            "Silly Tray v\(version) est actuellement la version la plus récente."
        case .portuguese:
            "Silly Tray v\(version) é atualmente a versão mais recente."
        case .italian:
            "Silly Tray v\(version) è attualmente la versione più recente."
        case .japanese:
            "Silly Tray v\(version) は現在最新バージョンです。"
        case .chineseSimplified:
            "Silly Tray v\(version) 已是目前最新版本。"
        case .korean:
            "현재 Silly Tray v\(version)이(가) 최신 버전입니다."
        }
    }

    public var updateAlertFailedTitle: String {
        switch language {
        case .system, .english: "Could Not Check for Updates"
        case .spanish: "No se pudieron buscar actualizaciones"
        case .german: "Update-Prüfung fehlgeschlagen"
        case .french: "Impossible de vérifier les mises à jour"
        case .portuguese: "Não foi possível procurar atualizações"
        case .italian: "Impossibile verificare gli aggiornamenti"
        case .japanese: "アップデートを確認できませんでした"
        case .chineseSimplified: "无法检查更新"
        case .korean: "업데이트를 확인할 수 없음"
        }
    }

    public var updateAlertFailedMessage: String {
        switch language {
        case .system, .english:
            "Unable to reach GitHub right now. Please check your internet connection and try again."
        case .spanish:
            "No se pudo conectar con GitHub en este momento. Revisa tu conexión a internet e inténtalo de nuevo."
        case .german:
            "GitHub ist derzeit nicht erreichbar. Bitte prüfe deine Internetverbindung und versuche es erneut."
        case .french:
            "Impossible de joindre GitHub pour le moment. Vérifiez votre connexion Internet et réessayez."
        case .portuguese:
            "Não foi possível contactar o GitHub neste momento. Verifique a sua ligação à internet e tente novamente."
        case .italian:
            "Impossibile raggiungere GitHub al momento. Controlla la connessione Internet e riprova."
        case .japanese:
            "現在 GitHub に接続できません。インターネット接続を確認してからもう一度お試しください。"
        case .chineseSimplified:
            "暂时无法连接到 GitHub。请检查网络连接后重试。"
        case .korean:
            "지금 GitHub에 연결할 수 없습니다. 인터넷 연결을 확인한 후 다시 시도해 주세요."
        }
    }

    public var okButton: String {
        switch language {
        case .system, .english: "OK"
        case .spanish: "Aceptar"
        case .german: "OK"
        case .french: "OK"
        case .portuguese: "OK"
        case .italian: "OK"
        case .japanese: "OK"
        case .chineseSimplified: "好"
        case .korean: "확인"
        }
    }

    // MARK: - Window Style, Shortcuts & Menu Bar (v1.2)

    public var popOutTooltip: String {
        switch language {
        case .system, .english: "Pop Out to Floating Window"
        case .spanish: "Separar en ventana flotante"
        case .german: "Als schwebendes Fenster öffnen"
        case .french: "Détacher en fenêtre flottante"
        case .portuguese: "Separar para janela flutuante"
        case .italian: "Apri in finestra mobile"
        case .japanese: "フローティングウィンドウに切り離す"
        case .chineseSimplified: "弹出为悬浮窗口"
        case .korean: "플로팅 창으로 분리"
        }
    }

    public var dockToMenuBarTooltip: String {
        switch language {
        case .system, .english: "Dock to Menu Bar"
        case .spanish: "Acoplar a la barra de menús"
        case .german: "An der Menüleiste andocken"
        case .french: "Ancrer à la barre des menus"
        case .portuguese: "Acoplar à barra de menus"
        case .italian: "Ancora alla barra dei menu"
        case .japanese: "メニューバーに戻す"
        case .chineseSimplified: "停靠回菜单栏"
        case .korean: "메뉴 막대에 도킹"
        }
    }

    public var pinWindowTooltip: String {
        switch language {
        case .system, .english: "Keep Window Open (Pin)"
        case .spanish: "Mantener ventana abierta (Fijar)"
        case .german: "Fenster geöffnet halten (Anpinnen)"
        case .french: "Garder la fenêtre ouverte (Épingler)"
        case .portuguese: "Manter janela aberta (Fixar)"
        case .italian: "Mantieni finestra aperta (Fissa)"
        case .japanese: "ウィンドウを開いたままにする (固定)"
        case .chineseSimplified: "保持窗口打开 (置顶固定)"
        case .korean: "창 열어두기 (고정)"
        }
    }

    public var unpinWindowTooltip: String {
        switch language {
        case .system, .english: "Unpin Window (Auto-Close on Click Away)"
        case .spanish: "Desfijar ventana (cerrar al hacer clic fuera)"
        case .german: "Fenster lösen (schließt beim Klick daneben)"
        case .french: "Désépingler (fermer au clic extérieur)"
        case .portuguese: "Desafixar janela (fechar ao clicar fora)"
        case .italian: "Sblocca finestra (chiudi al clic esterno)"
        case .japanese: "固定を解除 (外をクリックで閉じる)"
        case .chineseSimplified: "取消固定 (点击外部自动关闭)"
        case .korean: "고정 해제 (바깥 클릭 시 닫기)"
        }
    }

    public var windowStyleMenuTitle: String {
        switch language {
        case .system, .english: "Window Style"
        case .spanish: "Estilo de ventana"
        case .german: "Fensterstil"
        case .french: "Style de fenêtre"
        case .portuguese: "Estilo da janela"
        case .italian: "Stile finestra"
        case .japanese: "ウィンドウ表示"
        case .chineseSimplified: "窗口样式"
        case .korean: "창 스타일"
        }
    }

    public var windowStylePopover: String {
        switch language {
        case .system, .english: "Menu Bar Dropdown"
        case .spanish: "Desplegable de barra de menús"
        case .german: "Menüleisten-Popover"
        case .french: "Menu déroulant de la barre"
        case .portuguese: "Menu suspenso da barra"
        case .italian: "Menu a discesa dalla barra"
        case .japanese: "メニューバードロップダウン"
        case .chineseSimplified: "菜单栏下拉窗口"
        case .korean: "메뉴 막대 드롭다운"
        }
    }

    public var windowStyleFloating: String {
        switch language {
        case .system, .english: "Floating Window"
        case .spanish: "Ventana flotante"
        case .german: "Schwebendes Fenster"
        case .french: "Fenêtre flottante"
        case .portuguese: "Janela flutuante"
        case .italian: "Finestra mobile"
        case .japanese: "フローティングウィンドウ"
        case .chineseSimplified: "悬浮窗口"
        case .korean: "플로팅 창"
        }
    }

    public var pinFloatingWindow: String {
        switch language {
        case .system, .english: "Keep Floating Window Open"
        case .spanish: "Mantener ventana flotante abierta"
        case .german: "Schwebendes Fenster offen halten"
        case .french: "Garder la fenêtre flottante ouverte"
        case .portuguese: "Manter janela flutuante aberta"
        case .italian: "Mantieni finestra mobile aperta"
        case .japanese: "フローティングウィンドウを開いたままにする"
        case .chineseSimplified: "保持悬浮窗口打开"
        case .korean: "플로팅 창 열어두기"
        }
    }

    public var keyboardShortcutMenuTitle: String {
        switch language {
        case .system, .english: "Keyboard Shortcut"
        case .spanish: "Atajo de teclado"
        case .german: "Tastaturkurzbefehl"
        case .french: "Raccourci clavier"
        case .portuguese: "Atalho de teclado"
        case .italian: "Scorciatoia da tastiera"
        case .japanese: "キーボードショートカット"
        case .chineseSimplified: "键盘快捷键"
        case .korean: "키보드 단축키"
        }
    }

    public var enableGlobalShortcut: String {
        switch language {
        case .system, .english: "Enable Global Shortcut"
        case .spanish: "Activar atajo global"
        case .german: "Globaler Kurzbefehl aktiv"
        case .french: "Activer le raccourci global"
        case .portuguese: "Ativar atalho global"
        case .italian: "Abilita scorciatoia globale"
        case .japanese: "グローバルショートカットを有効にする"
        case .chineseSimplified: "启用全局快捷键"
        case .korean: "전역 단축키 사용"
        }
    }

    public func shortcutPresetTitle(_ display: String, isDefault: Bool) -> String {
        guard isDefault else { return display }
        return switch language {
        case .system, .english: "\(display) (Default)"
        case .spanish: "\(display) (Predeterminado)"
        case .german: "\(display) (Standard)"
        case .french: "\(display) (Par défaut)"
        case .portuguese: "\(display) (Predefinição)"
        case .italian: "\(display) (Predefinita)"
        case .japanese: "\(display) (デフォルト)"
        case .chineseSimplified: "\(display) (默认)"
        case .korean: "\(display) (기본값)"
        }
    }

    public var customizeShortcutMenuItem: String {
        switch language {
        case .system, .english: "Customize Shortcut…"
        case .spanish: "Personalizar atajo…"
        case .german: "Kurzbefehl anpassen…"
        case .french: "Personnaliser le raccourci…"
        case .portuguese: "Personalizar atalho…"
        case .italian: "Personalizza scorciatoia…"
        case .japanese: "ショートカットをカスタマイズ…"
        case .chineseSimplified: "自定义快捷键…"
        case .korean: "단축키 사용자화…"
        }
    }

    public var resetShortcutToDefault: String {
        switch language {
        case .system, .english: "Reset to Default"
        case .spanish: "Restablecer predeterminado"
        case .german: "Auf Standard zurücksetzen"
        case .french: "Réinitialiser par défaut"
        case .portuguese: "Repor predefinição"
        case .italian: "Ripristina predefinita"
        case .japanese: "デフォルトに戻す"
        case .chineseSimplified: "恢复默认快捷键"
        case .korean: "기본값으로 재설정"
        }
    }

    public var shortcutRecorderTitle: String {
        switch language {
        case .system, .english: "Set Global Shortcut"
        case .spanish: "Definir atajo global"
        case .german: "Globalen Kurzbefehl festlegen"
        case .french: "Définir le raccourci global"
        case .portuguese: "Definir atalho global"
        case .italian: "Imposta scorciatoia globale"
        case .japanese: "グローバルショートカットを設定"
        case .chineseSimplified: "设置全局快捷键"
        case .korean: "전역 단축키 설정"
        }
    }

    public var shortcutRecorderMessage: String {
        switch language {
        case .system, .english: "Press the key combination you want to use to open or hide Silly Tray."
        case .spanish: "Pulsa la combinación de teclas para abrir u ocultar Silly Tray."
        case .german: "Drücke die Tastenkombination, mit der Silly Tray geöffnet oder ausgeblendet werden soll."
        case .french: "Appuyez sur la combinaison de touches pour ouvrir ou masquer Silly Tray."
        case .portuguese: "Prima a combinação de teclas para abrir ou ocultar o Silly Tray."
        case .italian: "Premi la combinazione di tasti per aprire o nascondere Silly Tray."
        case .japanese: "Silly Tray を表示または非表示にするキーの組み合わせを押してください。"
        case .chineseSimplified: "按下要用于打开或隐藏 Silly Tray 的组合键。"
        case .korean: "Silly Tray를 열거나 숨길 때 사용할 키 조합을 누르세요."
        }
    }

    public var shortcutRecorderPlaceholder: String {
        switch language {
        case .system, .english: "Press keys…"
        case .spanish: "Pulsa las teclas…"
        case .german: "Tasten drücken…"
        case .french: "Appuyez sur des touches…"
        case .portuguese: "Prima as teclas…"
        case .italian: "Premi i tasti…"
        case .japanese: "キーを入力…"
        case .chineseSimplified: "请按下快捷键…"
        case .korean: "키를 누르세요…"
        }
    }

    public var shortcutRecorderRequirementHint: String {
        switch language {
        case .system, .english: "Include ⌘, ⌥, or ⌃ plus a key."
        case .spanish: "Incluye ⌘, ⌥ o ⌃ junto con una tecla."
        case .german: "Kombiniere ⌘, ⌥ oder ⌃ mit einer Taste."
        case .french: "Incluez ⌘, ⌥ ou ⌃ avec une touche."
        case .portuguese: "Inclua ⌘, ⌥ ou ⌃ com uma tecla."
        case .italian: "Includi ⌘, ⌥ o ⌃ con un tasto."
        case .japanese: "⌘、⌥、または ⌃ とキーを組み合わせてください。"
        case .chineseSimplified: "请包含 ⌘、⌥ 或 ⌃ 与一个按键。"
        case .korean: "⌘, ⌥ 또는 ⌃와 다른 키를 함께 누르세요."
        }
    }

    public var saveButton: String {
        switch language {
        case .system, .english: "Save"
        case .spanish: "Guardar"
        case .german: "Sichern"
        case .french: "Enregistrer"
        case .portuguese: "Guardar"
        case .italian: "Salva"
        case .japanese: "保存"
        case .chineseSimplified: "保存"
        case .korean: "저장"
        }
    }

    public var cancelButton: String {
        switch language {
        case .system, .english: "Cancel"
        case .spanish: "Cancelar"
        case .german: "Abbrechen"
        case .french: "Annuler"
        case .portuguese: "Cancelar"
        case .italian: "Annulla"
        case .japanese: "キャンセル"
        case .chineseSimplified: "取消"
        case .korean: "취소"
        }
    }

    public var shortcutUnavailableTitle: String {
        switch language {
        case .system, .english: "Shortcut Already in Use"
        case .spanish: "Atajo ya en uso"
        case .german: "Kurzbefehl bereits belegt"
        case .french: "Raccourci déjà utilisé"
        case .portuguese: "Atalho já em utilização"
        case .italian: "Scorciatoia già in uso"
        case .japanese: "ショートカットはすでに使用中です"
        case .chineseSimplified: "快捷键已被占用"
        case .korean: "단축키가 이미 사용 중입니다"
        }
    }

    public func shortcutUnavailableMessage(_ shortcut: String) -> String {
        switch language {
        case .system, .english:
            "macOS or another app is already using \(shortcut). Please choose a different shortcut."
        case .spanish:
            "macOS u otra app ya está usando \(shortcut). Elige otro atajo diferente."
        case .german:
            "macOS oder eine andere App verwendet bereits \(shortcut). Bitte wähle einen anderen Kurzbefehl."
        case .french:
            "macOS ou une autre app utilise déjà \(shortcut). Veuillez choisir un autre raccourci."
        case .portuguese:
            "O macOS ou outra app já está a usar \(shortcut). Escolha um atalho diferente."
        case .italian:
            "macOS o un'altra app sta già usando \(shortcut). Scegli una scorciatoia diversa."
        case .japanese:
            "macOS または他のアプリがすでに \(shortcut) を使用しています。別のショートカットを選択してください。"
        case .chineseSimplified:
            "macOS 或其他应用正在使用 \(shortcut)。请选择其他快捷键。"
        case .korean:
            "macOS 또는 다른 앱에서 이미 \(shortcut)을(를) 사용 중입니다. 다른 단축키를 선택해 주세요."
        }
    }

    public var coloredMenuBarIcon: String {
        switch language {
        case .system, .english: "Colored Menu Bar Icon"
        case .spanish: "Icono de barra en color"
        case .german: "Farbiges Menüleisten-Symbol"
        case .french: "Icône de barre en couleur"
        case .portuguese: "Ícone colorido na barra de menus"
        case .italian: "Icona barra dei menu a colori"
        case .japanese: "カラーメニューバーアイコン"
        case .chineseSimplified: "彩色菜单栏图标"
        case .korean: "컬러 메뉴 막대 아이콘"
        }
    }

    public func statusItemTooltip(shortcut: String?) -> String {
        if let shortcut, !shortcut.isEmpty {
            return "Silly Tray (\(shortcut))"
        }
        return "Silly Tray"
    }
}
