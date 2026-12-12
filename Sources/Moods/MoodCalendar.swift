import Foundation

enum MoodRange: CaseIterable, Sendable {
    case week, month, quarter, year, custom

    var title: String {
        switch self {
        case .week: "7 days"
        case .month: "30 days"
        case .quarter: "90 days"
        case .year: "1 year"
        case .custom: "Custom"
        }
    }

    func interval(today: Date, calendar: Calendar) -> DateInterval {
        let end = calendar.dateInterval(of: .day, for: today)!.end
        let amount: DateComponents
        switch self {
        case .week: amount = DateComponents(day: -7)
        case .month, .custom: amount = DateComponents(day: -30)
        case .quarter: amount = DateComponents(day: -90)
        case .year: amount = DateComponents(year: -1)
        }
        let start = calendar.startOfDay(for: calendar.date(byAdding: amount, to: end)!)
        return DateInterval(start: start, end: end)
    }
}

struct MoodGrid {
    let weekdays: [String]
    let cells: [Date?]
    let month: Date

    init(day: Date, calendar: Calendar) {
        let start = calendar.dateInterval(of: .month, for: day)!.start
        month = start
        let symbols = calendar.shortStandaloneWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        weekdays = Array(symbols.dropFirst(offset)) + Array(symbols.prefix(offset))
        let padding = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        var result = [Date?](repeating: nil, count: padding)
        let count = calendar.range(of: .day, in: .month, for: day)!.count
        for index in 0..<count {
            result.append(calendar.date(byAdding: .day, value: index, to: start).map(calendar.startOfDay(for:)))
        }
        while !result.count.isMultiple(of: 7) { result.append(nil) }
        cells = result
    }
}
