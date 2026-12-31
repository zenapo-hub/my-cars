import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var backupURL: URL? = nil
    @State private var showingImporter = false
    @State private var pendingRestore: BackupFile? = nil
    @State private var message: String? = nil

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("גיבוי בקובץ אחד", systemImage: "externaldrive.fill")
                            .font(.headline)
                        Text("הקובץ מכיל את כל הרכבים, המסמכים, רישומי הקילומטראז׳ ומיקומי החניה. שמור אותו ב־iCloud Drive או בקבצים, כדי שתוכל לשחזר אם תחליף אייפון או תמחק את האפליקציה.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(summaryText)
                            .font(.subheadline)
                    }
                    .padding(.vertical, 4)
                    Button {
                        createBackup()
                    } label: {
                        Label("צור קובץ גיבוי", systemImage: "square.and.arrow.up.fill")
                    }
                    if let backupURL {
                        ShareLink(item: backupURL) {
                            Label("שתף / שמור את קובץ הגיבוי", systemImage: "folder.fill")
                        }
                        Text(backupURL.lastPathComponent)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("יצירת גיבוי")
                }

                Section {
                    Button {
                        showingImporter = true
                    } label: {
                        Label("בחר קובץ גיבוי לשחזור", systemImage: "square.and.arrow.down.fill")
                    }
                } header: {
                    Text("שחזור מגיבוי")
                } footer: {
                    Text("שחזור מחליף את כל הנתונים הנוכחיים בנתונים שבקובץ. לפני ההחלפה תוצג אזהרה, וקובץ לא תקין לא ישנה שום דבר.")
                }

                Section {
                    Text(AppInfo.versionLabel)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("גיבוי ושחזור")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("סגור") { dismiss() }
                }
            }
            .fileImporter(isPresented: $showingImporter,
                          allowedContentTypes: [.myCarsBackup, .json, .data]) { result in
                handleImport(result)
            }
            .confirmationDialog("להחליף את כל הנתונים?",
                                isPresented: restorePresented,
                                titleVisibility: .visible) {
                Button("כן, שחזר והחלף הכול", role: .destructive) {
                    performRestore()
                }
                Button("ביטול", role: .cancel) {
                    pendingRestore = nil
                }
            } message: {
                Text(restoreWarning)
            }
            .alert("גיבוי ושחזור", isPresented: messagePresented) {
                Button("אישור", role: .cancel) { message = nil }
            } message: {
                Text(message ?? "")
            }
        }
    }

    private var summaryText: String {
        let vehicles = store.data.vehicles.count
        let documents = store.data.documents.count
        let entries = store.data.mileageEntries.count
        return "כרגע באפליקציה: \(vehicles) רכבים, \(documents) מסמכים, \(entries) רישומי קילומטראז׳."
    }

    private var restoreWarning: String {
        guard let pendingRestore else { return "" }
        let vehicles = pendingRestore.data.vehicles.count
        let documents = pendingRestore.data.documents.count
        return "הקובץ נוצר בתאריך \(Fmt.dateTime(pendingRestore.exportedAt)) ומכיל \(vehicles) רכבים ו־\(documents) מסמכים. השחזור ימחק את כל מה שיש עכשיו באפליקציה ויחליף אותו בתוכן הקובץ. אי אפשר לבטל."
    }

    private var restorePresented: Binding<Bool> {
        Binding(get: { pendingRestore != nil },
                set: { if !$0 { pendingRestore = nil } })
    }

    private var messagePresented: Binding<Bool> {
        Binding(get: { message != nil },
                set: { if !$0 { message = nil } })
    }

    private func createBackup() {
        do {
            backupURL = try store.makeBackupFile()
            message = "קובץ הגיבוי מוכן. לחץ על ״שתף / שמור את קובץ הגיבוי״ ושמור אותו ב־iCloud Drive או בקבצים."
        } catch {
            message = "יצירת הגיבוי נכשלה: \(error.localizedDescription)"
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            message = "בחירת הקובץ נכשלה: \(error.localizedDescription)"
        case .success(let url):
            do {
                pendingRestore = try store.parseBackup(at: url)
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func performRestore() {
        guard let pendingRestore else { return }
        do {
            try store.restore(from: pendingRestore)
            message = "השחזור הושלם. הנתונים מהגיבוי נמצאים עכשיו באפליקציה."
        } catch {
            message = "השחזור נכשל באמצע: \(error.localizedDescription). אם משהו נראה חסר, נסה לשחזר שוב מאותו קובץ."
        }
        self.pendingRestore = nil
    }
}
