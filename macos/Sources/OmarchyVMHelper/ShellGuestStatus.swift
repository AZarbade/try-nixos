import Darwin
import Foundation

/// One report from a NixOS guest's `try-omarchy-guest-status` service on the
/// `dev.tryomarchy.guest` port. Protocol 1. The report is advisory: it only
/// decides what the launcher shows.
struct ShellGuestReport: Codable, Equatable {
    struct Kernel: Codable, Equatable {
        let running: String
        let installed: String?
    }

    let `protocol`: Int
    let nixos: String?
    let generation: Int?
    let kernel: Kernel?

    /// The newest guest protocol this app understands. A guest that reports a
    /// newer one still works; the app only reads the fields it knows.
    static let supportedProtocol = 1
    static let maximumLineBytes = 4096

    static func decode(_ data: Data) throws -> Self {
        guard data.count <= maximumLineBytes else { throw HelperError.io("guest status exceeds limit") }
        let value = try JSONDecoder().decode(Self.self, from: data)
        let texts = [value.nixos, value.kernel?.running, value.kernel?.installed].compactMap { $0 }
        guard value.protocol >= 1, value.protocol <= 1000,
              value.generation.map({ $0 > 0 }) ?? true,
              texts.allSatisfy({ $0.count <= 512 && !$0.contains(where: { $0.isNewline }) }) else {
            throw HelperError.io("invalid guest status")
        }
        return value
    }
}

/// The last report, kept beside the VM's disk so the launcher can show it
/// before the next boot.
struct ShellGuestStatusRecord: Codable {
    let receivedAt: Date
    let report: ShellGuestReport

    static func read(_ url: URL) -> Self? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber, size.intValue > 0, size.intValue <= 8192,
              let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(Self.self, from: data)
    }
}

/// `--bridge-guest-status PID SOCKET STATUS_FILE`: reads the guest's reports
/// for as long as QEMU runs and keeps the latest in STATUS_FILE.
enum ShellGuestStatusBridge {
    static func run(targetPID: pid_t, socketPath: String, statusPath: String) throws {
        guard let identity = KernelProcessIdentity.capture(processIdentifier: targetPID),
              identity.isQEMUSystemProcess else {
            throw HelperError.io("guest status target is not QEMU")
        }
        let statusURL = URL(fileURLWithPath: statusPath)
        var info = stat()
        let parent = statusURL.deletingLastPathComponent().path
        guard lstat(parent, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              info.st_uid == getuid(), info.st_mode & 0o022 == 0 else {
            throw HelperError.io("guest status directory is not private to this user")
        }
        let descriptor = try NativeBridgeSocket.connectSecure(path: socketPath, label: "guest status")
        defer { Darwin.close(descriptor) }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var lines = GuestLineBuffer(maximumLineBytes: ShellGuestReport.maximumLineBytes)
        var bytes = [UInt8](repeating: 0, count: 4096)
        while identity.isStillRunning {
            var poller = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            let ready = poll(&poller, 1, 1000)
            if ready < 0 && errno != EINTR { throw HelperError.io("guest status poll failed") }
            guard ready > 0 else { continue }
            let count = Darwin.read(descriptor, &bytes, bytes.count)
            if count == 0 { return }
            if count < 0 {
                if errno == EINTR || errno == EAGAIN { continue }
                return
            }
            for line in lines.consume(bytes.prefix(count)) {
                if let report = try? ShellGuestReport.decode(line),
                   let data = try? encoder.encode(ShellGuestStatusRecord(receivedAt: Date(), report: report)) {
                    try? data.write(to: statusURL, options: .atomic)
                }
            }
        }
    }
}

/// What the start menu says about a NixOS guest.
struct ShellGuestPresentation: Equatable {
    let lines: [String]

    var detail: String { lines.joined(separator: " · ") }

    static func make(record: ShellGuestStatusRecord?) -> Self {
        guard let report = record?.report else {
            return Self(lines: ["Versions appear after NixOS starts"])
        }
        let release = report.nixos.map { "NixOS \($0)" }
        let generation = report.generation.map { "Generation \($0)" }
        let kernel = report.kernel.map { kernel -> String in
            if let installed = kernel.installed, !installed.isEmpty, installed != kernel.running {
                return "Kernel \(kernel.running) → \(installed) next boot"
            }
            return "Kernel \(kernel.running)"
        }
        let lines = [release, generation, kernel].compactMap { $0 }
        return Self(lines: lines.isEmpty ? ["No version reported"] : lines)
    }
}
