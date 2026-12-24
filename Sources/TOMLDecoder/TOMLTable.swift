internal import TOML

extension TOMLTable {
    init(source: String, keyTransform: (@Sendable (String) -> String)?) throws(TOMLError) {
        document = try TOMLDocument(source: source, keyTransform: keyTransform)
        index = 0
    }

    public init(source: String) throws(TOMLError) {
        try self.init(source: source, keyTransform: nil)
    }

    public init(source: some Swift.Collection<Unicode.UTF8.CodeUnit>) throws(TOMLError) {
        guard let source = String(validating: source, as: UTF8.self) else { throw TOMLError(.invalidUTF8) }
        try self.init(source: source)
    }
}

public struct TOMLTable: Sendable, Equatable {
    let document: TOMLDocument
    let index: Int
}

extension TOMLTable: Codable {
    public init(from _: any Decoder) throws {
        throw TOMLError(.notReallyCodable)
    }

    public func encode(to _: any Encoder) throws {
        throw TOMLError(.notReallyCodable)
    }
}

extension [String: Any] {
    public init(_ tomlTable: TOMLTable) throws(TOMLError) {
        self = try tomlTable.dictionary()
    }
}

extension TOMLTable {

    private var node: TOMLNode { document.nodes[index] }

    private func child(_ key: String) -> Int? { node.children[TOML.Key(key)] }

    public var keys: [String] {
        var plain: [String] = []
        var arrays: [String] = []
        var tables: [String] = []
        for key in node.keys {
            switch child(key).map({ document.nodes[$0].kind }) {
            case .array: arrays.append(key)
            case .table: tables.append(key)
            default: plain.append(key)
            }
        }
        return plain + arrays + tables
    }

    public func contains(key: String) -> Bool {
        child(key) != nil
    }

    public func array(forKey key: String) throws(TOMLError) -> TOMLArray {
        if let child = child(key), case .array = document.nodes[child].kind {
            return TOMLArray(document: document, index: child)
        }
        throw TOMLError(.keyNotFoundInTable(key: key, expected: "array"))
    }

    public func table(forKey key: String) throws(TOMLError) -> TOMLTable {
        if let child = child(key), case .table = document.nodes[child].kind {
            return TOMLTable(document: document, index: child)
        }
        throw TOMLError(.keyNotFoundInTable(key: key, expected: "table"))
    }

    func container(forKey key: String) -> _TOMLDecoder.Container? {
        child(key).flatMap(document.container(at:))
    }

    func leaf(forKey key: String, expected: String) throws(TOMLError) -> TOMLLeaf {
        guard let child = child(key), case .leaf(let value, let range) = document.nodes[child].kind else {
            throw TOMLError(.keyNotFoundInTable(key: key, expected: expected))
        }
        return TOMLLeaf(document: document, value: value, range: range)
    }

    public func string(forKey key: String) throws(TOMLError) -> String {
        try leaf(forKey: key, expected: "string").string(context: .string(key))
    }

    public func bool(forKey key: String) throws(TOMLError) -> Bool {
        try leaf(forKey: key, expected: "bool").bool(context: .string(key))
    }

    public func integer(forKey key: String) throws(TOMLError) -> Int64 {
        try leaf(forKey: key, expected: "integer").integer(context: .string(key))
    }

    public func float(forKey key: String) throws(TOMLError) -> Double {
        try leaf(forKey: key, expected: "float").float(context: .string(key))
    }

    public func offsetDateTime(forKey key: String) throws(TOMLError) -> OffsetDateTime {
        try leaf(forKey: key, expected: "offset date-time").offsetDateTime(context: .string(key))
    }

    public func localDateTime(forKey key: String, exactMatch: Bool = true) throws(TOMLError) -> LocalDateTime {
        try leaf(forKey: key, expected: "local date-time").localDateTime(context: .string(key), exactMatch: exactMatch)
    }

    public func localDate(forKey key: String, exactMatch: Bool = true) throws(TOMLError) -> LocalDate {
        try leaf(forKey: key, expected: "local date").localDate(context: .string(key), exactMatch: exactMatch)
    }

    public func localTime(forKey key: String, exactMatch: Bool = true) throws(TOMLError) -> LocalTime {
        try leaf(forKey: key, expected: "local time").localTime(context: .string(key), exactMatch: exactMatch)
    }

    func dictionary() throws(TOMLError) -> [String: Any] {
        var result: [String: Any] = [:]
        for key in node.keys {
            guard let child = child(key) else { continue }
            result[key] = try document.any(at: child, context: .string(key))
        }
        return result
    }
}
