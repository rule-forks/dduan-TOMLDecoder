internal import Byte
internal import Ordinal
internal import TOML
internal import Text

struct TOMLDocument: Equatable, Sendable {
    let source: String
    private let lines: Text.Line.Map
    private(set) var nodes: [TOMLNode] = []

    init(source: String, keyTransform: (@Sendable (String) -> String)?) throws(TOMLError) {
        self.source = source
        lines = Text.Line.Map(scanning: source.utf8.map(Byte.init(bitPattern:)))
        let table: TOML.Source.Table
        guard !source.utf8.starts(with: [0xEF, 0xBB, 0xBF]) else {
            throw TOMLError(.syntax(lineNumber: 1, message: "invalid or missing key"))
        }
        do throws(TOML.Parse.Error) {
            table = try TOML.Parse.source(source, limits: TOML.Limits(bytes: .max, depth: 512)).table
        } catch {
            throw TOMLError(error)
        }
        _ = try add(table, at: 0, keyTransform: keyTransform)
    }
}

extension TOMLDocument {
    private mutating func add(
        _ table: TOML.Source.Table,
        at offset: Int,
        keyTransform: (@Sendable (String) -> String)?
    ) throws(TOMLError) -> Int {
        let index = nodes.count
        nodes.append(TOMLNode(.table(table.definition), offset: offset))
        try add(table.entries, to: index, keyTransform: keyTransform)
        return index
    }

    private mutating func add(
        _ entries: [TOML.Source.Entry],
        to index: Int,
        keyTransform: (@Sendable (String) -> String)?
    ) throws(TOMLError) {
        for entry in entries {
            let offset = Int(bitPattern: entry.range.start)
            let key = key(of: entry, at: offset, keyTransform: keyTransform)
            if let held = nodes[index].children[TOML.Key(key)] {
                try join(entry.item, to: held, at: offset, keyTransform: keyTransform)
            } else {
                let child = try add(entry.item, keyTransform: keyTransform)
                nodes[index].keys.append(key)
                nodes[index].children[TOML.Key(key)] = child
            }
        }
    }

    private mutating func add(
        _ item: TOML.Source.Item,
        keyTransform: (@Sendable (String) -> String)?
    ) throws(TOMLError) -> Int {
        let range = Int(bitPattern: item.range.start)..<Int(bitPattern: item.range.end)
        switch item.content {
        case .table(let table):
            return try add(table, at: range.lowerBound, keyTransform: keyTransform)

        case .array(let items):
            let index = nodes.count
            nodes.append(TOMLNode(.array, offset: range.lowerBound))
            for item in items {
                let element = try add(item, keyTransform: keyTransform)
                nodes[index].elements.append(element)
            }
            return index

        case .scalar(let value):
            return add(.success(value), at: range)

        case .fault(let reason):
            guard isOneToken(text(range)) else {
                let lineNumber = lineNumber(at: range.lowerBound)
                throw TOMLError(.syntax(lineNumber: lineNumber, message: reason.description))
            }
            return add(.failure(reason), at: range)
        }
    }

    private mutating func add(
        _ value: Result<TOML.Value, TOML.Parse.Error.Reason>,
        at range: Range<Int>
    ) -> Int {
        let index = nodes.count
        nodes.append(TOMLNode(.leaf(value, range), offset: range.lowerBound))
        return index
    }

    private func key(
        of entry: TOML.Source.Entry,
        at offset: Int,
        keyTransform: (@Sendable (String) -> String)?
    ) -> String {
        let quotes = [UInt8(ascii: "\""), UInt8(ascii: "'")]
        guard let keyTransform, let first = source.utf8.dropFirst(offset).first, !quotes.contains(first) else {
            return entry.key.text
        }
        return keyTransform(entry.key.text)
    }

    private mutating func join(
        _ item: TOML.Source.Item,
        to index: Int,
        at offset: Int,
        keyTransform: (@Sendable (String) -> String)?
    ) throws(TOMLError) {
        switch (nodes[index].kind, item.content) {
        case (.table(let held), .table(let table)):
            guard held == .implied || table.definition == .implied || (held == .dotted && table.definition == .dotted),
                held != .inline, table.definition != .inline
            else { break }
            if held == .implied { nodes[index].kind = .table(table.definition) }
            return try add(table.entries, to: index, keyTransform: keyTransform)

        case (.array, .array(let items)) where isTables(index) && isTables(items):
            for item in items {
                let element = try add(item, keyTransform: keyTransform)
                nodes[index].elements.append(element)
            }
            return

        case (.array, .table(let table)) where isTables(index) && table.definition == .implied:
            guard let last = nodes[index].elements.last(where: { nodes[$0].offset < offset }) else { break }
            return try add(table.entries, to: last, keyTransform: keyTransform)

        default:
            break
        }
        throw TOMLError(.keyExists(lineNumber: lineNumber(at: offset)))
    }

    private func isOneToken(_ text: String) -> Bool {
        let word = /["'].*|[A-Za-z_][A-Za-z0-9_\-]*/.dotMatchesNewlines()
        let moment = /([0-9]{4}-[0-9]{2}-[0-9]{2}[Tt ])?[0-9]{2}:[0-9]{2}(:[0-9]{2})?(\.[0-9]*)?([Zz]|[+\-][0-9]{2}:[0-9]{2})?/
        let date = /[0-9]{4}-[0-9]{2}-[0-9]{2}([Tt][^:]*|(\.[0-9]*)?([Zz]|[+\-][0-9]{2}:[0-9]{2})?)/
        let number = /(?![0-9]{4}-[0-9]{2}-[0-9]{2})[^A-Za-z_:][^:]*/
        return text.wholeMatch(of: word) != nil || text.wholeMatch(of: moment) != nil
            || text.wholeMatch(of: date) != nil || text.wholeMatch(of: number) != nil
    }

    private func isTables(_ index: Int) -> Bool {
        nodes[index].elements.first.map { if case .table(.header) = nodes[$0].kind { true } else { false } } ?? false
    }

    private func isTables(_ items: [TOML.Source.Item]) -> Bool {
        guard case .table(let table)? = items.first?.content else { return false }
        return table.definition == .header
    }
}

extension TOMLDocument {

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.source == rhs.source && lhs.nodes.elementsEqual(rhs.nodes) { $0.keys == $1.keys }
    }

    func lineNumber(at offset: Int) -> Int {
        Int(lines.location(for: Text.Position(_unchecked: Ordinal(UInt(offset)))).line.underlying)
    }

    func text(_ range: Range<Int>) -> String {
        String(source.utf8.dropFirst(range.lowerBound).prefix(range.count)) ?? ""
    }
}

extension TOMLDocument {
    func container(at index: Int) -> _TOMLDecoder.Container? {
        switch nodes[index].kind {
        case .table: .keyed(TOMLTable(document: self, index: index))
        case .array: .unkeyed(TOMLArray(document: self, index: index))
        case .leaf: nil
        }
    }
}
