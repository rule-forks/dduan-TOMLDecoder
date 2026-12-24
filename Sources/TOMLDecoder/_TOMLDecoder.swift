internal import Foundation

final class _TOMLDecoder: Decoder {
    enum Container {
        case keyed(TOMLTable)
        case unkeyed(TOMLArray)
    }

    let container: Container
    var codingPath: [any CodingKey]
    let strategy: TOMLDecoder.Strategy
    let isLenient: Bool
    let userInfo: [CodingUserInfoKey: Any] = [:]
    var leaf: TOMLLeaf?

    func container<Key: CodingKey>(keyedBy _: Key.Type) throws -> KeyedDecodingContainer<Key> {
        guard case .keyed(let table) = container else {
            throw DecodingError.valueNotFound(
                KeyedDecodingContainer<Key>.self,
                DecodingError.Context(
                    codingPath: codingPath,
                    debugDescription:
                        "Cannot get keyed decoding container -- found \(Swift.type(of: container)) instead."
                )
            )
        }

        return KeyedDecodingContainer(TOMLKeyedDecodingContainer(referencing: self, wrapping: table))
    }

    func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
        guard case .unkeyed(let array) = container else {
            throw DecodingError.valueNotFound(
                (any UnkeyedDecodingContainer).self,
                DecodingError.Context(
                    codingPath: codingPath,
                    debugDescription:
                        "Cannot get unkeyed decoding container -- found \(Swift.type(of: container)) instead."
                )
            )
        }

        return TOMLUnkeyedDecodingContainer(referencing: self, wrapping: array)
    }

    func singleValueContainer() throws -> any SingleValueDecodingContainer {
        guard leaf != nil else {
            throw DecodingError.typeMismatch(
                (any SingleValueDecodingContainer).self,
                DecodingError.Context(
                    codingPath: codingPath,
                    debugDescription: "Cannot decode a single value from a TOML table."
                )
            )
        }
        return self
    }

    init(referencing container: Container, at codingPath: [any CodingKey] = [], strategy: TOMLDecoder.Strategy, isLenient: Bool) {
        self.container = container
        self.codingPath = codingPath
        self.strategy = strategy
        self.isLenient = isLenient
    }
}

extension _TOMLDecoder {
    func nested(_ container: Container, at key: some CodingKey) -> _TOMLDecoder {
        _TOMLDecoder(referencing: container, at: codingPath + [key], strategy: strategy, isLenient: isLenient)
    }

    func date<T: Decodable>(_ type: T.Type) throws -> T? {
        let date: Any? =
            switch type {
            case is Date.Type: try decode(Date.self)
            case is DateComponents.Type: try decode(DateComponents.self)
            case is LocalDate.Type: try decode(LocalDate.self)
            case is LocalTime.Type: try decode(LocalTime.self)
            case is LocalDateTime.Type: try decode(LocalDateTime.self)
            case is OffsetDateTime.Type: try decode(OffsetDateTime.self)
            default: nil
            }
        guard let date else { return nil }
        return date as? T
    }
}

extension Double {
    init(from offsetDateTime: OffsetDateTime, strategy: TOMLDecoder.TimeIntervalStrategy) throws {
        switch strategy {
        case .since1970:
            self = offsetDateTime.timeIntervalSince1970

        case .since2001:
            self = offsetDateTime.timeIntervalSince2001
        }
    }
}
