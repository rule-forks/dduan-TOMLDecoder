import Foundation
import Testing

@Suite
struct `Comparison Tests` {
    // Each of these adds with `[[…]]` to an array or a table that the document wrote inline. TOML 1.0 forbids it; the original accepts it.
    static let added: Set<Int> = [136, 400, 544, 768, 864, 896, 904, 952, 1408, 1720, 2048, 2112, 2848, 3272, 3400, 3848]

    @Test
    func `the original and the fork read 4000 documents alike, but for what is added to an inline value`() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let cases = try Comparison.cases(in: folder.deletingLastPathComponent().appendingPathComponent("TOMLDecoderTests"))
        try #require(cases.count > 600)
        let original = try String(contentsOf: folder.appendingPathComponent("Fixtures/original.txt"), encoding: .utf8).split(separator: "\n")
        #expect(original.count == 4000)
        let differing = original.indices.filter { number in
            String(Comparison.digest(Comparison.reading(of: Comparison.document(number, from: cases))), radix: 16) != original[number]
        }
        #expect(Set(differing) == Self.added)
    }
}
