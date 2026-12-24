#if canImport(Foundation)
    import Foundation
#endif

struct TOMLUnkeyedDecodingContainer: UnkeyedDecodingContainer {
    private let decoder: _TOMLDecoder
    private let array: TOMLArray

    private(set) var currentIndex: Int

    init(referencing decoder: _TOMLDecoder, wrapping array: TOMLArray) {
        self.decoder = decoder
        self.array = array
        currentIndex = 0
    }
}

extension TOMLUnkeyedDecodingContainer {

    var codingPath: [any CodingKey] {
        decoder.codingPath
    }

    var count: Int? {
        array.count
    }

    var isAtEnd: Bool {
        currentIndex >= array.count
    }

    mutating func decodeNil() throws -> Bool {
        false
    }

    mutating func decode(_ type: TOMLArray.Type) throws -> TOMLArray {
        guard !isAtEnd else {
            throw DecodingError.valueNotFound(type, DecodingError.Context(codingPath: codingPath + [TOMLKey(intValue: currentIndex)], debugDescription: "Unkeyed container is at end."))
        }
        do throws(TOMLError) {
            let decoded = try array.array(atIndex: currentIndex)
            currentIndex += 1
            return decoded
        } catch {
            throw DecodingError.valueNotFound(type, DecodingError.Context(codingPath: codingPath + [TOMLKey(intValue: currentIndex)], debugDescription: "\(error)", underlyingError: error))
        }
    }

    mutating func decode(_ type: TOMLTable.Type) throws -> TOMLTable {
        guard !isAtEnd else {
            throw DecodingError.valueNotFound(type, DecodingError.Context(codingPath: codingPath + [TOMLKey(intValue: currentIndex)], debugDescription: "Unkeyed container is at end."))
        }
        do throws(TOMLError) {
            let decoded = try array.table(atIndex: currentIndex)
            currentIndex += 1
            return decoded
        } catch {
            throw DecodingError.valueNotFound(type, DecodingError.Context(codingPath: codingPath + [TOMLKey(intValue: currentIndex)], debugDescription: "\(error)", underlyingError: error))
        }
    }

    mutating func decode<T: Decodable>(_ type: T.Type) throws -> T {
        if type == TOMLArray.self, let array = try decode(TOMLArray.self) as? T { return array }
        if type == TOMLTable.self, let table = try decode(TOMLTable.self) as? T { return table }

        let key = TOMLKey(intValue: currentIndex)
        defer { currentIndex += 1 }
        if let container = array.container(atIndex: currentIndex) {
            return try T(from: decoder.nested(container, at: key))
        }

        decoder.leaf = try array.leaf(atIndex: currentIndex, expected: String(describing: T.self))
        decoder.codingPath.append(key)
        defer { decoder.codingPath.removeLast() }
        return try decoder.date(type) ?? T(from: decoder)
    }

    mutating func nestedContainer<NestedKey: CodingKey>(keyedBy _: NestedKey.Type) throws -> KeyedDecodingContainer<NestedKey> {
        guard !isAtEnd else {
            throw DecodingError.valueNotFound(
                KeyedDecodingContainer<NestedKey>.self,
                DecodingError.Context(
                    codingPath: codingPath + [TOMLKey(intValue: currentIndex)],
                    debugDescription: "Unkeyed container is at end."
                )
            )
        }

        guard case .keyed(let nestedTable)? = array.container(atIndex: currentIndex) else {
            throw DecodingError.typeMismatch(
                KeyedDecodingContainer<NestedKey>.self,
                DecodingError.Context(
                    codingPath: codingPath + [TOMLKey(intValue: currentIndex)],
                    debugDescription: "Element is not a table."
                )
            )
        }

        let nestedDecoder = decoder.nested(.keyed(nestedTable), at: TOMLKey(intValue: currentIndex))

        currentIndex += 1
        let container = TOMLKeyedDecodingContainer<NestedKey>(referencing: nestedDecoder, wrapping: nestedTable)
        return KeyedDecodingContainer(container)
    }

    mutating func nestedUnkeyedContainer() throws -> any UnkeyedDecodingContainer {
        guard !isAtEnd else {
            throw DecodingError.valueNotFound(
                (any UnkeyedDecodingContainer).self,
                DecodingError.Context(
                    codingPath: codingPath + [TOMLKey(intValue: currentIndex)],
                    debugDescription: "Cannot get nested unkeyed container -- unkeyed container is at end."
                )
            )
        }

        guard case .unkeyed(let nestedArray)? = array.container(atIndex: currentIndex) else {
            throw DecodingError.typeMismatch(
                (any UnkeyedDecodingContainer).self,
                DecodingError.Context(
                    codingPath: codingPath + [TOMLKey(intValue: currentIndex)],
                    debugDescription: "Cannot get nested unkeyed container -- element is not an array."
                )
            )
        }

        let nestedDecoder = decoder.nested(.unkeyed(nestedArray), at: TOMLKey(intValue: currentIndex))

        currentIndex += 1
        return TOMLUnkeyedDecodingContainer(referencing: nestedDecoder, wrapping: nestedArray)
    }

    mutating func superDecoder() throws -> any Decoder {
        _TOMLDecoder(referencing: .unkeyed(array), at: codingPath + [TOMLKey.super], strategy: decoder.strategy, isLenient: decoder.isLenient)
    }
}
