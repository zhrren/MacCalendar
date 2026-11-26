//
//  CalendarGridHelper.swift
//  MacCalendar
//
//  Created by ruihelin on 2026/7/23.
//

import Foundation

struct CalendarGridHelper {
    
    static var weekdays: [String] {
        if SettingsManager.firstDayInWeek == .monday {
            return ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        } else {
            return ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        }
    }
    
    static func weekdays(firstDayInWeek: FirstDayInWeek) -> [String] {
        if firstDayInWeek == .monday {
            return ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        } else {
            return ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        }
    }
    
    static func generateDateGrid(for date: Date, firstDayInWeek: Int = 2, timeZone: TimeZone) -> [Date]? {
        let calendar = Calendar.display(in: timeZone)
        guard let monthInterval = calendar.dateInterval(of: .month, for: date) else { return nil }
        guard let range = calendar.range(of: .day, in: .month, for: date) else { return nil }
        
        var gridDates: [Date] = []
        let firstDayOfMonth = monthInterval.start
        
        let weekdayOfFirst = calendar.component(.weekday, from: firstDayOfMonth)
        let offset = (weekdayOfFirst - firstDayInWeek + 7) % 7
        if offset > 0 {
            for i in (1...offset).reversed() {
                if let prevDay = calendar.date(byAdding: .day, value: -i, to: firstDayOfMonth) {
                    gridDates.append(calendar.startOfDay(for: prevDay))
                }
            }
        }
        
        for i in 0..<range.count {
            if let day = calendar.date(byAdding: .day, value: i, to: firstDayOfMonth) {
                gridDates.append(calendar.startOfDay(for: day))
            }
        }
        
        let totalDays = gridDates.count
        let remaining = totalDays % 7
        if remaining > 0, let lastDay = gridDates.last {
            for i in 1...(7 - remaining) {
                if let nextDay = calendar.date(byAdding: .day, value: i, to: lastDay) {
                    gridDates.append(calendar.startOfDay(for: nextDay))
                }
            }
        }
        
        return gridDates
    }
    
    static func calculateWeekOfYear(for date: Date?, firstDayInWeek: Int = 2, timeZone: TimeZone) -> Int {
        guard let date = date else { return 0 }
        
        return weekCalendar(firstDayInWeek: firstDayInWeek, timeZone: timeZone).component(.weekOfYear, from: date)
    }
    
    static func weekCalendar(firstDayInWeek: Int, timeZone: TimeZone) -> Calendar {
        var cal = Calendar.display(in: timeZone)
        cal.locale = Locale.current
        cal.firstWeekday = firstDayInWeek
        cal.minimumDaysInFirstWeek = 1
        return cal
    }
    
    private static var dateFormatterCache: [String: DateFormatter] = [:]
    
    static func formatDate(_ date: Date, format: String, localeIdentifier: String = "zh_CN") -> String {
        let cacheKey = localeIdentifier + "|" + format
        if let cached = dateFormatterCache[cacheKey] {
            return cached.string(from: date)
        }
        let formatter = DateFormatter()
        formatter.dateFormat = format
        formatter.locale = Locale(identifier: localeIdentifier)
        if dateFormatterCache.count > 32 {
            dateFormatterCache.removeAll()
        }
        dateFormatterCache[cacheKey] = formatter
        return formatter.string(from: date)
    }
    
    struct BasicCalendarDay {
        let date: Date
        let dayOfMonth: Int
        let isToday: Bool
        let isCurrentMonth: Bool
        let shortLunar: String
        let fullLunar: String
        let holidays: [String]
        let solarTerm: String?
        let offday: Bool?
        let weekDay: Int
    }
    
    static func generateBasicCalendarData(for date: Date, firstDayInWeek: Int = 2, today: Date = Date(), timeZone: TimeZone) -> [BasicCalendarDay] {
        let calendar = Calendar.display(in: timeZone)
        let lunarCalendar = LunarDateHelper.chineseCalendar(in: timeZone)
        
        guard let gridDates = generateDateGrid(for: date, firstDayInWeek: firstDayInWeek, timeZone: timeZone) else { return [] }
        
        var basicDays: [BasicCalendarDay] = []
        
        for day in gridDates {
            let dayOfMonth = calendar.component(.day, from: day)
            let isToday = calendar.isDate(day, equalTo: today, toGranularity: .day)
            let isCurrentMonth = calendar.isDate(day, equalTo: date, toGranularity: .month)
            let weekDay = calendar.component(.weekday, from: day)
            
            let lunarDateComponents = lunarCalendar.dateComponents([.month, .day, .isLeapMonth], from: day)
            let lunarMonth = lunarDateComponents.month ?? 1
            let lunarDay = lunarDateComponents.day ?? 1
            
            var daysInLunarMonth = 0
            if let range = lunarCalendar.range(of: .day, in: .month, for: day) {
                daysInLunarMonth = range.count
            }
            
            let ganzhiYear = LunarDateHelper.getGanzhiYear(for: day, timeZone: timeZone)
            let zodiac = LunarDateHelper.getZodiac(for: day, timeZone: timeZone)
            let shortLunar = (lunarDay == 1) ? LunarDateHelper.getLunarMonth(for: day, timeZone: timeZone) : LunarDateHelper.getLunarDay(for: day, timeZone: timeZone)
            let fullLunar = "\(ganzhiYear) (\(zodiac)) \(LunarDateHelper.getLunarMonth(for: day, timeZone: timeZone))\(LunarDateHelper.getLunarDay(for: day, timeZone: timeZone))"
            
            let solarTerm = SolarTermHelper.getSolarTerm(for: day, calendar: calendar)
            let holidays = HolidayHelper.getHolidays(date: day, lunarMonth: lunarMonth, lunarDay: lunarDay, daysInLunarMonth: daysInLunarMonth, calendar: calendar)
            let offday = OffdayHelper.checkOffdayStatus(for: day, calendar: calendar)
            
            basicDays.append(BasicCalendarDay(
                date: day,
                dayOfMonth: dayOfMonth,
                isToday: isToday,
                isCurrentMonth: isCurrentMonth,
                shortLunar: shortLunar,
                fullLunar: fullLunar,
                holidays: holidays,
                solarTerm: solarTerm,
                offday: offday,
                weekDay: weekDay
            ))
        }
        
        return basicDays
    }
}
