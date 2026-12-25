import Foundation
import TOMLDecoder

// The file builds against the original too, and Fixtures/original.txt holds what the original 0.4.5 gave: one digest for each document.
// Which fault of a refused document is named, and in which words, is left out: the README lists that difference.
enum Comparison {
    static let seed: UInt64 = 6192

    struct Random {
        var state: UInt64

        mutating func below(_ bound: Int) -> Int { Int(next() % UInt64(bound)) }

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    enum Tree: Decodable, CustomStringConvertible {
        case value(String)
        case array([Tree])
        case table([(String, Tree)])

        struct Key: CodingKey {
            let stringValue: String
            var intValue: Int? { nil }

            init(stringValue: String) { self.stringValue = stringValue }

            init?(intValue _: Int) { nil }
        }

        init(from decoder: any Decoder) throws {
            if let single = try? decoder.singleValueContainer() {
                var read: [String] = []
                if let value = try? single.decode(Bool.self) { read.append("bool \(value)") }
                if let value = try? single.decode(Int64.self) { read.append("int \(value)") }
                if let value = try? single.decode(UInt8.self) { read.append("byte \(value)") }
                if let value = try? single.decode(Double.self) { read.append("double \(value)") }
                if let value = try? single.decode(String.self) { read.append("string \(value.debugDescription)") }
                if let value = try? single.decode(OffsetDateTime.self) { read.append("offset \(value) \(value.offset) \(value.features.rawValue)") }
                if let value = try? single.decode(LocalDateTime.self) { read.append("moment \(value)") }
                if let value = try? single.decode(LocalDate.self) { read.append("date \(value)") }
                if let value = try? single.decode(LocalTime.self) { read.append("time \(value)") }
                if let value = try? single.decode(Date.self) { read.append("instant \(value.timeIntervalSince1970)") }
                self = .value(read.joined(separator: ", "))
            } else if let keyed = try? decoder.container(keyedBy: Key.self) {
                self = .table(
                    try keyed.allKeys.sorted { $0.stringValue < $1.stringValue }.map { ($0.stringValue, try keyed.decode(Tree.self, forKey: $0)) }
                )
            } else {
                var unkeyed = try decoder.unkeyedContainer()
                var elements: [Tree] = []
                while !unkeyed.isAtEnd { elements.append(try unkeyed.decode(Tree.self)) }
                self = .array(elements)
            }
        }

        var description: String {
            switch self {
            case .value(let text): text
            case .array(let elements): "[" + elements.map(\.description).joined(separator: "; ") + "]"
            case .table(let entries): "{" + entries.map { "\($0.debugDescription): \($1)" }.joined(separator: "; ") + "}"
            }
        }
    }
}

extension Comparison {
    static func cases(in directory: URL) throws -> [[UInt8]] {
        let directory = directory.resolvingSymlinksInPath()
        let names = try FileManager.default.subpathsOfDirectory(atPath: directory.path).filter { $0.hasSuffix(".toml") }.sorted()
        return try names.map { [UInt8](try Data(contentsOf: directory.appendingPathComponent($0))) }.filter { $0.count < 2_000 }
    }

    static func document(_ number: Int, from cases: [[UInt8]]) -> [UInt8] {
        var random = Random(state: seed &+ UInt64(number) &* 0x1_0000_0001)
        switch number % 8 {
        case 0: return spellings(&random)
        case 1: return nesting(&random)
        default: return changed(cases, &random)
        }
    }

    private static func changed(_ cases: [[UInt8]], _ random: inout Random) -> [UInt8] {
        let alphabet = Array("\"'[]{}=.,#\n\r\t \\_-+:TZtz0123456789abefinuxoU\u{7F}\u{0}\u{E9}".utf8)
        var bytes = cases[random.below(cases.count)]
        if random.below(4) == 0 { bytes += [0x0A] + cases[random.below(cases.count)] }
        for _ in 0..<random.below(4) {
            let place = random.below(bytes.count + 1)
            let end = min(bytes.count, place + random.below(4) + 1)
            switch random.below(4) {
            case 0: bytes.removeSubrange(place..<end)
            case 1: bytes.insert(contentsOf: bytes[place..<end], at: place)
            case 2 where place < bytes.count: bytes[place] = alphabet[random.below(alphabet.count)]
            default: bytes.insert(alphabet[random.below(alphabet.count)], at: place)
            }
        }
        return bytes
    }

    private static func spellings(_ random: inout Random) -> [UInt8] {
        let words = ["a_b", "aB", "\"a_b\"", "a_b.c", "aB.c", "aB.c_d", "a_b.cD", "x"]
        let lines = (0..<(random.below(7) + 2)).map { line -> String in
            let word = words[random.below(words.count)]
            switch random.below(7) {
            case 0, 1: return "[[\(word)]]"
            case 2, 3: return "[\(word)]"
            case 4: return "\(word) = {y_z = \(line)}"
            case 5: return "\(word) = [{yZ = \(line)}]"
            default: return "\(word) = \(line)"
            }
        }
        return Array(lines.joined(separator: "\n").utf8)
    }

    private static func nesting(_ random: inout Random) -> [UInt8] {
        let depth = random.below(600) + 1
        let missing = random.below(4) == 0 ? 1 : 0
        if random.below(2) == 0 {
            return Array(("a = " + String(repeating: "[", count: depth) + "1" + String(repeating: "]", count: depth - missing)).utf8)
        }
        return Array(("a = " + String(repeating: "{b = ", count: depth) + "1" + String(repeating: "}", count: depth - missing)).utf8)
    }
}

extension Comparison {
    // Decoding calls itself for each level. The thread of a test has 512 KB of stack on macOS, too little for 600 levels in a debug build.
    static func digests(of numbers: Range<Int>, from cases: [[UInt8]]) async -> [String] {
        await withCheckedContinuation { continuation in
            let thread = Thread {
                continuation.resume(returning: numbers.map { String(digest(reading(of: document($0, from: cases))), radix: 16) })
            }
            thread.stackSize = 64 << 20
            thread.start()
        }
    }

    static func reading(of bytes: [UInt8]) -> [String] {
        var read: [String] = []
        switch Result(catching: { try TOMLTable(source: bytes) }) {
        case .failure: read.append("refused")

        case .success(let table):
            read.append("keys \(table.keys)")
            for key in table.keys { read += accessors(of: key, in: table) }
            read.append(outcome { describe(try Dictionary(table) as [String: Any]) })
        }
        let text = String(validating: bytes, as: UTF8.self) ?? ""
        for isLenient in [true, false] {
            for key in [TOMLDecoder.KeyStrategy.useOriginalKeys, .convertFromSnakeCase] {
                let decoder = TOMLDecoder(isLenient: isLenient, strategy: .init(key: key))
                read.append(outcome { try decoder.decode(Tree.self, from: text).description })
            }
        }
        return read
    }

    private static func accessors(of key: String, in table: TOMLTable) -> [String] {
        [
            outcome { "\(try table.bool(forKey: key))" }, outcome { "\(try table.integer(forKey: key))" }, outcome { "\(try table.float(forKey: key))" },
            outcome { try table.string(forKey: key).debugDescription }, outcome { "\(try table.offsetDateTime(forKey: key))" },
            outcome { "\(try table.localDateTime(forKey: key))" }, outcome { "\(try table.localDateTime(forKey: key, exactMatch: false))" },
            outcome { "\(try table.localDate(forKey: key))" }, outcome { "\(try table.localDate(forKey: key, exactMatch: false))" },
            outcome { "\(try table.localTime(forKey: key))" }, outcome { "\(try table.localTime(forKey: key, exactMatch: false))" },
            outcome { "\(try table.array(forKey: key).count)" }, outcome { "\(try table.table(forKey: key).keys)" },
        ]
    }

    private static func outcome(_ body: () throws -> String) -> String {
        switch Result(catching: body) {
        case .success(let text): text
        case .failure: "error"
        }
    }

    private static func describe(_ value: Any) -> String {
        switch value {
        case let table as [String: Any]:
            "{" + table.sorted { $0.key < $1.key }.map { "\($0.key.debugDescription): \(describe($0.value))" }.joined(separator: "; ") + "}"
        case let array as [Any]: "[" + array.map(describe).joined(separator: "; ") + "]"
        default: "\(type(of: value)) \(value)"
        }
    }

    static func digest(_ lines: [String]) -> UInt64 {
        var digest: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in lines.joined(separator: "\n").utf8 { digest = (digest ^ UInt64(byte)) &* 0x100_0000_01B3 }
        return digest
    }
}
