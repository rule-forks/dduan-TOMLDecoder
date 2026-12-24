internal import TOML

struct TOMLNode: Sendable {
    enum Kind: Sendable {
        case table(TOML.Source.Table.Definition)
        case array
        case leaf(Result<TOML.Value, TOML.Parse.Error.Reason>, Range<Int>)
    }

    var kind: Kind
    let offset: Int
    var keys: [String] = []
    var children: [TOML.Key: Int] = [:]
    var elements: [Int] = []

    init(_ kind: Kind, offset: Int) {
        self.kind = kind
        self.offset = offset
    }
}
