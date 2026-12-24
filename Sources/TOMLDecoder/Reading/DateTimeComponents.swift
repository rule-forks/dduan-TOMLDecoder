internal import Calendar
internal import Calendar_Gregorian
internal import IETF_RFC_3339
internal import TOML
internal import Time

struct DateTimeComponents {
    let date: LocalDate?
    let time: LocalTime?
    let offset: Int16?
    let features: OffsetDateTime.Features
}

extension DateTimeComponents {
    var offsetDateTime: OffsetDateTime? {
        guard let date, let time, let offset else { return nil }
        return OffsetDateTime(date: date, time: time, offset: offset, features: features)
    }

    func localDateTime(exactMatch: Bool) -> LocalDateTime? {
        guard let date, let time, !exactMatch || offset == nil else { return nil }
        return LocalDateTime(date: date, time: time)
    }

    func localDate(exactMatch: Bool) -> LocalDate? {
        !exactMatch || time == nil ? date : nil
    }

    func localTime(exactMatch: Bool) -> LocalTime? {
        !exactMatch || date == nil ? time : nil
    }

    var value: Any? {
        if let offsetDateTime { return offsetDateTime }
        if let localDateTime = localDateTime(exactMatch: true) { return localDateTime }
        if let date { return date }
        return time
    }
}

extension TOMLLeaf {
    func dateTime(context: TOMLKey) throws(TOMLError) -> DateTimeComponents {
        let components: DateTimeComponents? =
            switch isLoose ? strict : value {
            case .success(.dateTime(let value)):
                DateTimeComponents(
                    date: LocalDate(value.time.date),
                    time: LocalTime(TOML.Time(value.time)),
                    offset: Int16(value.offset.seconds / 60) + dayOffset,
                    features: features
                )

            case .success(.localDateTime(let moment)):
                DateTimeComponents(
                    date: LocalDate(moment.date),
                    time: LocalTime(TOML.Time(moment)),
                    offset: nil,
                    features: features
                )

            case .success(.localDate(let date)):
                DateTimeComponents(date: LocalDate(date), time: nil, offset: nil, features: [])

            case .success(.localTime(let time)):
                DateTimeComponents(date: nil, time: LocalTime(time), offset: nil, features: [])

            default: nil
            }
        guard let components, components.time?.isValid != false else {
            let reason = if case .failure(let reason) = value { reason.description } else { "expected valid time" }
            throw TOMLError(.invalidDateTime3(context: context, lineNumber: lineNumber, reason: reason))
        }
        return components
    }

    func offsetDateTime(context: TOMLKey) throws(TOMLError) -> OffsetDateTime {
        guard let value = try dateTime(context: context).offsetDateTime else {
            throw TOMLError(.typeMismatch(context: context, lineNumber: lineNumber, expected: "offset date-time"))
        }
        return value
    }

    func localDateTime(context: TOMLKey, exactMatch: Bool) throws(TOMLError) -> LocalDateTime {
        guard let value = try dateTime(context: context).localDateTime(exactMatch: exactMatch) else {
            throw TOMLError(.typeMismatch(context: context, lineNumber: lineNumber, expected: "local date-time"))
        }
        return value
    }

    func localDate(context: TOMLKey, exactMatch: Bool) throws(TOMLError) -> LocalDate {
        guard let value = try dateTime(context: context).localDate(exactMatch: exactMatch) else {
            throw TOMLError(.typeMismatch(context: context, lineNumber: lineNumber, expected: "local date"))
        }
        return value
    }

    func localTime(context: TOMLKey, exactMatch: Bool) throws(TOMLError) -> LocalTime {
        guard let value = try dateTime(context: context).localTime(exactMatch: exactMatch) else {
            throw TOMLError(.typeMismatch(context: context, lineNumber: lineNumber, expected: "local time"))
        }
        return value
    }

    private var features: OffsetDateTime.Features {
        let bytes = Array(text.utf8)
        var features: OffsetDateTime.Features = []
        if bytes.dropFirst(10).first == UInt8(ascii: "T") { features.insert(.uppercaseT) }
        if bytes.dropFirst(10).first == UInt8(ascii: "t") { features.insert(.lowercaseT) }
        if bytes.last == UInt8(ascii: "Z") { features.insert(.uppercaseZ) }
        if bytes.last == UInt8(ascii: "z") { features.insert(.lowercaseZ) }
        return features
    }
}

extension LocalDate {
    init(_ date: Calendar::Calendar.Gregorian.Date) {
        self.init(year: UInt16(Int(date.year)), month: UInt8(Int(date.month)), day: UInt8(Int(date.day)))
    }
}

extension LocalTime {
    init(_ time: TOML.Time) {
        self.init(
            hour: UInt8(time.hour.value),
            minute: UInt8(time.minute.value),
            second: UInt8(time.second.value),
            nanosecond: UInt32(time.millisecond.value * 1_000_000 + time.microsecond.value * 1000 + time.nanosecond.value)
        )
    }
}

extension TOMLLeaf {
    private var isLoose: Bool {
        if case .failure(.invalidDateTime) = value { true } else { false }
    }

    private var clock: Substring {
        text.dropFirst(text.dropFirst(4).first == "-" ? 11 : 0)
    }

    private var dayOffset: Int16 {
        switch clock.suffix(6).prefix(3) {
        case "+24": 24 * 60
        case "-24": -24 * 60
        default: 0
        }
    }

    private var strict: Result<TOML.Value, TOML.Parse.Error.Reason> {
        var clock = String(clock)
        if clock.dropFirst(5).first == "." { clock.insert(contentsOf: ":00", at: clock.index(clock.startIndex, offsetBy: 5)) }
        if dayOffset != 0 { clock = clock.dropLast(5) + "00" + clock.suffix(3) }
        let text = text.dropLast(self.clock.count) + clock
        do throws(TOML.Parse.Error) {
            return .success(try TOML.Parse.table("value = " + text)["value"] ?? .boolean(false))
        } catch {
            return .failure(error.reason)
        }
    }
}
