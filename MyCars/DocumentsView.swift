import SwiftUI
import PhotosUI
import QuickLook
import UniformTypeIdentifiers
import UIKit

struct DocumentsView: View {
    @EnvironmentObject private var store: Store
    let vehicleID: UUID

    @State private var showingCamera = false
    @State private var showingPhotoPicker = false
    @State private var showingFileImporter = false
    @State private var photoItem: PhotosPickerItem? = nil
    @State private var pending: PendingDocument? = nil
    @State private var editingDocument: CarDocument? = nil
    @State private var previewURL: URL? = nil
    @State private var documentToDelete: CarDocument? = nil
    @State private var message: String? = nil

    private struct PendingDocument: Identifiable {
        let id = UUID()
        var data: Data
        var fileExtension: String
        var originalFileName: String
    }

    var body: some View {
        List {
            if store.documents(for: vehicleID).isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("אין עדיין מסמכים לרכב הזה", systemImage: "folder")
                            .font(.headline)
                        Text("צלם את רישיון הרכב והביטוח, או הוסף קובץ PDF מהקבצים. נשמר עותק בתוך האפליקציה; המקור לא נגע.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            ForEach(store.documents(for: vehicleID)) { document in
                Button {
                    previewURL = store.fileURL(for: document)
                } label: {
                    documentRow(document)
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        documentToDelete = document
                    } label: {
                        Label("מחק", systemImage: "trash.fill")
                    }
                    Button {
                        editingDocument = document
                    } label: {
                        Label("ערוך", systemImage: "pencil")
                    }
                    .tint(.blue)
                }
                .contextMenu {
                    ShareLink(item: store.fileURL(for: document)) {
                        Label("שתף מסמך", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        editingDocument = document
                    } label: {
                        Label("ערוך פרטים", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        documentToDelete = document
                    } label: {
                        Label("מחק", systemImage: "trash.fill")
                    }
                }
            }
        }
        .navigationTitle("מסמכים")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button {
                            showingCamera = true
                        } label: {
                            Label("צלם מסמך", systemImage: "camera.fill")
                        }
                    }
                    Button {
                        showingPhotoPicker = true
                    } label: {
                        Label("בחר מהתמונות", systemImage: "photo.fill")
                    }
                    Button {
                        showingFileImporter = true
                    } label: {
                        Label("בחר מקבצים (תמונה או PDF)", systemImage: "folder.fill")
                    }
                } label: {
                    Label("הוסף מסמך", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingCamera) {
            CameraPicker { image in
                if let data = image.jpegData(compressionQuality: 0.85) {
                    pending = PendingDocument(data: data,
                                              fileExtension: "jpg",
                                              originalFileName: "צילום מסמך")
                } else {
                    message = "הצילום לא נשמר. נסה שוב."
                }
            }
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $showingPhotoPicker,
                      selection: $photoItem,
                      matching: .images)
        .fileImporter(isPresented: $showingFileImporter,
                      allowedContentTypes: [.pdf, .image]) { result in
            handleFileImport(result)
        }
        .onChange(of: photoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                await loadPhoto(newItem)
                photoItem = nil
            }
        }
        .sheet(item: $pending) { pendingDocument in
            DocumentMetadataView(title: "מסמך חדש",
                                 initialTitle: "",
                                 initialCategory: .license,
                                 initialExpiry: nil) { title, category, expiry in
                store.addDocument(vehicleID: vehicleID,
                                  category: category,
                                  title: title,
                                  expiryDate: expiry,
                                  fileData: pendingDocument.data,
                                  fileExtension: pendingDocument.fileExtension,
                                  originalFileName: pendingDocument.originalFileName)
            }
        }
        .sheet(item: $editingDocument) { document in
            DocumentMetadataView(title: "עריכת מסמך",
                                 initialTitle: document.title,
                                 initialCategory: document.category,
                                 initialExpiry: document.expiryDate) { title, category, expiry in
                var updated = document
                updated.title = title
                updated.category = category
                updated.expiryDate = expiry
                store.updateDocument(updated)
            }
        }
        .quickLookPreview($previewURL)
        .confirmationDialog("למחוק את המסמך?",
                            isPresented: deletePresented,
                            titleVisibility: .visible) {
            Button("מחק מסמך", role: .destructive) {
                if let documentToDelete {
                    store.deleteDocument(id: documentToDelete.id)
                }
                documentToDelete = nil
            }
            Button("ביטול", role: .cancel) { documentToDelete = nil }
        } message: {
            Text("רק העותק שבתוך האפליקציה יימחק. המקור בתמונות או בקבצים לא נגע.")
        }
        .alert("מסמכים", isPresented: messagePresented) {
            Button("אישור", role: .cancel) { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private var deletePresented: Binding<Bool> {
        Binding(get: { documentToDelete != nil },
                set: { if !$0 { documentToDelete = nil } })
    }

    private var messagePresented: Binding<Bool> {
        Binding(get: { message != nil },
                set: { if !$0 { message = nil } })
    }

    private func documentRow(_ document: CarDocument) -> some View {
        HStack(spacing: 12) {
            Image(systemName: document.isPDF ? "doc.richtext.fill" : document.category.systemImage)
                .font(.title3)
                .foregroundStyle(.blue)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(document.title.isEmpty ? document.category.hebrewName : document.title)
                    .font(.headline)
                Text(document.category.hebrewName + " · נוסף " + Fmt.date(document.addedAt))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let expiry = document.expiryDate {
                    Text(expiryText(expiry))
                        .font(.subheadline)
                        .foregroundStyle(expiry < Date() ? .red : .secondary)
                }
            }
            Spacer()
            ShareLink(item: store.fileURL(for: document)) {
                Image(systemName: "square.and.arrow.up")
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func expiryText(_ expiry: Date) -> String {
        if expiry < Date() {
            return "פג תוקף ב־\(Fmt.date(expiry))"
        }
        return "בתוקף עד \(Fmt.date(expiry))"
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                message = "לא הצלחתי לקרוא את התמונה שנבחרה."
                return
            }
            let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
            pending = PendingDocument(data: data,
                                      fileExtension: ext,
                                      originalFileName: "תמונה מהגלריה")
        } catch {
            message = "קריאת התמונה נכשלה: \(error.localizedDescription)"
        }
    }

    private func handleFileImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            message = "בחירת הקובץ נכשלה: \(error.localizedDescription)"
        case .success(let url):
            let needsScope = url.startAccessingSecurityScopedResource()
            defer { if needsScope { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                pending = PendingDocument(data: data,
                                          fileExtension: url.pathExtension,
                                          originalFileName: url.lastPathComponent)
            } catch {
                message = "קריאת הקובץ נכשלה: \(error.localizedDescription)"
            }
        }
    }
}

/// Title / category / optional expiry, used for both new and existing docs.
struct DocumentMetadataView: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let initialTitle: String
    let initialCategory: DocumentCategory
    let initialExpiry: Date?
    var onSave: (String, DocumentCategory, Date?) -> Void

    @State private var docTitle: String = ""
    @State private var category: DocumentCategory = .other
    @State private var hasExpiry: Bool = false
    @State private var expiry: Date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section("פרטי המסמך") {
                    TextField("כותרת (למשל: רישיון רכב 2026)", text: $docTitle)
                    Picker("סוג", selection: $category) {
                        ForEach(DocumentCategory.allCases) { item in
                            Text(item.hebrewName).tag(item)
                        }
                    }
                }
                Section {
                    Toggle("יש תאריך תפוגה", isOn: $hasExpiry)
                    if hasExpiry {
                        DatePicker("בתוקף עד", selection: $expiry, displayedComponents: .date)
                    }
                } footer: {
                    Text("התאריך מוצג על המסמך. בגרסה הזו אין התראות תזכורת.")
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("ביטול") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("שמור") {
                        onSave(docTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                               category,
                               hasExpiry ? expiry : nil)
                        dismiss()
                    }
                }
            }
            .onAppear {
                docTitle = initialTitle
                category = initialCategory
                hasExpiry = initialExpiry != nil
                expiry = initialExpiry ?? Date()
            }
        }
    }
}
