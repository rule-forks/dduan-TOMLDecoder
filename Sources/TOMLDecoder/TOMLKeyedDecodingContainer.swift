#if canImport(Foundation)
    import Foundation
#endif
struct TOMLKeyedDecodingContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
    private let decoder: _TOMLDecoder
    private let table: TOMLTable

    init(referencing decoder: _TOMLDecoder, wrapping table: TOMLTable) {
        self.decoder = decoder
        self.table = table
    }
}

extension TOMLKeyedDecodingContainer {

    var codingPath: [any CodingKey] {
        decoder.codingPath
    }

    var allKeys: [Key] {
        table.keys.compactMap { Key(stringValue: $0) }
    }

    func contains(_ key: Key) -> Bool {
        table.contains(key: key.stringValue)
    }

    func decodeNil(forKey _: Key) throws -> Bool {
        false
    }

    func decode(_: TOMLArray.Type, forKey key: Key) throws -> TOMLArray {
        do throws(TOMLError) {
            return try table.array(forKey: key.stringValue)
        } catch {
            throw DecodingError.keyNotFound(key, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
        }
    }

    func decode(_: TOMLTable.Type, forKey key: Key) throws -> TOMLTable {
        do throws(TOMLError) {
            return try table.table(forKey: key.stringValue)
        } catch {
            throw DecodingError.keyNotFound(key, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
        }
    }

    func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
        if type == TOMLArray.self, let array = try decode(TOMLArray.self, forKey: key) as? T { return array }
        if type == TOMLTable.self, let table = try decode(TOMLTable.self, forKey: key) as? T { return table }

        if let container = table.container(forKey: key.stringValue) {
            return try T(from: decoder.nested(container, at: key))
        }

        do throws(TOMLError) {
            decoder.leaf = try table.leaf(forKey: key.stringValue, expected: String(describing: T.self))
        } catch {
            throw DecodingError.keyNotFound(
                key,
                DecodingError.Context(codingPath: codingPath, debugDescription: "No value associated with key \(key).")
            )
        }
        decoder.codingPath.append(TOMLKey(stringValue: key.stringValue))
        defer { decoder.codingPath.removeLast() }
        return try decoder.date(type) ?? T(from: decoder)
    }

    func nestedContainer<NestedKey: CodingKey>(keyedBy _: NestedKey.Type, forKey key: Key) throws -> KeyedDecodingContainer<NestedKey> {
        do throws(TOMLError) {
            let nestedTable = try table.table(forKey: key.stringValue)
            let nestedDecoder = decoder.nested(.keyed(nestedTable), at: key)

            let container = TOMLKeyedDecodingContainer<NestedKey>(referencing: nestedDecoder, wrapping: nestedTable)
            return KeyedDecodingContainer(container)
        } catch {
            throw DecodingError.keyNotFound(key, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
        }
    }

    func nestedUnkeyedContainer(forKey key: Key) throws -> any UnkeyedDecodingContainer {
        do throws(TOMLError) {
            let nestedArray = try table.array(forKey: key.stringValue)
            let nestedDecoder = decoder.nested(.unkeyed(nestedArray), at: key)

            return TOMLUnkeyedDecodingContainer(referencing: nestedDecoder, wrapping: nestedArray)
        } catch {
            throw DecodingError.keyNotFound(key, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
        }
    }

    func _superDecoder(forKey key: some CodingKey) -> any Decoder {
        decoder.nested(.keyed(table), at: key)
    }

    func superDecoder() throws -> any Decoder {
        _superDecoder(forKey: TOMLKey.super)
    }

    func superDecoder(forKey key: Key) throws -> any Decoder {
        _superDecoder(forKey: key)
    }
}
