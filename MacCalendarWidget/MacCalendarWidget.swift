//
//  MacCalendarWidget.swift
//  MacCalendarWidget
//
//  Created by ruihelin on 2026/7/21.
//

import WidgetKit
import SwiftUI
import AppIntents

struct MacCalendarWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> MacCalendarWidgetEntry {
        makeEntry(
            for: Date(),
            context: context,
            configuration: ConfigurationAppIntent(),
            shared: SettingsManager.readFromSharedFile()
        )
    }

    func snapshot(for configuration: ConfigurationAppIntent, in context: Context) async -> MacCalendarWidgetEntry {
        makeEntry(
            for: Date(),
            context: context,
            configuration: configuration,
            shared: SettingsManager.readFromSharedFile()
        )
    }
    
    func timeline(for configuration: ConfigurationAppIntent, in context: Context) async -> Timeline<MacCalendarWidgetEntry> {
        let shared = SettingsManager.readFromSharedFile()
        let currentDate = Date()
        let calendar = Calendar.display(in: shared.displayTimeZone)

        if let navigationExpiry = shared.activeMonthNavigationExpiry(at: currentDate) {
            let current = makeEntry(
                for: currentDate,
                context: context,
                configuration: configuration,
                shared: shared,
                monthOffset: shared.widgetMonthOffset
            )
            let reset = makeEntry(for: navigationExpiry, context: context, configuration: configuration, shared: shared)
            return Timeline(entries: [current, reset], policy: .after(navigationExpiry))
        }

        // 月历在所选时区进入下一天时更新。
        let nextChange = calendar.dateInterval(of: .day, for: currentDate)?.end
            ?? currentDate.addingTimeInterval(3600)
        let current = makeEntry(for: currentDate, context: context, configuration: configuration, shared: shared)
        let next = makeEntry(for: nextChange, context: context, configuration: configuration, shared: shared)
        return Timeline(entries: [current, next], policy: .after(nextChange))
    }
    
    private func makeEntry(
        for entryDate: Date,
        context: Context,
        configuration: ConfigurationAppIntent,
        shared: SharedSettings,
        monthOffset: Int = 0
    ) -> MacCalendarWidgetEntry {
        let timeZone = shared.displayTimeZone
        let calendar = Calendar.display(in: timeZone)
        let offset = context.family == .systemSmall || context.family == .systemMedium ? 0 : monthOffset
        let displayDate = calendar.date(byAdding: .month, value: offset, to: entryDate) ?? entryDate
        let calendarData = WidgetDataHelper.getCalendarData(
            for: displayDate, today: entryDate, firstDayInWeek: shared.firstDayInWeek, timeZone: timeZone
        )
        return MacCalendarWidgetEntry(
            date: entryDate,
            configuration: configuration,
            calendarData: calendarData,
            showWeekNumber: shared.showWeekNumber,
            firstDayInWeek: shared.firstDayInWeek
        )
    }
}

struct MacCalendarWidgetEntry: TimelineEntry {
    let date: Date
    let configuration: ConfigurationAppIntent
    let calendarData: WidgetCalendarData
    let showWeekNumber: Bool
    let firstDayInWeek: FirstDayInWeek
}

struct MacCalendarWidgetContentView : View {
    var entry: MacCalendarWidgetProvider.Entry
    @Environment(\.widgetFamily) var widgetFamily
    
    var body: some View {
        switch widgetFamily {
        case .systemSmall:
            MacCalendarSmallWidgetView(calendarData: entry.calendarData, firstDayInWeek: entry.firstDayInWeek)
        case .systemMedium:
            MacCalendarMediumWidgetView(calendarData: entry.calendarData, firstDayInWeek: entry.firstDayInWeek)
        case .systemLarge:
            MacCalendarLargeWidgetView(calendarData: entry.calendarData, entryDate: entry.date, showWeekNumber: entry.showWeekNumber, firstDayInWeek: entry.firstDayInWeek)
        default:
            MacCalendarSmallWidgetView(calendarData: entry.calendarData, firstDayInWeek: entry.firstDayInWeek)
        }
    }
}

enum MacCalendarWidgetStyle {
    static let dayNumberSize: CGFloat = 14
    static let lunarSize: CGFloat = 10
    static let weekdayHeaderSize: CGFloat = 14
}

struct MacCalendarSmallWidgetView: View {
    let calendarData: WidgetCalendarData
    let firstDayInWeek: FirstDayInWeek
    var today: WidgetCalendarDay? { calendarData.days.first(where: { $0.isToday }) }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                if let today = today {
                    Text("星期\(weekdayChar(weekday: today.weekDay))")
                        .font(.system(size: 13))
                        .foregroundColor(.red)
                    
                    Spacer()
                }
            }
            
            Spacer()
            
            if let today = today {
                Text("\(today.dayOfMonth)")
                    .font(.system(size: 50, weight: .bold))
                    .foregroundColor(.primary)
            }
            
            Spacer()
            
            if let today = today {
                let timeZone = calendarData.timeZone
                let weekNumber = WidgetDataHelper.getWeekNumber(for: today.date, firstDayInWeek: firstDayInWeek, timeZone: timeZone)
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(format: "%d年%d月(第%d周)", calendarData.year, calendarData.month, weekNumber))
                        .font(.system(size: 13))
                        .foregroundColor(.primary.opacity(0.6))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    
                    Text(verbatim: String(
                        format: "%@(%@)%@%@",
                        LunarDateHelper.getGanzhiYear(for: today.date, timeZone: timeZone),
                        LunarDateHelper.getZodiac(for: today.date, timeZone: timeZone),
                        LunarDateHelper.getLunarMonth(for: today.date, timeZone: timeZone),
                        LunarDateHelper.getLunarDay(for: today.date, timeZone: timeZone)
                    ))
                        .font(.system(size: 13))
                        .foregroundColor(.primary.opacity(0.6))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(0)
        .contentMargins(.horizontal, 10)
    }
    
    private func weekdayChar(weekday: Int) -> String {
        let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
        return weekdays[weekday - 1]
    }
}

struct MacCalendarMediumWidgetView: View {
    let calendarData: WidgetCalendarData
    let firstDayInWeek: FirstDayInWeek
    
    var currentWeekDays: [WidgetCalendarDay] {
        guard let todayIndex = calendarData.days.firstIndex(where: { $0.isToday }) else { return [] }
        let startOfWeek = todayIndex - (todayIndex % 7)
        let endOfWeek = min(startOfWeek + 7, calendarData.days.count)
        return Array(calendarData.days[startOfWeek..<endOfWeek])
    }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Spacer()
                Text(verbatim: "\(calendarData.year)年\(calendarData.month)月")
                    .font(.system(size: 15, weight: .medium))
                Spacer()
            }
            .frame(height: 35)
            
            Spacer()
            
            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    ForEach(calendarData.weekdays, id: \.self) { day in
                        Text(day)
                            .font(.system(size: MacCalendarWidgetStyle.weekdayHeaderSize))
                            .frame(maxWidth: .infinity)
                    }
                }
                
                HStack(spacing: 0) {
                    ForEach(currentWeekDays, id: \.date) { day in
                        MacCalendarDayCellView(day: day)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            
            Spacer()
            
            if let today = calendarData.days.first(where: { $0.isToday }) {
                HStack(spacing: 5) {
                    Capsule()
                        .fill(Color.red)
                        .frame(width: 3, height: 12)
                    
                    Text(verbatim: WidgetDataHelper.formattedDateSummary(
                        for: today.date, firstDayInWeek: firstDayInWeek, timeZone: calendarData.timeZone
                    ))
                        .font(.system(size: 12))
                        .foregroundColor(.primary.opacity(0.6))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

struct MacCalendarLargeWidgetView: View {
    let calendarData: WidgetCalendarData
    let entryDate: Date
    let showWeekNumber: Bool
    let firstDayInWeek: FirstDayInWeek
    
    var weekGroups: [[WidgetCalendarDay]] {
        stride(from: 0, to: calendarData.days.count, by: 7).map {
            Array(calendarData.days[$0..<min($0 + 7, calendarData.days.count)])
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button(intent: ChangeMonthIntent(offset: -1)) {
                    Image(systemName: "chevron.compact.backward")
                        .font(.system(size: 16))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 8)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                
                Button(intent: ResetMonthIntent()) {
                    Text(verbatim: "\(calendarData.year)年\(calendarData.month)月")
                        .font(.system(size: 15, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                
                Button(intent: ChangeMonthIntent(offset: 1)) {
                    Image(systemName: "chevron.compact.forward")
                        .font(.system(size: 16))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 8)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
            }
            .frame(height: 35)
            
            Spacer()
            
            HStack(spacing: 0) {
                if showWeekNumber {
                    Text("")
                        .frame(width: 30)
                }
                ForEach(calendarData.weekdays, id: \.self) { day in
                    Text(day)
                        .font(.system(size: MacCalendarWidgetStyle.weekdayHeaderSize))
                        .frame(maxWidth: .infinity, minHeight: 35)
                }
            }
            
            VStack(spacing: 0) {
                ForEach(weekGroups.indices, id: \.self) { index in
                    let group = weekGroups[index]
                    let weekNum = WidgetDataHelper.getWeekNumber(
                        for: group.first?.date, firstDayInWeek: firstDayInWeek, timeZone: calendarData.timeZone
                    )
                    
                    HStack(spacing: 0) {
                        if showWeekNumber {
                            Text("\(weekNum)")
                                .font(.system(size: 12))
                                .foregroundColor(.gray.opacity(0.5))
                                .frame(width: 30, height: 35)
                        }
                        
                        ForEach(group, id: \.date) { day in
                            MacCalendarDayCellView(day: day)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .frame(minHeight: 6 * 35, alignment: .top)
            
            Spacer()
            
            HStack(spacing: 5) {
                Capsule()
                    .fill(Color.red)
                    .frame(width: 3, height: 12)
                
                Text(verbatim: WidgetDataHelper.formattedDateSummary(
                    for: entryDate, firstDayInWeek: firstDayInWeek, timeZone: calendarData.timeZone
                ))
                    .font(.system(size: 12))
                    .foregroundColor(.primary.opacity(0.6))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MacCalendarDayCellView: View {
    let day: WidgetCalendarDay
    
    var body: some View {
        ZStack(alignment: .center) {
            if day.isToday {
                Circle()
                    .fill(Color.red.opacity(0.8))
                    .frame(width: 33, height: 33)
            }
            
            if let offday = day.offday {
                Text(offday ? "休" : "班")
                    .font(.system(size: 11))
                    .foregroundColor(.white)
                    .frame(width: 14, height: 14)
                    .background(offday ? .red : .gray)
                    .cornerRadius(3)
                    .offset(x: 12, y: -12)
            }
            
            VStack(spacing: -2) {
                Text("\(day.dayOfMonth)")
                    .font(.system(size: MacCalendarWidgetStyle.dayNumberSize, weight: day.isToday ? .medium : .regular))
                    .foregroundColor(day.isToday ? .white : (day.isCurrentMonth ? .primary : .gray.opacity(0.5)))
                
                Text(!day.holidays.isEmpty ? day.holidays[0] : (day.solarTerm ?? day.shortLunar))
                    .font(.system(size: MacCalendarWidgetStyle.lunarSize))
                    .foregroundColor(day.isToday ? .white : (day.isCurrentMonth ? .primary : .gray.opacity(0.5)))
                    .lineLimit(1)
            }
            .frame(height: 35)
        }
        .frame(width: 35, height: 35, alignment: .center)
    }
}

struct MacCalendarWidget: Widget {
    let kind: String = "MacCalendarWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ConfigurationAppIntent.self, provider: MacCalendarWidgetProvider()) { entry in
            MacCalendarWidgetContentView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("MacCalendar")
        .description("将农历和节假日添加到桌面。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
