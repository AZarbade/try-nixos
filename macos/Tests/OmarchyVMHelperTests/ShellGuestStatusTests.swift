import Foundation
import Testing
@testable import OmarchyVMHelper

@Suite("NixOS guest status")
struct ShellGuestStatusTests {
    @Test("a protocol 1 report decodes")
    func decodesReport() throws {
        let line = #"{"generation":42,"kernel":{"installed":"6.12.1","running":"6.12.1"},"nixos":"26.11","protocol":1}"#
        let report = try ShellGuestReport.decode(Data(line.utf8))
        #expect(report.nixos == "26.11")
        #expect(report.generation == 42)
        #expect(report.kernel?.running == "6.12.1")
        #expect(report.kernel?.installed == "6.12.1")
    }

    @Test("a newer guest protocol with unknown fields still decodes")
    func toleratesNewerGuests() throws {
        let line = #"{"protocol":2,"nixos":"26.11","future":{"anything":true}}"#
        #expect(try ShellGuestReport.decode(Data(line.utf8)).protocol == 2)
    }

    @Test("oversized, malformed and multi-line values are refused")
    func refusesBadReports() {
        #expect(throws: (any Error).self) { try ShellGuestReport.decode(Data(repeating: 32, count: 5000)) }
        #expect(throws: (any Error).self) { try ShellGuestReport.decode(Data("{".utf8)) }
        #expect(throws: (any Error).self) { try ShellGuestReport.decode(Data(#"{"protocol":0}"#.utf8)) }
        #expect(throws: (any Error).self) {
            try ShellGuestReport.decode(Data(#"{"protocol":1,"nixos":"a\nb"}"#.utf8))
        }
        #expect(throws: (any Error).self) {
            try ShellGuestReport.decode(Data(#"{"protocol":1,"generation":0}"#.utf8))
        }
    }

    @Test("the status record round-trips")
    func recordRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("guest-status.json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let report = try ShellGuestReport.decode(Data(#"{"protocol":1,"nixos":"26.11","generation":7}"#.utf8))
        try encoder.encode(ShellGuestStatusRecord(receivedAt: Date(), report: report)).write(to: url)
        #expect(ShellGuestStatusRecord.read(url)?.report == report)
    }
}

@Suite("NixOS start menu row")
struct ShellGuestPresentationTests {
    private func record(_ json: String) throws -> ShellGuestStatusRecord {
        ShellGuestStatusRecord(receivedAt: Date(), report: try ShellGuestReport.decode(Data(json.utf8)))
    }

    @Test("a report shows the release, generation and kernel")
    func presentsReport() throws {
        let value = ShellGuestPresentation.make(record: try record(
            #"{"protocol":1,"nixos":"26.11","generation":42,"kernel":{"running":"6.12.1","installed":"6.12.1"}}"#
        ))
        #expect(value.lines == ["NixOS 26.11", "Generation 42", "Kernel 6.12.1"])
    }

    @Test("an installed kernel waiting for the next boot is named")
    func presentsPendingKernel() throws {
        let value = ShellGuestPresentation.make(record: try record(
            #"{"protocol":1,"nixos":"26.11","generation":42,"kernel":{"running":"6.12.1","installed":"6.13.0"}}"#
        ))
        #expect(value.lines.last == "Kernel 6.12.1 → 6.13.0 next boot")
    }

    @Test("a missing report or empty report has neutral text")
    func missing() throws {
        #expect(ShellGuestPresentation.make(record: nil).lines == ["Versions appear after NixOS starts"])
        #expect(ShellGuestPresentation.make(record: try record(#"{"protocol":1}"#)).lines == ["No version reported"])
    }
}
