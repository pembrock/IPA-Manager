import Foundation
import Security

struct StoreApp: Identifiable, Codable, Hashable {
    var id: String; var name: String; var kind = ""; var purchaseDate = ""; var bundleID = ""; var version = ""
    var purchaseSortKey: String {
        let pieces = purchaseDate.split(separator: ".")
        if pieces.count == 3 { return "\(pieces[2])-\(pieces[1])-\(pieces[0])" }
        return purchaseDate
    }
    static func parse(_ data: String) -> [StoreApp]? {
        for line in data.components(separatedBy: .newlines).reversed() {
            let candidate: String
            if let r = line.range(of: "apps=") { candidate = String(line[r.upperBound...]) }
            else { candidate = line }
            guard let bytes = candidate.data(using: .utf8), let json = try? JSONSerialization.jsonObject(with: bytes) else { continue }
            let list = (json as? [String: Any])?["apps"] as? [[String: Any]] ?? json as? [[String: Any]]
            if let list { return list.compactMap { row in
                guard let raw = row["id"] ?? row["ID"] else { return nil }
                return StoreApp(id: "\(raw)", name: row["name"] as? String ?? row["Name"] as? String ?? "\(raw)", kind: row["kind"] as? String ?? "", purchaseDate: row["purchaseDate"] as? String ?? "", bundleID: row["bundleID"] as? String ?? "", version: row["version"] as? String ?? "")
            } }
        }
        return nil
    }
    static func list(_ text: String) -> [StoreApp] {
        let re = try! NSRegularExpression(pattern: "^(.*):\\s*(\\d+)(.*)$")
        return text.components(separatedBy: .newlines).compactMap { line in
            let ns = line as NSString
            guard let m = re.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return nil }
            return StoreApp(id: ns.substring(with: m.range(at: 2)), name: ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces))
        }
    }
}
struct IPA: Identifiable, Codable, Hashable {
    var id: String { path }; var path: String; var name: String; var bundleID: String; var version: String; var minimumOS: String; var size: Int64
}
struct Device: Identifiable, Hashable { var id: String; var name: String; var os: String; var network: Bool }
struct AppList: Identifiable, Codable { var id = UUID(); var name: String; var text: String }
struct Preferences: Codable, Equatable {
    var english = false; var installer = false; var allowOriginalRelogin = false; var wifi = false; var allowPurchase = false
    var downloadPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads/IPA Manager").path
    var firstRun = true
}
struct SavedState: Codable {
    var settings = Preferences(); var lists: [AppList] = []; var library: [IPA] = []
    var histories: [String: [StoreApp]] = [:]; var refreshed: [String: Date] = [:]; var ledger: [String: Set<String>] = [:]
    var accounts: [String] = []; var current = ""
}
enum Vault {
    static let service = "ru.pembrock.IPAManager.sessions"
    static func set(_ account: String, data: Data) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
        var item = query; item[kSecValueData as String] = data; item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        let status = SecItemAdd(item as CFDictionary, nil)
        if status != errSecSuccess { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
    static func get(_ account: String) -> Data? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecReturnData as String: true]
        var result: CFTypeRef?; guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }; return result as? Data
    }
    static func delete(_ account: String) { SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account] as CFDictionary) }
}
enum AppAppearance: String, Codable, CaseIterable {
    case system, light, dark
    static func restored(_ value: String?) -> Self { Self(rawValue: value ?? "") ?? .system }
}

enum DeviceTools {
    static let names = ["idevice_id", "ideviceinfo", "ideviceinstaller"]
    static var architecture: String {
        #if arch(arm64)
        return "macOS_arm64"
        #else
        return "macOS_amd64"
        #endif
    }
    static func resolve(_ name: String, resources: URL?, externalDirectory: String? = nil) -> URL? {
        guard names.contains(name) else { return nil }
        let candidate: URL?
        if let externalDirectory, !externalDirectory.isEmpty {
            candidate = URL(fileURLWithPath: externalDirectory).appendingPathComponent(name)
        } else {
            candidate = resources?.appendingPathComponent("MainApp/" + architecture + "/" + name)
        }
        guard let candidate, FileManager.default.isExecutableFile(atPath: candidate.path) else { return nil }
        if externalDirectory == nil || externalDirectory == "" {
            guard isMachO(candidate) else { return nil }
        }
        return candidate
    }
    static func isMachO(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let magic = (try? handle.read(upToCount: 4)) ?? Data()
        return [Data([0xcf, 0xfa, 0xed, 0xfe]), Data([0xca, 0xfe, 0xba, 0xbe])].contains(magic)
    }
    static func validateLibraries(nextTo executable: URL) throws {
        for name in ["libimobiledevice-1.0.6.dylib", "libplist-2.0.12.dylib"] {
            guard isMachO(executable.deletingLastPathComponent().appendingPathComponent(name)) else {
                throw IPAInspector.failure("Встроенная библиотека \(name) отсутствует или повреждена. Загрузите IPA Manager заново. / Bundled library \(name) is missing or damaged. Download IPA Manager again.")
            }
        }
    }
    static var externalDirectory: String? { ProcessInfo.processInfo.environment["IPA_MANAGER_DEVICE_TOOLS_DIR"] }
    static func required(_ name: String) throws -> URL {
        guard let url = tool(name) else {
            throw IPAInspector.failure("Встроенный компонент \(name) отсутствует или повреждён. Загрузите IPA Manager заново. / Bundled component \(name) is missing or damaged. Download IPA Manager again.")
        }
        if externalDirectory == nil || externalDirectory == "" { try validateLibraries(nextTo: url) }
        return url
    }
}
func tool(_ name: String) -> URL? {
    DeviceTools.resolve(name, resources: Bundle.main.resourceURL, externalDirectory: DeviceTools.externalDirectory)
}

// Keep a valid choice across refreshes, including removal of the selected device.
extension Device {
    static func selectedID(_ current: String, in devices: [Device]) -> String {
        devices.contains(where: { $0.id == current }) ? current : devices.first?.id ?? ""
    }
}
