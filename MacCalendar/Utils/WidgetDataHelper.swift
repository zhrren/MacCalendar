//
//  WidgetDataHelper.swift
//  MacCalendar
//
//  Created by ruihelin on 2026/7/22.
//

import Foundation
import SwiftUI

struct WidgetCalendarDay {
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

struct WidgetCalendarData {
    let currentDate: Date
    let year: Int
    let month: Int
    let days: [WidgetCalendarDay]
    let weekdays: [String]
    let timeZone: TimeZone
}

struct WidgetDataHelper {
    
    static func getCalendarData(
        for date: Date,
        today: Date,
        firstDayInWeek: FirstDayInWeek,
        timeZone: TimeZone
    ) -> WidgetCalendarData {
        let calendar = Calendar.display(in: timeZone)
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        
        let firstDayInt: Int = firstDayInWeek == .monday ? 2 : 1
        let basicDays = CalendarGridHelper.generateBasicCalendarData(
            for: date, firstDayInWeek: firstDayInt, today: today, timeZone: timeZone
        )
        
        let widgetDays = basicDays.map { day in
            WidgetCalendarDay(
                date: day.date,
                dayOfMonth: day.dayOfMonth,
                isToday: day.isToday,
                isCurrentMonth: day.isCurrentMonth,
                shortLunar: day.shortLunar,
                fullLunar: day.fullLunar,
                holidays: day.holidays,
                solarTerm: day.solarTerm,
                offday: day.offday,
                weekDay: day.weekDay
            )
        }
        
        return WidgetCalendarData(
            currentDate: date,
            year: year,
            month: month,
            days: widgetDays,
            weekdays: CalendarGridHelper.weekdays(firstDayInWeek: firstDayInWeek),
            timeZone: timeZone
        )
    }
    
    static func getWeekNumber(for date: Date?, firstDayInWeek: FirstDayInWeek, timeZone: TimeZone) -> Int {
        let firstDayInt: Int = firstDayInWeek == .monday ? 2 : 1
        return CalendarGridHelper.calculateWeekOfYear(for: date, firstDayInWeek: firstDayInt, timeZone: timeZone)
    }

    static func formattedDateSummary(for date: Date, firstDayInWeek: FirstDayInWeek, timeZone: TimeZone) -> String {
        let calendar = Calendar.display(in: timeZone)
        return String(
            format: "%d年%d月%d日（第%d周）%@（%@）%@%@",
            calendar.component(.year, from: date),
            calendar.component(.month, from: date),
            calendar.component(.day, from: date),
            getWeekNumber(for: date, firstDayInWeek: firstDayInWeek, timeZone: timeZone),
            LunarDateHelper.getGanzhiYear(for: date, timeZone: timeZone),
            LunarDateHelper.getZodiac(for: date, timeZone: timeZone),
            LunarDateHelper.getLunarMonth(for: date, timeZone: timeZone),
            LunarDateHelper.getLunarDay(for: date, timeZone: timeZone)
        )
    }
}
