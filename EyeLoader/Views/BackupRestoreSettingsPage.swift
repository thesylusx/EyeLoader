import SwiftUI
import UniformTypeIdentifiers
import CoreFoundation

// MARK: - Backup format

private struct NovaSurfBackup: Codable {
    let format: String
    let schemaVersion: Int
    let createdAt: Date
    let dataStores: [String: Data]
    let settings: [String: BackupSettingValue]

    static let formatName = "com.novasurf.browser-backup"
    static let currentVersion = 1
}

private enum BackupSettingValue: Codable, Equatable {
    case bool(Bool)
    case integer(Int)
    case double(Double)
    case string(String)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Bool.self) { self = .bool(value); return }
        if let value = try? container.decode(Int.self) { self = .integer(value); return }
        if let value = try? container.decode(Double.self) { self = .double(value); return }
        if let value = try? container.decode(String.self) { self = .string(value); return }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported setting value")
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .bool(let value): try container.encode(value)
        case .integer(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        }
    }

    var foundationValue: Any {
        switch self {
        case .bool(let value): return value
        case .integer(let value): return value
        case .double(let value): return value
        case .string(let value): return value
        }
    }
}

private struct BackupPreview {
    let bookmarkCount: Int
    let historyCount: Int
    let shortcutCount: Int
    let userScriptCount: Int
    let customisedSiteCount: Int
    let createdAt: Date
}

private struct BackupJSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - Backup service

private enum BackupRestoreService {
    private static let dataKeys = [
        "eyeloader.bookmarks",
        "eyeloader.history",
        "eyeloader.shortcuts",
        "eyeloader.userscripts",
        "eyeloader.userscripts.values",
        "eyeloader.siteSettings"
    ]

    private static let settingKeys = Array(Set(
        BrowserSettings.resettableKeys +
        [SearchEngine.storageKey, "eyeloader.themeMode", "eyeloader.userscripts.enabled", "eyeloader.notifyDownloads", DownloadManager.clipboardKey]
    )).sorted()

    static func makeBackup() throws -> Data {
        let defaults = UserDefaults.standard
        var stores: [String: Data] = [:]
        for key in dataKeys {
            if let data = defaults.data(forKey: key) { stores[key] = data }
        }

        var settings: [String: BackupSettingValue] = [:]
        for key in settingKeys {
            guard let value = defaults.object(forKey: key) else { continue }
            if let string = value as? String {
                settings[key] = .string(string)
            } else if let number = value as? NSNumber {
                if CFGetTypeID(number) == CFBooleanGetTypeID() {
                    settings[key] = .bool(number.boolValue)
                } else {
                    settings[key] = .integer(number.intValue)
                }
            }
        }

        let backup = NovaSurfBackup(format: NovaSurfBackup.formatName,
                                    schemaVersion: NovaSurfBackup.currentVersion,
                                    createdAt: Date(),
                                    dataStores: stores,
                                    settings: settings)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(backup)
        guard data.count <= 25 * 1024 * 1024 else { throw BackupError.fileTooLarge }
        return data
    }

    static func decodeAndValidate(_ data: Data) throws -> (NovaSurfBackup, BackupPreview) {
        guard data.count <= 25 * 1024 * 1024 else {
            throw BackupError.fileTooLarge
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(NovaSurfBackup.self, from: data)

        guard backup.format == NovaSurfBackup.formatName else { throw BackupError.wrongFormat }
        guard backup.schemaVersion == NovaSurfBackup.currentVersion else { throw BackupError.unsupportedVersion }

        for key in backup.dataStores.keys where !dataKeys.contains(key) {
            throw BackupError.unknownData
        }
        for key in backup.settings.keys where !settingKeys.contains(key) {
            throw BackupError.unknownSetting
        }

        let bookmarks = try decodeStore([Bookmark].self, key: "eyeloader.bookmarks", from: backup)
        let history = try decodeStore([HistoryEntry].self, key: "eyeloader.history", from: backup)
        let shortcuts = try decodeStore([Shortcut].self, key: "eyeloader.shortcuts", from: backup)
        let scripts = try decodeStore([UserScript].self, key: "eyeloader.userscripts", from: backup)
        _ = try decodeStore([String: [String: String]].self, key: "eyeloader.userscripts.values", from: backup)
        let sites = try decodeStore([String: SiteSettings].self, key: "eyeloader.siteSettings", from: backup)

        guard bookmarks.count <= 5_000, history.count <= 500, shortcuts.count <= 200,
              scripts.count <= 200, sites.count <= 2_000 else {
            throw BackupError.invalidContents
        }
        guard bookmarks.allSatisfy({ Self.isWebURL($0.url) }),
              history.allSatisfy({ Self.isWebURL($0.url) }),
              shortcuts.allSatisfy({ Self.isWebURL($0.url) }),
              scripts.allSatisfy({ $0.code.utf8.count <= 1_000_000 }),
              sites.values.allSatisfy({ $0.zoom == nil || (50...300).contains($0.zoom!) }) else {
            throw BackupError.invalidContents
        }

        let preview = BackupPreview(bookmarkCount: bookmarks.count,
                                    historyCount: history.count,
                                    shortcutCount: shortcuts.count,
                                    userScriptCount: scripts.count,
                                    customisedSiteCount: sites.count,
                                    createdAt: backup.createdAt)
        return (backup, preview)
    }

    static func restore(_ backup: NovaSurfBackup) throws {
        // Keep a validated snapshot so a failed read-back can restore the previous data.
        let previousData = try makeBackup()
        let previous = try decodeAndValidate(previousData).0
        write(backup)

        do {
            let restored = try decodeAndValidate(makeBackup()).0
            guard restored.dataStores == backup.dataStores, restored.settings == backup.settings else {
                throw BackupError.restoreVerificationFailed
            }
        } catch {
            write(previous)
            throw error
        }
    }

    private static func write(_ backup: NovaSurfBackup) {
        let defaults = UserDefaults.standard
        for key in dataKeys {
            if let data = backup.dataStores[key] { defaults.set(data, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        for key in settingKeys {
            if let value = backup.settings[key] { defaults.set(value.foundationValue, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
    }
    private static func decodeStore<T: Decodable>(_ type: T.Type,
                                                   key: String,
                                                   from backup: NovaSurfBackup) throws -> T {
        guard let data = backup.dataStores[key] else {
            let emptyJSON = ["eyeloader.bookmarks", "eyeloader.history", "eyeloader.shortcuts", "eyeloader.userscripts"].contains(key) ? "[]" : "{}"
            guard let empty = emptyJSON.data(using: .utf8) else { throw BackupError.invalidContents }
            return try JSONDecoder().decode(type, from: empty)
        }
        return try JSONDecoder().decode(type, from: data)
    }

    private static func isWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), url.host != nil else { return false }
        return scheme == "http" || scheme == "https"
    }
}

private enum BackupError: LocalizedError {
    case fileTooLarge, wrongFormat, unsupportedVersion, unknownData, unknownSetting, invalidContents, restoreVerificationFailed

    var errorDescription: String? {
        switch self {
        case .fileTooLarge: return "This backup is larger than the 25 MB safety limit."
        case .wrongFormat: return "This is not a NovaSurf backup file."
        case .unsupportedVersion: return "This backup uses a version this app cannot restore."
        case .unknownData: return "The backup contains an unrecognised data section."
        case .unknownSetting: return "The backup contains an unrecognised setting."
        case .invalidContents: return "The backup contains invalid or unsupported data."
        case .restoreVerificationFailed: return "NovaSurf could not verify the restored data. The previous data has been put back."
        }
    }
}

// MARK: - Settings UI

struct BackupRestoreSettingsPage: View {
    @State private var exportDocument: BackupJSONDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var selectedBackup: NovaSurfBackup?
    @State private var preview: BackupPreview?
    @State private var confirmRestore = false
    @State private var info: String?
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Button {
                    do {
                        exportDocument = BackupJSONDocument(data: try BackupRestoreService.makeBackup())
                        showExporter = true
                    } catch {
                        self.error = error.localizedDescription
                    }
                } label: {
                    Label("Export Backup to Files", systemImage: "square.and.arrow.up")
                }

                Button {
                    showImporter = true
                } label: {
                    Label("Import Backup from Files", systemImage: "square.and.arrow.down")
                }
            } footer: {
                Text("Creates a versioned JSON file containing bookmarks, history, start-page shortcuts, userscripts, customised website settings and supported browser preferences.")
            }

            if let preview = preview {
                Section("Backup Preview") {
                    LabeledContent("Created", value: preview.createdAt.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("Bookmarks", value: "\(preview.bookmarkCount)")
                    LabeledContent("History entries", value: "\(preview.historyCount)")
                    LabeledContent("Saved start-page shortcuts", value: "\(preview.shortcutCount)")
                    LabeledContent("Userscripts", value: "\(preview.userScriptCount)")
                    LabeledContent("Customised websites", value: "\(preview.customisedSiteCount)")
                    Button("Restore This Backup", role: .destructive) { confirmRestore = true }
                }
                Section {
                    Text("Userscripts contain executable code. Restore only a backup you trust. If no saved shortcut list is present, NovaSurf uses its default shortcuts. Restored data and settings become active after you close and reopen NovaSurf.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Not Included") {
                Text("Website cookies and login sessions, browsing cache, downloaded files, active download tasks and custom wallpaper images are not included.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .settingsPage("Backup & Restore")
        .fileExporter(isPresented: $showExporter,
                      document: exportDocument,
                      contentType: .json,
                      defaultFilename: "NovaSurf-Backup") { result in
            switch result {
            case .success:
                info = "Backup exported successfully."
            case .failure(let exportError):
                error = exportError.localizedDescription
            }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.json],
                      allowsMultipleSelection: false) { result in
            do {
                let urls = try result.get()
                guard let url = urls.first else { return }
                let hasAccess = url.startAccessingSecurityScopedResource()
                defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let decoded = try BackupRestoreService.decodeAndValidate(data)
                selectedBackup = decoded.0
                preview = decoded.1
            } catch {
                self.error = error.localizedDescription
            }
        }
        .confirmationDialog("Restore this NovaSurf backup?",
                            isPresented: $confirmRestore,
                            titleVisibility: .visible) {
            Button("Restore Backup", role: .destructive) {
                guard let backup = selectedBackup else { return }
                do {
                    try BackupRestoreService.restore(backup)
                    selectedBackup = nil
                    preview = nil
                    info = "Restore completed. Close and reopen NovaSurf to load the restored data and settings."
                } catch {
                    self.error = error.localizedDescription
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The selected backup will replace the matching bookmarks, history, shortcuts, userscripts, website settings and supported preferences on this device.")
        }
        .alert("Backup & Restore", isPresented: Binding(
            get: { info != nil },
            set: { if !$0 { info = nil } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(info ?? "")
        }
        .alert("Could Not Complete", isPresented: Binding(
            get: { error != nil },
            set: { if !$0 { error = nil } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(error ?? "")
        }
    }
}
