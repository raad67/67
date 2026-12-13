import Foundation
import Darwin

// MARK: - Resolution model and presets

struct CanvasResolution: Equatable {
    let width: Int
    let height: Int

    var orientationLabel: String { width >= height ? "Landscape" : "Portrait" }
    var megapixels: String { String(format: "%.2f MP", Double(width * height) / 1_000_000) }
    var displayValue: String { "\(width) × \(height)" }
}

struct ResolutionPreset: Identifiable {
    let id: String
    let name: String
    let resolution: CanvasResolution

    static let all = [
        ResolutionPreset(id: "pro11-m2", name: "iPad Pro 11 M2", resolution: .init(width: 2388, height: 1668)),
        ResolutionPreset(id: "mini5", name: "iPad mini 5", resolution: .init(width: 2048, height: 1536)),
        ResolutionPreset(id: "ipad8", name: "iPad 8", resolution: .init(width: 2160, height: 1620)),
        ResolutionPreset(id: "fullhd", name: "Full HD", resolution: .init(width: 1920, height: 1080))
    ]
}

enum ResolutionEditorError: LocalizedError {
    case invalidNumber, outOfRange, invalidPropertyList, verificationFailed

    var errorDescription: String? {
        switch self {
        case .invalidNumber: return "Enter whole numbers for width and height."
        case .outOfRange: return "Dimensions must be between 320 and 6000 pixels, with at most 25 million pixels total."
        case .invalidPropertyList: return "The display configuration is not a valid property list."
        case .verificationFailed: return "The device did not report the requested canvas values after writing."
        }
    }
}

// MARK: - Local backups

enum BackupStore {
    private static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("67/ResolutionBackups", isDirectory: true)
    private static let latestName = "latest-original.plist"

    static var latestURL: URL { folder.appendingPathComponent(latestName) }
    static var hasBackup: Bool { FileManager.default.fileExists(atPath: latestURL.path) }

    static func save(_ data: Data) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        try data.write(
            to: folder.appendingPathComponent("original-\(formatter.string(from: Date())).plist"),
            options: .atomic
        )
        try data.write(to: latestURL, options: .atomic)
    }

    static func loadLatest() throws -> Data {
        guard hasBackup else { throw BackupStoreError.noBackup }
        return try Data(contentsOf: latestURL)
    }
}

enum BackupStoreError: LocalizedError {
    case noBackup
    var errorDescription: String? { "There is no saved original display configuration to restore." }
}

// MARK: - Plist editor

enum ResolutionPlistEditor {
    static func validate(width: Int, height: Int) throws {
        let product = width.multipliedReportingOverflow(by: height)
        guard (320...6000).contains(width), (320...6000).contains(height),
              !product.overflow, product.partialValue <= 25_000_000 else {
            throw ResolutionEditorError.outOfRange
        }
    }

    static func values(from data: Data) throws -> CanvasResolution? {
        let root: Any
        do { root = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) }
        catch { throw ResolutionEditorError.invalidPropertyList }
        guard let dictionary = root as? [String: Any] else { throw ResolutionEditorError.invalidPropertyList }
        guard let width = (dictionary["canvas_width"] as? NSNumber)?.intValue,
              let height = (dictionary["canvas_height"] as? NSNumber)?.intValue else { return nil }
        return CanvasResolution(width: width, height: height)
    }

    static func applying(width: Int, height: Int, to data: Data) throws -> Data {
        try validate(width: width, height: height)
        let root: Any
        do { root = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) }
        catch { throw ResolutionEditorError.invalidPropertyList }
        guard var dictionary = root as? [String: Any] else { throw ResolutionEditorError.invalidPropertyList }
        dictionary["canvas_width"] = NSNumber(value: width)
        dictionary["canvas_height"] = NSNumber(value: height)
        return try PropertyListSerialization.data(fromPropertyList: dictionary, format: .binary, options: 0)
    }
}

// MARK: - hotd0g same-device filesystem bridge

enum Hotd0gBridgeError: LocalizedError {
    case operationFailed(String)

    var errorDescription: String? {
        if case .operationFailed(let message) = self { return message }
        return nil
    }
}

enum Hotd0gBridge {
    static let targetFile = "/private/var/mobile/Library/Preferences/com.apple.iokit.IOMobileGraphicsFamily.plist"

    // The upstream exploit grants filesystem access on this device, not a paired remote device.
    // Serializing the calls prevents concurrent changes to the global XPC connection.
    private static let lock = NSLock()

    static func readDisplayConfiguration() async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try withSession {
                let result = hd_read(targetFile, 0, 8 * 1024 * 1024) ?? [:]
                guard result["ok"] as? Bool == true,
                      let data = result["data"] as? Data, !data.isEmpty else {
                    throw Hotd0gBridgeError.operationFailed(
                        "hotd0g read failed: errno=\(result["errnoValue"] ?? "?")."
                    )
                }
                return data
            }
        }.value
    }

    static func writeDisplayConfiguration(_ data: Data) async throws {
        try await Task.detached(priority: .userInitiated) {
            try withSession {
                let url = URL(fileURLWithPath: targetFile)
                // In-place write avoids an atomic rename, which needs a directory-write grant.
                // The caller saves the original before attempting this operation.
                let file = try FileHandle(forWritingTo: url)
                defer { try? file.close() }
                try file.seek(toOffset: 0)
                try file.write(contentsOf: data)
                try file.truncate(atOffset: UInt64(data.count))
                try file.synchronize()
            }
        }.value
    }

    private static func withSession<T>(_ operation: () throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }

        let connect = hd_connect() ?? [:]
        guard connect["ok"] as? Bool == true else {
            throw Hotd0gBridgeError.operationFailed(
                "hotd0g connection failed: \(connect["error"] ?? "no reply")."
            )
        }

        // LocalStorage's fid= route grants files beneath /private/var/mobile/Library.
        let grant = hd_fid_grant(targetFile) ?? [:]
        guard grant["ok"] as? Bool == true else {
            throw Hotd0gBridgeError.operationFailed(
                "hotd0g could not grant access to the resolution plist: " +
                "\(grant["detail"] ?? grant["error"] ?? grant["stage"] ?? "unknown error")"
            )
        }
        return try operation()
    }
}
