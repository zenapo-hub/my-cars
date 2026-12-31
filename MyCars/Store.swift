import Foundation
import CoreLocation

/// Single source of truth for the app.
///
/// Persistence: one JSON file (data.json) plus a Files folder for document
/// copies, both inside Application Support in the app sandbox. Nothing is
/// sent anywhere; there is no account and no server.
@MainActor
final class Store: ObservableObject {
    @Published private(set) var data = AppData()
    @Published var errorMessage: String? = nil

    let location = LocationManager()

    private let fileManager = FileManager.default
    private var baseDirectory: URL
    private var filesDirectory: URL
    private var dataFileURL: URL

    init() {
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        baseDirectory = support.appendingPathComponent("MyCars", isDirectory: true)
        filesDirectory = baseDirectory.appendingPathComponent("Files", isDirectory: true)
        dataFileURL = baseDirectory.appendingPathComponent("data.json")
        try? fileManager.createDirectory(at: filesDirectory, withIntermediateDirectories: true)
        load()
        wireLocationCallbacks()
        location.resumeAutomaticMonitoringIfNeeded(enabled: data.autoParkingEnabled)
    }

    // MARK: - Persistence

    private func load() {
        guard fileManager.fileExists(atPath: dataFileURL.path) else { return }
        do {
            let raw = try Data(contentsOf: dataFileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            data = try decoder.decode(AppData.self, from: raw)
        } catch {
            // Never silently destroy unreadable data: keep the file aside
            // and start empty so the app still opens.
            let stamp = Int(Date().timeIntervalSince1970)
            let aside = baseDirectory.appendingPathComponent("data-unreadable-\(stamp).json")
            try? fileManager.moveItem(at: dataFileURL, to: aside)
            data = AppData()
            errorMessage = "קובץ הנתונים לא היה קריא, אז הוא נשמר בצד והאפליקציה התחילה ריקה. אם יש לך קובץ גיבוי, אפשר לשחזר ממנו במסך הגיבוי."
        }
    }

    private func save() {
        do {
            try fileManager.createDirectory(at: filesDirectory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let raw = try encoder.encode(data)
            try raw.write(to: dataFileURL, options: [.atomic])
        } catch {
            errorMessage = "שמירת הנתונים נכשלה: \(error.localizedDescription)"
        }
    }

    // MARK: - Vehicles

    func vehicle(id: UUID) -> Vehicle? {
        data.vehicles.first { $0.id == id }
    }

    func addVehicle(_ vehicle: Vehicle) {
        data.vehicles.append(vehicle)
        if data.activeVehicleID == nil {
            data.activeVehicleID = vehicle.id
        }
        save()
    }

    func updateVehicle(_ vehicle: Vehicle) {
        guard let index = data.vehicles.firstIndex(where: { $0.id == vehicle.id }) else { return }
        data.vehicles[index] = vehicle
        save()
    }

    func deleteVehicle(id: UUID) {
        for doc in documents(for: id) {
            try? fileManager.removeItem(at: fileURL(for: doc))
        }
        data.documents.removeAll { $0.vehicleID == id }
        data.mileageEntries.removeAll { $0.vehicleID == id }
        data.parkingSpots.removeAll { $0.vehicleID == id }
        data.vehicles.removeAll { $0.id == id }
        if data.activeVehicleID == id {
            data.activeVehicleID = data.vehicles.first?.id
        }
        save()
    }

    /// A clearly-labelled, deletable sample so the UI can be explored
    /// before real data is entered. Only added when the user taps for it.
    func addSampleVehicle() {
        var sample = Vehicle()
        sample.name = "רכב לדוגמה"
        sample.plate = "123-45-678"
        sample.model = "דגם לדוגמה"
        sample.year = 2022
        sample.color = "לבן"
        sample.notes = "זה רכב לדוגמה כדי לראות איך האפליקציה נראית. אפשר למחוק אותו בכל רגע."
        addVehicle(sample)
        let entry1 = MileageEntry(vehicleID: sample.id,
                                  date: Date().addingTimeInterval(-60 * 60 * 24 * 30),
                                  km: 45200)
        let entry2 = MileageEntry(vehicleID: sample.id, date: Date(), km: 45870)
        data.mileageEntries.append(contentsOf: [entry1, entry2])
        save()
    }

    // MARK: - Mileage

    func mileageEntries(for vehicleID: UUID) -> [MileageEntry] {
        data.mileageEntries
            .filter { $0.vehicleID == vehicleID }
            .sorted { $0.date > $1.date }
    }

    func currentMileage(for vehicleID: UUID) -> Int? {
        mileageEntries(for: vehicleID).first?.km
    }

    /// Returns an error message in Hebrew, or nil when the entry is valid.
    func validateMileage(_ entry: MileageEntry) -> String? {
        if entry.km <= 0 {
            return "הקילומטראז׳ חייב להיות מספר חיובי."
        }
        if entry.km > 2_000_000 {
            return "המספר נראה גדול מדי. בדוק שלא התווסף אפס מיותר."
        }
        if entry.date > Date().addingTimeInterval(60 * 60 * 24) {
            return "התאריך בעתיד. בחר תאריך עד היום."
        }
        // Chronology check against the neighbours (excluding itself).
        let others = data.mileageEntries
            .filter { $0.vehicleID == entry.vehicleID && $0.id != entry.id }
            .sorted { $0.date < $1.date }
        if let previous = others.last(where: { $0.date <= entry.date }), entry.km < previous.km {
            return "הקילומטראז׳ נמוך מהרישום הקודם (\(Fmt.km(previous.km)) בתאריך \(Fmt.date(previous.date))). בדוק את המספר או את התאריך."
        }
        if let next = others.first(where: { $0.date > entry.date }), entry.km > next.km {
            return "הקילומטראז׳ גבוה מרישום מאוחר יותר (\(Fmt.km(next.km)) בתאריך \(Fmt.date(next.date))). בדוק את המספר או את התאריך."
        }
        return nil
    }

    func saveMileageEntry(_ entry: MileageEntry) {
        if let index = data.mileageEntries.firstIndex(where: { $0.id == entry.id }) {
            data.mileageEntries[index] = entry
        } else {
            data.mileageEntries.append(entry)
        }
        save()
    }

    func deleteMileageEntry(id: UUID) {
        data.mileageEntries.removeAll { $0.id == id }
        save()
    }

    // MARK: - Documents

    func documents(for vehicleID: UUID) -> [CarDocument] {
        data.documents
            .filter { $0.vehicleID == vehicleID }
            .sorted { $0.addedAt > $1.addedAt }
    }

    func fileURL(for document: CarDocument) -> URL {
        filesDirectory.appendingPathComponent(document.storedFileName)
    }

    /// Copy document bytes into the app sandbox. The original (camera roll,
    /// Files, etc.) is never modified or deleted.
    @discardableResult
    func addDocument(vehicleID: UUID,
                     category: DocumentCategory,
                     title: String,
                     expiryDate: Date?,
                     fileData: Data,
                     fileExtension: String,
                     originalFileName: String) -> Bool {
        let safeExtension = fileExtension.lowercased()
            .filter { $0.isLetter || $0.isNumber }
        let storedName = UUID().uuidString + (safeExtension.isEmpty ? "" : ".\(safeExtension)")
        let destination = filesDirectory.appendingPathComponent(storedName)
        do {
            try fileManager.createDirectory(at: filesDirectory, withIntermediateDirectories: true)
            try fileData.write(to: destination, options: [.atomic])
        } catch {
            errorMessage = "שמירת המסמך נכשלה: \(error.localizedDescription)"
            return false
        }
        var document = CarDocument(vehicleID: vehicleID, storedFileName: storedName)
        document.category = category
        document.title = title
        document.expiryDate = expiryDate
        document.originalFileName = originalFileName
        data.documents.append(document)
        save()
        return true
    }

    func updateDocument(_ document: CarDocument) {
        guard let index = data.documents.firstIndex(where: { $0.id == document.id }) else { return }
        data.documents[index] = document
        save()
    }

    func deleteDocument(id: UUID) {
        if let document = data.documents.first(where: { $0.id == id }) {
            try? fileManager.removeItem(at: fileURL(for: document))
        }
        data.documents.removeAll { $0.id == id }
        save()
    }

    // MARK: - Parking

    func parkingSpot(for vehicleID: UUID) -> ParkingSpot? {
        data.parkingSpots.first { $0.vehicleID == vehicleID }
    }

    func saveParkingSpot(vehicleID: UUID, location: CLLocation, isAutomatic: Bool) {
        let spot = ParkingSpot(vehicleID: vehicleID,
                               latitude: location.coordinate.latitude,
                               longitude: location.coordinate.longitude,
                               savedAt: Date(),
                               address: nil,
                               isAutomatic: isAutomatic)
        if let index = data.parkingSpots.firstIndex(where: { $0.vehicleID == vehicleID }) {
            data.parkingSpots[index] = spot
        } else {
            data.parkingSpots.append(spot)
        }
        save()
        reverseGeocode(spot: spot)
    }

    func clearParkingSpot(vehicleID: UUID) {
        data.parkingSpots.removeAll { $0.vehicleID == vehicleID }
        save()
    }

    private func reverseGeocode(spot: ParkingSpot) {
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: spot.latitude, longitude: spot.longitude)
        geocoder.reverseGeocodeLocation(location, preferredLocale: Fmt.locale) { [weak self] placemarks, _ in
            guard let placemark = placemarks?.first else { return }
            let parts = [placemark.thoroughfare, placemark.subThoroughfare, placemark.locality]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
            guard !parts.isEmpty else { return }
            let address = parts.joined(separator: " ")
            Task { @MainActor [weak self] in
                guard let self else { return }
                // Only fill the address if this exact spot is still saved.
                guard let index = self.data.parkingSpots.firstIndex(where: {
                    $0.vehicleID == spot.vehicleID && $0.savedAt == spot.savedAt
                }) else { return }
                self.data.parkingSpots[index].address = address
                self.save()
            }
        }
    }

    // MARK: - Automatic parking settings

    func setAutoParking(enabled: Bool, activeVehicleID: UUID?) {
        data.autoParkingEnabled = enabled
        if let activeVehicleID {
            data.activeVehicleID = activeVehicleID
        }
        save()
        if enabled {
            location.startAutomaticMonitoring()
        } else {
            location.stopAutomaticMonitoring()
        }
    }

    func setActiveVehicle(id: UUID) {
        data.activeVehicleID = id
        save()
    }

    private func wireLocationCallbacks() {
        location.onAutomaticArrival = { [weak self] location in
            guard let self, self.data.autoParkingEnabled,
                  let vehicleID = self.data.activeVehicleID,
                  self.vehicle(id: vehicleID) != nil else { return }
            self.saveParkingSpot(vehicleID: vehicleID, location: location, isAutomatic: true)
        }
    }

    // MARK: - Backup / restore

    /// Builds the one-file backup and writes it to a temporary file that
    /// can be shared to iCloud Drive / Files / mail.
    func makeBackupFile() throws -> URL {
        var backup = BackupFile()
        backup.appVersion = AppInfo.shortVersion
        backup.data = data
        for document in data.documents {
            let url = fileURL(for: document)
            if let bytes = try? Data(contentsOf: url) {
                backup.documentFiles[document.storedFileName] = bytes
            }
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let raw = try encoder.encode(backup)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        let name = "MyCars-backup-\(formatter.string(from: Date())).mycarsbackup"
        let url = fileManager.temporaryDirectory.appendingPathComponent(name)
        try raw.write(to: url, options: [.atomic])
        return url
    }

    /// Validates a backup file without changing anything. Returns the
    /// parsed backup, or throws with a Hebrew explanation.
    func parseBackup(at url: URL) throws -> BackupFile {
        let needsScope = url.startAccessingSecurityScopedResource()
        defer { if needsScope { url.stopAccessingSecurityScopedResource() } }
        let raw = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup: BackupFile
        do {
            backup = try decoder.decode(BackupFile.self, from: raw)
        } catch {
            throw BackupError.notABackup
        }
        guard backup.formatVersion >= 1, backup.formatVersion <= 1 else {
            throw BackupError.unsupportedVersion
        }
        // Referential sanity: every child row must point at a real vehicle,
        // and every document must carry its file bytes.
        let vehicleIDs = Set(backup.data.vehicles.map { $0.id })
        let childrenOK =
            backup.data.mileageEntries.allSatisfy { vehicleIDs.contains($0.vehicleID) } &&
            backup.data.documents.allSatisfy { vehicleIDs.contains($0.vehicleID) } &&
            backup.data.parkingSpots.allSatisfy { vehicleIDs.contains($0.vehicleID) }
        guard childrenOK else { throw BackupError.damaged }
        for document in backup.data.documents {
            guard backup.documentFiles[document.storedFileName] != nil else {
                throw BackupError.damaged
            }
            // Stored names come from the file; refuse anything path-like.
            guard !document.storedFileName.contains("/"),
                  !document.storedFileName.contains("..") else {
                throw BackupError.damaged
            }
        }
        return backup
    }

    /// Replaces ALL current data with the backup. Call only after the user
    /// confirmed the replace warning and parseBackup succeeded. Document
    /// files are written first; existing files are removed only after the
    /// new set is safely on disk.
    func restore(from backup: BackupFile) throws {
        try fileManager.createDirectory(at: filesDirectory, withIntermediateDirectories: true)
        for (name, bytes) in backup.documentFiles {
            let destination = filesDirectory.appendingPathComponent(name)
            try bytes.write(to: destination, options: [.atomic])
        }
        let keep = Set(backup.documentFiles.keys)
        let existing = (try? fileManager.contentsOfDirectory(atPath: filesDirectory.path)) ?? []
        for name in existing where !keep.contains(name) {
            try? fileManager.removeItem(at: filesDirectory.appendingPathComponent(name))
        }
        data = backup.data
        if let activeID = data.activeVehicleID, vehicle(id: activeID) != nil {
            // Keep the restored active vehicle.
        } else {
            data.activeVehicleID = data.vehicles.first?.id
        }
        save()
        if data.autoParkingEnabled {
            location.startAutomaticMonitoring()
        } else {
            location.stopAutomaticMonitoring()
        }
    }

    enum BackupError: LocalizedError {
        case notABackup
        case unsupportedVersion
        case damaged

        var errorDescription: String? {
            switch self {
            case .notABackup:
                return "הקובץ שנבחר אינו קובץ גיבוי של ״הרכבים שלי״. לא שונה שום דבר."
            case .unsupportedVersion:
                return "הגיבוי נוצר בגרסה חדשה יותר של האפליקציה. לא שונה שום דבר."
            case .damaged:
                return "קובץ הגיבוי פגום או חסרים בו מסמכים. לא שונה שום דבר."
            }
        }
    }
}
