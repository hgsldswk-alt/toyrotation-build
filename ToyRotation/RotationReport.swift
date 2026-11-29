import SwiftUI
import UniformTypeIdentifiers

struct RotationReport: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    private let contents: Data

    init(data: ToyData) {
        let headings = ["settings.rooms", "bin.label", "bin.note", "premium.export.start",
                        "premium.export.end", "premium.export.reaction"]
        let formatter = ISO8601DateFormatter()
        var rows = [headings.map { L.t($0) }]
        for bin in data.bins {
            let room = data.rooms.first(where: { $0.id == bin.roomID })?.name ?? ""
            let fields = [room, bin.displayName, bin.note]
            if bin.outings.isEmpty { rows.append(fields + ["", "", ""]) }
            for outing in bin.outings {
                rows.append(fields + [
                    formatter.string(from: outing.start),
                    outing.end.map { formatter.string(from: $0) } ?? "",
                    outing.reaction.map { L.t($0.key) } ?? ""
                ])
            }
        }
        let csv = rows.map { $0.map(Self.field).joined(separator: ",") }.joined(separator: "\r\n")
        contents = Data(("\u{FEFF}" + csv + "\r\n").utf8)
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }

    private static func field(_ value: String) -> String {
        let first = value.trimmingCharacters(in: .whitespacesAndNewlines).first
        let literal = first.map { "=+-@".contains($0) } == true ? "'" + value : value
        return "\"" + literal.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
