import Foundation

extension _TOMLDecoder: SingleValueDecodingContainer {
    var context: TOMLKey {
        guard let key = codingPath.last else {
            return TOMLKey.super
        }
        if let key = key as? TOMLKey {
            return key
        }
        if let intValue = key.intValue {
            return TOMLKey(intValue: intValue)
        }
        return TOMLKey(stringValue: key.stringValue)
    }

    private func value() throws -> TOMLLeaf {
        guard let leaf else {
            throw DecodingError.valueNotFound(
                TOMLLeaf.self,
                DecodingError.Context(codingPath: codingPath, debugDescription: "No single value here.")
            )
        }
        return leaf
    }

    private func integer<Integer: FixedWidthInteger>(_ type: Integer.Type) throws -> Integer {
        guard isLenient else {
            throw DecodingError.typeMismatch(
                type,
                DecodingError.Context(
                    codingPath: codingPath,
                    debugDescription: "Use Int64 or lenient decoding strategy."
                )
            )
        }

        do {
            let integer = try decode(Int64.self)
            guard let result = Integer(exactly: integer) else {
                throw DecodingError.typeMismatch(type, DecodingError.Context(codingPath: codingPath, debugDescription: "\(integer) cannot be represented by type Int."))
            }
            return result
        } catch {
            throw DecodingError.valueNotFound(type, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
        }
    }

    func decode(_: Bool.Type) throws -> Bool { try value().bool(context: context) }

    func decode(_: String.Type) throws -> String { try value().string(context: context) }

    func decode(_: Int64.Type) throws -> Int64 { try value().integer(context: context) }

    func decode(_ type: Int.Type) throws -> Int { try integer(type) }

    func decode(_ type: Int8.Type) throws -> Int8 { try integer(type) }

    func decode(_ type: Int16.Type) throws -> Int16 { try integer(type) }

    func decode(_ type: Int32.Type) throws -> Int32 { try integer(type) }

    func decode(_ type: UInt.Type) throws -> UInt { try integer(type) }

    func decode(_ type: UInt8.Type) throws -> UInt8 { try integer(type) }

    func decode(_ type: UInt16.Type) throws -> UInt16 { try integer(type) }

    func decode(_ type: UInt32.Type) throws -> UInt32 { try integer(type) }

    func decode(_ type: UInt64.Type) throws -> UInt64 { try integer(type) }

    func decode(_ type: Double.Type) throws -> Double {
        do {
            return try value().float(context: context)
        } catch let floatError {
            do {
                return try Double(from: decode(OffsetDateTime.self), strategy: strategy.timeInterval)
            } catch let error as DecodingError {
                throw error
            } catch {
                throw DecodingError.valueNotFound(type, DecodingError.Context(codingPath: codingPath, debugDescription: "\(floatError)", underlyingError: floatError))
            }
        }
    }

    func decode(_ type: Float.Type) throws -> Float {
        if !isLenient {
            throw DecodingError.typeMismatch(
                type,
                DecodingError.Context(
                    codingPath: codingPath,
                    debugDescription: "Use Double or lenient decoding strategy."
                )
            )
        }
        do {
            return try Float(decode(Double.self))
        } catch {
            throw DecodingError.valueNotFound(type, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
        }
    }

    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let plain: Any? =
            switch type {
            case is Bool.Type: try decode(Bool.self)
            case is String.Type: try decode(String.self)
            case is Int64.Type: try decode(Int64.self)
            case is Int.Type: try decode(Int.self)
            case is Int8.Type: try decode(Int8.self)
            case is Int16.Type: try decode(Int16.self)
            case is Int32.Type: try decode(Int32.self)
            case is UInt.Type: try decode(UInt.self)
            case is UInt8.Type: try decode(UInt8.self)
            case is UInt16.Type: try decode(UInt16.self)
            case is UInt32.Type: try decode(UInt32.self)
            case is UInt64.Type: try decode(UInt64.self)
            case is Double.Type: try decode(Double.self)
            case is Float.Type: try decode(Float.self)
            default: try date(type)
            }
        guard let plain, let value = plain as? T else {
            throw DecodingError.valueNotFound(
                type,
                DecodingError.Context(codingPath: codingPath, debugDescription: "Unsupported type \(type)")
            )
        }
        return value
    }

    func decodeNil() -> Bool {
        false
    }
}

extension _TOMLDecoder {
    func decode(_: LocalDate.Type) throws -> LocalDate {
        do {
            return try value().localDate(context: context, exactMatch: !isLenient)
        } catch {
            throw DecodingError.valueNotFound(LocalDate.self, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
        }
    }

    func decode(_: LocalDateTime.Type) throws -> LocalDateTime {
        do {
            return try value().localDateTime(context: context, exactMatch: !isLenient)
        } catch {
            throw DecodingError.valueNotFound(LocalDateTime.self, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
        }
    }

    func decode(_: LocalTime.Type) throws -> LocalTime {
        do {
            return try value().localTime(context: context, exactMatch: !isLenient)
        } catch {
            throw DecodingError.valueNotFound(LocalTime.self, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
        }
    }

    func decode(_: OffsetDateTime.Type) throws -> OffsetDateTime {
        do {
            return try value().offsetDateTime(context: context)
        } catch {
            throw DecodingError.valueNotFound(OffsetDateTime.self, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
        }
    }

    func decode(_: Date.Type) throws -> Date {
        if !isLenient {
            throw DecodingError.valueNotFound(Date.self, DecodingError.Context(codingPath: codingPath, debugDescription: "No date found."))
        }

        switch strategy.date {
        case .gregorianCalendar:
            do {
                let offsetDateTime = try decode(OffsetDateTime.self)
                return Date(offsetDateTime: offsetDateTime, calendar: Calendar(identifier: .gregorian))
            } catch {
                throw DecodingError.valueNotFound(Date.self, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
            }

        case .calendar(identifiedBy: let identifier):
            do {
                let offsetDateTime = try decode(OffsetDateTime.self)
                return Date(offsetDateTime: offsetDateTime, calendar: Calendar(identifier: identifier))
            } catch {
                throw DecodingError.valueNotFound(Date.self, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
            }

        case .prolepticGregorianCalendar:
            do {
                let offsetDateTime = try decode(OffsetDateTime.self)
                return Date(timeIntervalSinceReferenceDate: offsetDateTime.timeIntervalSince2001)
            } catch {
                throw DecodingError.valueNotFound(Date.self, DecodingError.Context(codingPath: codingPath, debugDescription: "\(error)", underlyingError: error))
            }
        }
    }

    func decode(_: DateComponents.Type) throws -> DateComponents {
        if !isLenient {
            throw DecodingError.valueNotFound(DateComponents.self, DecodingError.Context(codingPath: codingPath, debugDescription: "No date components found."))
        }

        let datetimeComponents = try value().dateTime(context: context)
        var components = DateComponents()
        if let date = datetimeComponents.date {
            components.year = Int(date.year)
            components.month = Int(date.month)
            components.day = Int(date.day)
        }
        if let time = datetimeComponents.time {
            components.hour = Int(time.hour)
            components.minute = Int(time.minute)
            components.second = Int(time.second)
        }
        if let offset = datetimeComponents.offset {
            components.timeZone = TimeZone(secondsFromGMT: Int(offset) * 60)
        }
        return components
    }
}
