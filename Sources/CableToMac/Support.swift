import AppKit
import SwiftUI
import MTPKit

enum AppInfo {
    static let name = "CableToMac"
    static let repository = "gonzaroman/ConnectAndroidMac"
    static let page = URL(string: "https://github.com/\(repository)")!
    static let bundleID = Bundle.main.bundleIdentifier ?? "com.gonzalo.cabletomac"
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
}

/// Texts are keyed by their English sentence; translations live in Resources/<language>.lproj.
func L(_ key: String, _ args: CVarArg...) -> String {
    let format = NSLocalizedString(key, comment: "")
    return args.isEmpty ? format : String(format: format, locale: .current, arguments: args)
}

extension UInt64 {
    var asSize: String { ByteCountFormatter.string(fromByteCount: Int64(clamping: self), countStyle: .file) }
}

extension Color {
    static let brand = Color(red: 0.08, green: 0.47, blue: 0.96)
}

enum Settings {
    @UserDefault("openOnConnect", true) static var openOnConnect: Bool
    @UserDefault("notify", true) static var notify: Bool
    @UserDefault("showInFinder", true) static var showInFinder: Bool
    @UserDefault("checkForUpdates", true) static var checkForUpdates: Bool
    @UserDefault("toldVersion", "") static var toldVersion: String
    @UserDefault("photoFolder", "") private static var photoFolderPath: String

    static var photoFolder: URL {
        get { photoFolderPath.isEmpty ? FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0] : URL(fileURLWithPath: photoFolderPath) }
        set { photoFolderPath = newValue.path }
    }
    /// As Finder shows it: "Imágenes", not "Pictures".
    static var photoFolderName: String { FileManager.default.displayName(atPath: photoFolder.path) }
}

@propertyWrapper struct UserDefault<T> {
    let key: String, fallback: T
    init(_ key: String, _ fallback: T) { self.key = key; self.fallback = fallback }
    var wrappedValue: T {
        get { UserDefaults.standard.object(forKey: key) as? T ?? fallback }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// Something on the phone, with the folder it is in. Handles change on every connection; the path does not.
struct PhoneItem: Identifiable, Hashable {
    enum Kind { case folder, image, video, audio, document }
    var object: MTPObject
    var folder: [String]

    var id: UInt32 { object.id }
    var name: String { object.name }
    var path: [String] { folder + [object.name] }
    var date: Date? { object.modified ?? object.created }
    var key: String { "\(path.joined(separator: "/"))|\(object.size)|\(Int(object.modified?.timeIntervalSince1970 ?? 0))" }

    static let images: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "webp", "gif", "dng", "avif", "bmp"]
    static let videos: Set<String> = ["mp4", "mov", "3gp", "mkv", "webm", "m4v", "avi"]
    static let audios: Set<String> = ["mp3", "m4a", "ogg", "opus", "flac", "wav", "aac", "amr"]

    var fileExtension: String { (name as NSString).pathExtension.lowercased() }
    var kind: Kind {
        if object.isFolder { return .folder }
        let e = fileExtension
        if Self.images.contains(e) { return .image }
        if Self.videos.contains(e) { return .video }
        if Self.audios.contains(e) { return .audio }
        return .document
    }
}

extension MTPError {
    var message: String {
        switch self {
        case .busy(let owner?): return L("%@ is using the phone. Close it and try again.", owner)
        case .busy(nil): return L("Another app is using the phone.")
        case .disconnected: return L("The phone was disconnected.")
        case .timeout: return L("The phone stopped answering. Unlock it or plug it in again.")
        case .response(MTPResponse.storeFull): return L("There is no space left on the phone.")
        case .response(MTPResponse.writeProtected), .response(MTPResponse.storeReadOnly), .response(MTPResponse.accessDenied):
            return L("Android doesn't allow changes here.")
        case .response(MTPResponse.invalidObjectHandle): return L("It is no longer on the phone.")
        case .sizeMismatch: return L("The copy was incomplete.")
        case .nameNotAllowed: return L("That name can't be used on the phone.")
        case .usb(let d), .badData(let d): return L("Problem talking to the phone (%@).", d)
        case .response(let c): return L("Problem talking to the phone (%@).", String(c, radix: 16))
        }
    }
}

func describe(_ error: Error) -> String { (error as? MTPError)?.message ?? error.localizedDescription }

/// "name (2).jpg" if the name is taken.
func freeName(_ name: String, isTaken: (String) -> Bool) -> String {
    guard isTaken(name) else { return name }
    let ns = name as NSString
    let ext = ns.pathExtension, base = ext.isEmpty ? name : ns.deletingPathExtension
    var n = 2
    while true {
        let candidate = "\(base) (\(n))" + (ext.isEmpty ? "" : ".\(ext)")
        if !isTaken(candidate) { return candidate }
        n += 1
    }
}

/// Names come from the phone: never let one leave the folder it is copied to.
func safeName(_ name: String) -> String {
    let clean = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_").replacingOccurrences(of: "\0", with: "")
    return clean.isEmpty || clean == "." || clean == ".." ? "_" : clean
}
