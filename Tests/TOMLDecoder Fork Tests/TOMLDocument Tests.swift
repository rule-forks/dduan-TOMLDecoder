import Foundation
import TOMLDecoder
import Testing

@Suite
struct `TOMLDocument Tests` {
    @Test
    func `a value at fault throws only when it is asked for`() throws {
        let table = try TOMLTable(source: "a = 1__0\nb = 2\nc = \"\\q\"\n")
        #expect(try table.integer(forKey: "b") == 2)
        #expect(table.contains(key: "a"))
        #expect(throws: TOMLError.self) { try table.integer(forKey: "a") }
        #expect(throws: TOMLError.self) { try table.string(forKey: "c") }
        #expect(throws: TOMLError.self) { try Dictionary(table) }
    }

    @Test(arguments: ["\u{FEFF}a = 1", "a = 7:32", "a = foo.", "a = 2020-01-01x", "a = 12:13:14..", "a = _1.2"])
    func `a value that is no one word refuses the document`(source: String) {
        #expect(throws: TOMLError.self) { try TOMLTable(source: source) }
    }

    @Test
    func `a dictionary holds each date and time as its own type and not as an optional`() throws {
        let dictionary = try Dictionary(
            TOMLTable(source: "a = 07:32\nb = 1979-05-27\nc = 1979-05-27 07:32:00\nd = 1979-05-27t07:32:00z\n")
        )
        let types = dictionary.mapValues { String(describing: type(of: $0)) }
        #expect(types == ["a": "LocalTime", "b": "LocalDate", "c": "LocalDateTime", "d": "OffsetDateTime"])
    }

    @Test(arguments: [
        ("1979-05-27T07:32:00Z", 0, OffsetDateTime.Features([.uppercaseT, .uppercaseZ])),
        ("1979-05-27t07:32:00z", 0, OffsetDateTime.Features([.lowercaseT, .lowercaseZ])),
        ("1979-05-27 07:32:00-07:30", -450, OffsetDateTime.Features()),
        ("1979-05-27T07:32:00+24:00", 1440, OffsetDateTime.Features.uppercaseT),
        ("1979-05-27T07:32:00-24:00", -1440, OffsetDateTime.Features.uppercaseT),
    ])
    func `a date-time keeps its offset and how the text writes it`(
        text: String,
        offset: Int16,
        features: OffsetDateTime.Features
    ) throws {
        let value = try TOMLTable(source: "a = \(text)").offsetDateTime(forKey: "a")
        #expect(value.offset == offset)
        #expect(value.features == features)
        #expect(value.description == text)
    }

    @Test
    func `a time without seconds may have a fraction, and a leap second is refused`() throws {
        let table = try TOMLTable(source: "a = 12:13.5\nb = 23:59:60\n")
        #expect(try table.localTime(forKey: "a") == LocalTime(hour: 12, minute: 13, second: 0, nanosecond: 500_000_000))
        #expect(throws: TOMLError.self) { try table.localTime(forKey: "b") }
    }

    @Test
    func `a decimal integer is also read as a float`() throws {
        let table = try TOMLTable(source: "a = 99999999999999999999\nb = -0\nc = 0x1F\n")
        #expect(try table.float(forKey: "a") == 1e20)
        #expect(try Dictionary(table)["a"] as? Double == 1e20)
        #expect(try table.float(forKey: "b").sign == .minus)
        #expect(throws: TOMLError.self) { try table.float(forKey: "c") }
    }

    @Test
    func `keys that a strategy makes the same define one table in parts`() throws {
        struct Document: Decodable, Equatable {
            struct Part: Decodable, Equatable {
                let one: [String: Int]?
                let two: [String: Int]?
            }
            let aB: Part
        }
        let decoder = TOMLDecoder(strategy: .init(key: .convertFromSnakeCase))
        let expected = Document(aB: .init(one: ["x": 1], two: ["y": 2]))
        #expect(try decoder.decode(Document.self, from: "[a_b.one]\nx = 1\n[aB.two]\ny = 2\n") == expected)
        for source in ["a_b = 1\naB = 2\n", "[a_b]\n[aB]\n", "a_b = {}\n[aB.one]\n"] {
            #expect(throws: DecodingError.self) { try decoder.decode(Document.self, from: source) }
        }
    }

    @Test
    func `arrays of tables join, and a table goes to the element above it`() throws {
        struct Element: Decodable, Equatable {
            let x: Int
            let c: [String: Int]?
        }
        let decoder = TOMLDecoder(strategy: .init(key: .convertFromSnakeCase))
        let joined = try decoder.decode([String: [Element]].self, from: "[[a_b]]\nx = 1\n[[aB]]\nx = 3\n")
        #expect(joined == ["aB": [Element(x: 1, c: nil), Element(x: 3, c: nil)]])
        let nested = try decoder.decode([String: [Element]].self, from: "[[a_b]]\nx = 1\n[aB.c]\ny = 2\n")
        #expect(nested == ["aB": [Element(x: 1, c: ["y": 2])]])
    }

    @Test
    func `two spellings of one key join when they alternate`() throws {
        struct Element: Decodable, Equatable {
            let x: Int
            let c: [String: Int]?
        }
        let decoder = TOMLDecoder(strategy: .init(key: .convertFromSnakeCase))
        let source = "[[a_b]]\nx = 1\n[aB.c]\ny = 2\n[[a_b]]\nx = 3\n[aB.c]\ny = 4\n"
        let expected = ["aB": [Element(x: 1, c: ["y": 2]), Element(x: 3, c: ["y": 4])]]
        #expect(try decoder.decode([String: [Element]].self, from: source) == expected)
    }

    @Test
    func `arrays and tables 2500 deep are read`() throws {
        let depth = 2500
        var array = try TOMLTable(source: "a = " + String(repeating: "[", count: depth) + "7" + String(repeating: "]", count: depth)).array(forKey: "a")
        for _ in 1..<depth { array = try array.array(atIndex: 0) }
        #expect(try array.integer(atIndex: 0) == 7)
        var table = try TOMLTable(source: String(repeating: "{ a = ", count: depth).dropFirst(2) + "7" + String(repeating: " }", count: depth - 1))
        for _ in 1..<depth { table = try table.table(forKey: "a") }
        #expect(try table.integer(forKey: "a") == 7)
    }

    @Test
    func `a quoted key keeps its name under a strategy`() throws {
        let decoder = TOMLDecoder(strategy: .init(key: .convertFromSnakeCase))
        #expect(try decoder.decode([String: Int].self, from: "\"a_b\" = 1\naB = 2\n") == ["a_b": 1, "aB": 2])
    }

    @Test
    func `an error names the line of the value`() throws {
        let table = try TOMLTable(source: "a = 1\n\nb = [\n  1,\n  \"x\"]\n")
        let error = #expect(throws: TOMLError.self) { try table.array(forKey: "b").integer(atIndex: 1) }
        #expect(error?.description.hasPrefix("(Line 5) ") == true)
    }
}
