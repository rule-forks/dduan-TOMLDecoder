internal import TOML

struct TOMLLeaf {
    let document: TOMLDocument
    let value: Result<TOML.Value, TOML.Parse.Error.Reason>
    let range: Range<Int>
}

extension TOMLLeaf {
    func bool(context: TOMLKey) throws(TOMLError) -> Bool {
        if case .success(.boolean(let value)) = value { return value }
        throw TOMLError(.invalidBool(context: context, lineNumber: lineNumber))
    }

    func string(context: TOMLKey) throws(TOMLError) -> String {
        if case .success(.string(let value)) = value { return value }
        guard case .failure = value, text.hasPrefix("\"") || text.hasPrefix("'") else {
            throw TOMLError(.typeMismatch(context: context, lineNumber: lineNumber, expected: "string"))
        }
        throw TOMLError(.invalidString(context: context, lineNumber: lineNumber, reason: reason))
    }

    func integer(context: TOMLKey) throws(TOMLError) -> Int64 {
        if case .success(.integer(let value)) = value { return value }
        throw TOMLError(.invalidInteger(context: context, lineNumber: lineNumber, reason: reason))
    }

    func float(context: TOMLKey) throws(TOMLError) -> Double {
        switch value {
        case .success(.float(let value)):
            return value

        case .success(.integer), .failure(.integerOverflow):
            let digits = text.filter { $0 != "_" }
            if !digits.contains(where: \.isLetter), let value = Double(digits) { return value }

        default:
            break
        }
        throw TOMLError(.invalidFloat(context: context, lineNumber: lineNumber, reason: reason))
    }

    func any(context: TOMLKey) throws(TOMLError) -> Any {
        switch value {
        case .success(.string(let value)): return value
        case .success(.integer(let value)): return value
        case .success(.float(let value)): return value
        case .success(.boolean(let value)): return value
        case .failure(.integerOverflow): return try float(context: context)
        case .failure where text.hasPrefix("\"") || text.hasPrefix("'"): return try string(context: context)

        case .success, .failure(.invalidDateTime):
            if let value = try dateTime(context: context).value { return value }
            throw TOMLError(.invalidValueInTable(context: context, lineNumber: lineNumber))

        case .failure: throw TOMLError(.invalidValueInTable(context: context, lineNumber: lineNumber))
        }
    }
}

extension TOMLLeaf {

    var text: String { document.text(range) }

    var lineNumber: Int { document.lineNumber(at: range.lowerBound) }

    private var reason: String {
        if case .failure(let reason) = value { reason.description } else { "the value has another type" }
    }
}
