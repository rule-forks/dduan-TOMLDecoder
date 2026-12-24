public struct TOMLArray: Equatable, Sendable {
    let document: TOMLDocument
    let index: Int
}

extension TOMLDocument {
    func any(at index: Int, context: TOMLKey) throws(TOMLError) -> Any {
        switch nodes[index].kind {
        case .array: try TOMLArray(document: self, index: index).array()
        case .table: try TOMLTable(document: self, index: index).dictionary()

        case .leaf(let value, let range):
            try TOMLLeaf(document: self, value: value, range: range).any(context: context)
        }
    }
}

extension TOMLArray: Codable {
    public init(from _: any Decoder) throws(TOMLError) {
        throw TOMLError(.notReallyCodable)
    }

    public func encode(to _: any Encoder) throws(TOMLError) {
        throw TOMLError(.notReallyCodable)
    }
}

extension [Any] {
    public init(_ tomlArray: TOMLArray) throws(TOMLError) {
        self = try tomlArray.array()
    }
}

extension TOMLArray {

    private var elements: [Int] { document.nodes[index].elements }

    public var count: Int {
        elements.count
    }

    private func element(atIndex index: Int) throws(TOMLError) -> Int {
        guard index < elements.count else {
            throw TOMLError(.arrayOutOfBound(index: index, bound: elements.count))
        }
        return elements[index]
    }

    private func mismatch(_ node: Int, atIndex index: Int, expected: String) -> TOMLError {
        let lineNumber = document.lineNumber(at: document.nodes[node].offset)
        return TOMLError(.typeMismatchInArray(lineNumber: lineNumber, index: index, expected: expected))
    }

    public func array(atIndex index: Int) throws(TOMLError) -> TOMLArray {
        let element = try element(atIndex: index)
        guard case .array = document.nodes[element].kind else {
            throw mismatch(element, atIndex: index, expected: "array")
        }
        return TOMLArray(document: document, index: element)
    }

    public func table(atIndex index: Int) throws(TOMLError) -> TOMLTable {
        let element = try element(atIndex: index)
        guard case .table = document.nodes[element].kind else {
            throw mismatch(element, atIndex: index, expected: "table")
        }
        return TOMLTable(document: document, index: element)
    }

    func container(atIndex index: Int) -> _TOMLDecoder.Container? {
        index < elements.count ? document.container(at: elements[index]) : nil
    }

    func leaf(atIndex index: Int, expected: String) throws(TOMLError) -> TOMLLeaf {
        let element = try element(atIndex: index)
        guard case .leaf(let value, let range) = document.nodes[element].kind else {
            throw mismatch(element, atIndex: index, expected: expected)
        }
        return TOMLLeaf(document: document, value: value, range: range)
    }

    public func string(atIndex index: Int) throws(TOMLError) -> String {
        try leaf(atIndex: index, expected: "string").string(context: .int(index))
    }

    public func bool(atIndex index: Int) throws(TOMLError) -> Bool {
        try leaf(atIndex: index, expected: "bool").bool(context: .int(index))
    }

    public func integer(atIndex index: Int) throws(TOMLError) -> Int64 {
        try leaf(atIndex: index, expected: "integer").integer(context: .int(index))
    }

    public func float(atIndex index: Int) throws(TOMLError) -> Double {
        try leaf(atIndex: index, expected: "float").float(context: .int(index))
    }

    public func offsetDateTime(atIndex index: Int) throws(TOMLError) -> OffsetDateTime {
        try leaf(atIndex: index, expected: "offset date-time").offsetDateTime(context: .int(index))
    }

    public func localDateTime(atIndex index: Int, exactMatch: Bool = true) throws(TOMLError) -> LocalDateTime {
        try leaf(atIndex: index, expected: "local datetime").localDateTime(context: .int(index), exactMatch: exactMatch)
    }

    public func localDate(atIndex index: Int, exactMatch: Bool = true) throws(TOMLError) -> LocalDate {
        try leaf(atIndex: index, expected: "local date").localDate(context: .int(index), exactMatch: exactMatch)
    }

    public func localTime(atIndex index: Int, exactMatch: Bool = true) throws(TOMLError) -> LocalTime {
        try leaf(atIndex: index, expected: "local time").localTime(context: .int(index), exactMatch: exactMatch)
    }

    func array() throws(TOMLError) -> [Any] {
        var result: [Any] = []
        result.reserveCapacity(elements.count)
        for (index, element) in elements.enumerated() {
            result.append(try document.any(at: element, context: .int(index)))
        }
        return result
    }
}
