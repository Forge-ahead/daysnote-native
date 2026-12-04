import Foundation

// MARK: - 基础类型

enum SyncBackend: String, Codable, CaseIterable { case couchdb, webdav }
enum ThemeMode: String, Codable, CaseIterable { case light, dark, auto }
enum BackgroundStyle: String, Codable, CaseIterable { case grid, beige, cream, gray }
enum CountMode: String, Codable, CaseIterable { case countdown, countup, both }
enum RepeatMode: String, Codable { case none, yearly }

struct Category: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var color: String
    var order: Int
    var builtin: Bool?
    var updatedAt: Int64?
    var rev: String?
    enum CodingKeys: String, CodingKey { case id, name, color, order, builtin, updatedAt, rev = "_rev" }
}

struct EventItem: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var date: String
    var lunar: Bool
    var categoryId: String
    var icon: String
    var color: String
    var note: String
    var order: Int64
    var repeatMode: RepeatMode
    var showInTimeline: Bool?
    var displayMode: CountMode?
    var createdAt: Int64
    var updatedAt: Int64
    var rev: String?
    enum CodingKeys: String, CodingKey {
        case id, title, date, lunar, categoryId, icon, color, note, order
        case repeatMode = "repeat"
        case showInTimeline, displayMode, createdAt, updatedAt
        case rev = "_rev"
    }
}

struct TrashItem: Codable, Identifiable, Equatable {
    var id: String
    var kind: String          // event / category
    var title: String
    var icon: String?
    var date: String?
    var color: String?
    var deletedAt: Int64
    var source: String        // local / remote
    var payload: EventItem?
}

struct AppSettings: Codable, Equatable {
    var enabledBackends: [SyncBackend]
    var syncBackend: SyncBackend?
    var couchUrl: String
    var couchDb: String
    var couchUser: String
    var couchPassword: String
    var webdavUrl: String
    var webdavUser: String
    var webdavPassword: String
    var backupFolder: String
    var autoBackup: Bool
    var aiBaseUrl: String
    var aiKey: String
    var aiModel: String
    var autoSync: Bool
    var showFestivals: Bool
    var themeMode: ThemeMode
    var backgroundStyle: BackgroundStyle
    var icloudSync: Bool

    static let `default` = AppSettings(
        enabledBackends: [.couchdb], syncBackend: .couchdb,
        couchUrl: "", couchDb: "daysnote", couchUser: "", couchPassword: "",
        webdavUrl: "", webdavUser: "", webdavPassword: "", backupFolder: "",
        autoBackup: true, aiBaseUrl: "https://api.openai.com/v1", aiKey: "",
        aiModel: "gpt-4o-mini", autoSync: true, showFestivals: true,
        themeMode: .light, backgroundStyle: .grid, icloudSync: false
    )
}

struct SyncBaseItem: Codable { var hash: String; var updatedAt: Int64 }
typealias SyncBase = [String: SyncBaseItem]

struct ConflictItem: Identifiable, Equatable {
    var id: String
    var kind: String
    var title: String
    var local: [String: Any]
    var remote: [String: Any]
    var localTime: Int64
    var remoteTime: Int64
    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.localTime == b.localTime && a.remoteTime == b.remoteTime }
}

struct WidgetBinding: Codable, Equatable {
    var mode: String          // events / category
    var eventIds: [String]
    var categoryIds: [String]
    static let empty = WidgetBinding(mode: "category", eventIds: [], categoryIds: [])
}

// MARK: - 组件共享数据结构（App ↔ Widget，写在 App Group）

struct WidgetEvent: Codable, Equatable {
    var title: String
    var icon: String
    var date: String
    var days: Int             // 智能天数（未来=倒数 / 过去=正数），nil 模式时沿用
    var dir: String           // past / future
    var color: String
    var countdown: Int? = nil // 倒数天数（到下一次目标）
    var countup: Int? = nil   // 正数天数（从真实日期算起）
}

/// 每款组件的自定义配色与显示选项（nil = 沿用模板默认）
struct WidgetTheme: Codable, Equatable {
    var bg: String?
    var ink: String?
    var accent: String? = nil   // 色块主色（nil = 模板默认块色）
    var dayMode: String? = nil  // nil/auto=跟随事件; countup=正数; countdown=倒数
    static let `default` = WidgetTheme(bg: nil, ink: nil)
    var isDefault: Bool {
        let mode = dayMode ?? ""
        return (bg ?? "").isEmpty && (ink ?? "").isEmpty && (accent ?? "").isEmpty &&
               (mode.isEmpty || mode == "auto")
    }
}

struct WidgetPayload: Codable {
    var events: [WidgetEvent]
    /// 每款组件按自身绑定独立解析出的事件（key = 模板 id），解决多组件绑定互相覆盖的问题
    var widgetEvents: [String: [WidgetEvent]]
    var holiday: HolidayCountdown?
    var themes: [String: WidgetTheme]
    var updatedAt: TimeInterval
    enum CodingKeys: String, CodingKey { case events, widgetEvents, holiday, themes, updatedAt }
    init(events: [WidgetEvent], holiday: HolidayCountdown?, themes: [String: WidgetTheme],
         updatedAt: TimeInterval, widgetEvents: [String: [WidgetEvent]] = [:]) {
        self.events = events; self.widgetEvents = widgetEvents
        self.holiday = holiday; self.themes = themes; self.updatedAt = updatedAt
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        events = try c.decodeIfPresent([WidgetEvent].self, forKey: .events) ?? []
        widgetEvents = try c.decodeIfPresent([String: [WidgetEvent]].self, forKey: .widgetEvents) ?? [:]
        holiday = try c.decodeIfPresent(HolidayCountdown.self, forKey: .holiday)
        themes = try c.decodeIfPresent([String: WidgetTheme].self, forKey: .themes) ?? [:]
        updatedAt = try c.decodeIfPresent(TimeInterval.self, forKey: .updatedAt) ?? 0
    }
}

struct HolidayCountdown: Codable, Equatable {
    var name: String
    var icon: String
    var daysLeft: Int
    var inProgress: Bool
    var rangeText: String
    var holidayDays: Int
    var source: String
}

// MARK: - 常量

enum Constants {
    static let appGroup = "group.com.daysnote.app"
    static let schemaVersion = 7
    static let appVersion = "3.3.0"
    static let build = 52
    static let cardColors = ["#e3e9d5", "#dbe7f1", "#fbe0b8", "#f0c8c4", "#dfc8d1", "#c7ddd9", "#d7d2c4"]
    static let categoryColors = ["#f3b8c2", "#a8d3d2", "#e8786d", "#5bb894", "#f6cd6e", "#9fb8e8", "#c7a9dc"]
    static let trashTTL: TimeInterval = 180 * 86400   // 6 个月
}

func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
