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
        guard !source.utf8.starts(with: [0xEF, 0xBB, 0xBF]) else {
            throw TOMLError(.syntax(lineNumber: 1, message: "invalid or missing key"))
        }
        switch Self.table(source, keyTransform: keyTransform) {
        case .success(let table): try add(table)

        case .failure(let error):
            if case .success(let earlier) = Self.table(Self.lines(of: source, before: error), keyTransform: keyTransform) { try add(earlier) }
            throw TOMLError(error)
        }
    }
}

extension TOMLDocument {
    private static func table(_ source: String, keyTransform: (@Sendable (String) -> String)?) -> Result<TOML.Source.Table, TOML.Parse.Error> {
        do throws(TOML.Parse.Error) {
            let read = try TOML.Parse.source(source, limits: TOML.Limits(bytes: .max)) { key, isQuoted in
                guard let keyTransform, !isQuoted else { return key }
                return TOML.Key(keyTransform(key.text))
            }
            return .success(read.table)
        } catch {
            return .failure(error)
        }
    }

    private static func lines(of source: String, before error: TOML.Parse.Error) -> String {
        let line = Int(error.location.line.underlying)
        let whole = source.utf8.split(separator: UInt8(ascii: "\n"), maxSplits: line - 1, omittingEmptySubsequences: false).dropLast()
        return whole.last.map { String(source[..<$0.endIndex]) } ?? ""
    }

    private struct Pending {
        let item: TOML.Source.Item
        let parent: Int
        let key: TOML.Key?
    }

    private mutating func add(_ table: TOML.Source.Table) throws(TOMLError) {
        nodes.append(TOMLNode(.table(table.definition), offset: 0))
        var pending: [Pending] = []
        for entry in table.entries.reversed() { pending.append(Pending(item: entry.item, parent: 0, key: entry.key)) }
        while let next = pending.popLast() {
            let index = nodes.count
            if let key = next.key {
                nodes[next.parent].keys.append(key.text)
                nodes[next.parent].children[key] = index
            } else {
                nodes[next.parent].elements.append(index)
            }
            let range = Int(bitPattern: next.item.range.start)..<Int(bitPattern: next.item.range.end)
            nodes.append(TOMLNode(try kind(of: next.item, at: range), offset: range.lowerBound))
            switch next.item.content {
            case .table(let table):
                for entry in table.entries.reversed() { pending.append(Pending(item: entry.item, parent: index, key: entry.key)) }

            case .array(let items):
                for item in items.reversed() { pending.append(Pending(item: item, parent: index, key: nil)) }

            case .scalar, .fault: break
            }
        }
    }

    private func kind(of item: TOML.Source.Item, at range: Range<Int>) throws(TOMLError) -> TOMLNode.Kind {
        switch item.content {
        case .table(let table): return .table(table.definition)
        case .array: return .array
        case .scalar(let value): return .leaf(.success(value), range)

        case .fault(let reason):
            guard isOneToken(text(range)) else {
                throw TOMLError(.syntax(lineNumber: lineNumber(at: range.lowerBound), message: reason.description))
            }
            return .leaf(.failure(reason), range)
        }
    }

    private func isOneToken(_ text: String) -> Bool {
        let word = /["'].*|[A-Za-z_][A-Za-z0-9_\-]*/.dotMatchesNewlines()
        let moment = /([0-9]{4}-[0-9]{2}-[0-9]{2}[Tt ])?[0-9]{2}:[0-9]{2}(:[0-9]{2})?(\.[0-9]*)?([Zz]|[+\-][0-9]{2}:[0-9]{2})?/
        let date = /[0-9]{4}-[0-9]{2}-[0-9]{2}([Tt][^:]*|(\.[0-9]*)?([Zz]|[+\-][0-9]{2}:[0-9]{2})?)/
        let number = /(?![0-9]{4}-[0-9]{2}-[0-9]{2})[^A-Za-z_:][^:]*/
        return text.wholeMatch(of: word) != nil || text.wholeMatch(of: moment) != nil
            || text.wholeMatch(of: date) != nil || text.wholeMatch(of: number) != nil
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
