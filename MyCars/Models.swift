import Foundation

// MARK: - Core data model
//
// Everything in this file is plain Codable data. The whole app state is one
// AppData value persisted as JSON in the app sandbox (see Store.swift), and
// the same shape is embedded in the one-file backup.

struct Vehicle: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String = ""
    var plate: String = ""
    var model: String = ""
    var year: Int? = nil
    var color: String = ""
    var notes: String = ""
    var createdAt: Date = Date()
}

struct MileageEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var vehicleID: UUID
    var date: Date = Date()
    var km: Int
    var note: String = ""
}

enum DocumentCategory: String, Codable, CaseIterable, Identifiable {
    case license = "license"
    case insurance = "insurance"
    case invoice = "invoice"
    case other = "other"

    var id: String { rawValue }

    var hebrewName: String {
        switch self {
        case .license: return "רישיון רכב"
        case .insurance: return "ביטוח"
        case .invoice: return "חשבונית"
        case .other: return "אחר"
        }
    }

    var systemImage: String {
        switch self {
        case .license: return "doc.text.fill"
        case .insurance: return "shield.fill"
        case .invoice: return "receipt.fill"
        case .other: return "folder.fill"
        }
    }
}

struct CarDocument: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var vehicleID: UUID
    var category: DocumentCategory = .other
    var title: String = ""
    /// File name inside the app's own Files folder (never a user path).
    var storedFileName: String
    var originalFileName: String = ""
    var addedAt: Date = Date()
    var expiryDate: Date? = nil

    var isPDF: Bool {
        storedFileName.lowercased().hasSuffix(".pdf")
    }
}

struct ParkingSpot: Identifiable, Codable, Equatable {
    var vehicleID: UUID
    var latitude: Double
    var longitude: Double
    var savedAt: Date = Date()
    var address: String? = nil
    var isAutomatic: Bool = false

    var id: UUID { vehicleID }
}

struct AppData: Codable, Equatable {
    var vehicles: [Vehicle] = []
    var mileageEntries: [MileageEntry] = []
    var documents: [CarDocument] = []
    var parkingSpots: [ParkingSpot] = []
    /// Vehicle that automatic parking saving is assigned to.
    var activeVehicleID: UUID? = nil
    var autoParkingEnabled: Bool = false
}

/// One-file backup: all app data plus the document files themselves
/// (base64 inside JSON, which is how Codable encodes Data by default).
struct BackupFile: Codable {
    var formatVersion: Int = 1
    var exportedAt: Date = Date()
    var appVersion: String = ""
    var data: AppData = AppData()
    /// storedFileName -> file contents
    var documentFiles: [String: Data] = [:]
}

// MARK: - Formatting helpers (Hebrew / Israel)

enum Fmt {
    static let locale = Locale(identifier: "he_IL")

    static func date(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: date)
    }

    static func dateTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: date)
    }

    static func km(_ value: Int) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        let number = f.string(from: NSNumber(value: value)) ?? "\(value)"
        return "\(number) ק״מ"
    }

    static func signedKm(_ value: Int) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        let number = f.string(from: NSNumber(value: abs(value))) ?? "\(abs(value))"
        return value >= 0 ? "+\(number) ק״מ" : "−\(number) ק״מ"
    }

    /// "לפני שעתיים" style relative time, in Hebrew.
    static func relative(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = locale
        f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: Date())
    }
}

enum AppInfo {
    static var versionLabel: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "גרסה \(version) (\(build))"
    }

    static var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }
}
