//
//  CalendarManager.swift
//  MacCalendar
//
//  Created by ruihelin on 2025/9/28.
//

import AppKit
import Combine
import SwiftUI
import EventKit

@MainActor
class CalendarManager: ObservableObject {
    @Published var calendarDays: [CalendarDay] = []
    @Published var calendarInfos: [CalendarInfo] = []
    @Published var selectedMonth: Date = Date()
    @Published var selectedDay: Date = Date()
    @Published var selectedDayLunar:String = ""
    @Published var selectedDayEvents: [CalendarEvent] = []
    @Published var authorizationStatus: EKAuthorizationStatus = .notDetermined
    @Published var weekdays:[String] = []
    
    @Published private(set) var timeZone: TimeZone

    var calendar: Calendar { Calendar.display(in: timeZone) }

    private let eventStore = EKEventStore()
    private var cancellables = Set<AnyCancellable>()
    private var dayChangeTimer: Timer?
    private var lastDisplayDay: Date

    private var calendarDataCache: [String: (day: Date, days: [CalendarDay])] = [:]
    private var eventsCache: [String: (day: Date, events: [CalendarEvent])] = [:]

    init() {
        let initialTimeZone = SettingsManager.displayTimeZone
        timeZone = initialTimeZone
        lastDisplayDay = Calendar.display(in: initialTimeZone).startOfDay(for: Date())
        updateWeekdays()
        scheduleDayChange()

        Task {
            resetToToday()
            await loadCalendarInfo()
        }
        subscribeToCalendarChanges()

        $calendarInfos
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.setFilterCalendarIds()
            }
            .store(in: &cancellables)

        NotificationCenter.default
            .publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateWeekdays()
                self.refreshDisplayDay()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)
            .merge(with: NotificationCenter.default.publisher(for: .NSSystemClockDidChange),
                   NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let self else { return }
                let previousTimeZone = self.timeZone
                self.refreshDisplayDay()
                if notification.name == .NSSystemTimeZoneDidChange && self.timeZone == previousTimeZone {
                    self.refreshEvents()
                }
                self.scheduleDayChange()
            }
            .store(in: &cancellables)
    }

    deinit {
        dayChangeTimer?.invalidate()
    }

    private var lastGridStructure: (firstDayInWeek: FirstDayInWeek, showWeekNumber: Bool)?

    private func updateWeekdays() {
        let structure = (SettingsManager.firstDayInWeek, SettingsManager.showWeekNumber)
        let structureChanged = lastGridStructure.map { $0 != structure } ?? false
        lastGridStructure = structure

        weekdays = CalendarGridHelper.weekdays(firstDayInWeek: structure.0)
        if structureChanged {
            resetToToday()
        } else {
            getSelectedDayEvents(date: selectedDay)
        }
    }

    private func scheduleDayChange() {
        dayChangeTimer?.invalidate()
        guard let nextDay = calendar.dateInterval(of: .day, for: Date())?.end else { return }

        let timer = Timer(fire: nextDay, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshDisplayDay()
                self?.scheduleDayChange()
            }
        }
        dayChangeTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func refreshDisplayDay() {
        let newTimeZone = SettingsManager.displayTimeZone
        let now = Date()
        if newTimeZone != timeZone {
            timeZone = newTimeZone
            lastDisplayDay = calendar.startOfDay(for: now)
            calendarDataCache.removeAll()
            eventsCache.removeAll()
            resetToToday()
            scheduleDayChange()
            return
        }

        let day = calendar.startOfDay(for: now)
        guard day != lastDisplayDay else { return }
        let wasShowingToday = calendar.isDate(selectedDay, inSameDayAs: lastDisplayDay) &&
            calendar.isDate(selectedMonth, equalTo: lastDisplayDay, toGranularity: .month)
        lastDisplayDay = day
        if wasShowingToday {
            resetToToday()
        } else {
            loadCalendarDays(date: selectedMonth)
            getSelectedDayEvents(date: selectedDay)
        }
    }

    func resetToToday() {
        let now = Date()
        selectedMonth = now
        loadCalendarDays(date: now)
        getSelectedDayEvents(date: now)
    }

    func goToCustomizeMonth(year: Int, month: Int) {
        if let targetDate = calendar.date(from: DateComponents(year: year, month: month, day: 1)) {
            selectedMonth = targetDate
            loadCalendarDays(date: targetDate)
        }
    }

    func goToNextMonth() {
        if let nextMonth = calendar.date(byAdding: .month, value: 1, to: selectedMonth) {
            selectedMonth = nextMonth
            loadCalendarDays(date: nextMonth)
        }
    }

    func goToPreviousMonth() {
        if let prevMonth = calendar.date(byAdding: .month, value: -1, to: selectedMonth) {
            selectedMonth = prevMonth
            loadCalendarDays(date: prevMonth)
        }
    }

    func getSelectedDayEvents(date: Date) {
        selectedDay = date
        let day = calendarDays.first { day in
            guard !day.is_weekNumber, let dayDate = day.date else { return false }
            return calendar.isDate(dayDate, inSameDayAs: date)
        }
        selectedDayLunar = day?.full_lunar ?? ""
        let events = day?.events ?? []
        selectedDayEvents = SettingsManager.showDaysIndicator
            ? [createDaysIndicatorEvent(date: date)] + events
            : events
    }

    private func createDaysIndicatorEvent(date: Date) -> CalendarEvent {
        let greenColor = Color(red: 0.2, green: 0.7, blue: 0.3)
        return CalendarEvent(
            id: "\(CalendarEvent.daysIndicatorIDPrefix)\(date.timeIntervalSince1970)",
            calendar_title: nil,
            allowsModify: false,
            title: DateHelper.daysFromToday(to: date),
            location: nil,
            isAllDay: true,
            startDate: date,
            endDate: date,
            color: CodableColor(color: greenColor),
            notes: nil,
            url: nil,
            organizer: nil,
            attendees: nil
        )
    }
    
    func refreshEvents() {
        calendarDataCache.removeAll()
        eventsCache.removeAll()
        loadCalendarDays(date: selectedMonth)
        getSelectedDayEvents(date: selectedDay)
    }

    private func loadCalendarDays(date: Date) {
        syncAuthorizationStatus()

        guard let monthStart = calendar.dateInterval(of: .month, for: date)?.start else { return }

        let firstDayInWeek = SettingsManager.firstDayInWeek == .monday ? 2 : 1
        let showWeekNumber = SettingsManager.showWeekNumber
        let cacheKey = "\(monthStart.timeIntervalSince1970)|\(firstDayInWeek)|\(showWeekNumber)"
        let today = calendar.startOfDay(for: Date())

        if let cached = calendarDataCache[cacheKey], cached.day == today {
            calendarDays = cached.days
            return
        }

        var groupedEvents: [Date: [CalendarEvent]] = [:]
        if authorizationStatus == .fullAccess,
           let gridDates = CalendarGridHelper.generateDateGrid(for: date, firstDayInWeek: firstDayInWeek, timeZone: timeZone),
           let firstDate = gridDates.first,
           let lastDate = gridDates.last,
           let endDate = calendar.dateInterval(of: .day, for: lastDate)?.end {
            let systemCalendar = Calendar.display(in: .current)
            let systemStart = systemCalendar.date(from: calendar.dateComponents([.year, .month, .day], from: firstDate)) ?? firstDate
            let systemEnd = systemCalendar.date(from: calendar.dateComponents([.year, .month, .day], from: endDate)) ?? endDate

            // 浮动日程由 EventKit 以系统时区返回，查询需覆盖两个时区的日期边界。
            let events = getEventsByDate(from: min(firstDate, systemStart), to: max(endDate, systemEnd))
            groupedEvents = groupEventsByDay(events: events, systemCalendar: systemCalendar, within: firstDate..<endDate)
        }

        let days = generateCalendarGrid(for: date, events: groupedEvents, firstDayInWeek: firstDayInWeek, showWeekNumber: showWeekNumber)
        calendarDataCache[cacheKey] = (today, days)
        calendarDays = days
    }

    func loadCalendarInfo() async {
        syncAuthorizationStatus()
        guard authorizationStatus == .fullAccess else { return }
        
        let allEKCalendars = eventStore.calendars(for: .event)
        
        let savedIDs = getFilterCalendarIds()
        
        // 切勿并入当前所有日历：否则用户的取消勾选会在重启/事件变更后被重置
        let effectiveIDs = savedIDs ?? Set(allEKCalendars.map { $0.calendarIdentifier })
        
        let calendarInfos = allEKCalendars.map { calendar in
            CalendarInfo(
                id: calendar.calendarIdentifier,
                title: calendar.title,
                color: Color(calendar.cgColor),
                isSelected: effectiveIDs.contains(calendar.calendarIdentifier)
            )
        }
        
        self.calendarInfos = calendarInfos.sorted { $0.title < $1.title }
    }
    
    func updateEvent(event: CalendarEvent) async throws {
        guard authorizationStatus == .fullAccess else {
            throw CalendarError.noPermission
        }
        
        guard let ekEvent = eventStore.event(withIdentifier: event.id) else {
            throw CalendarError.eventNotFound
        }
        
        guard ekEvent.calendar.allowsContentModifications else {
            throw CalendarError.calendarNotModifiable
        }
        
        ekEvent.title = event.title
        ekEvent.startDate = event.startDate
        ekEvent.endDate = event.endDate
        ekEvent.isAllDay = event.isAllDay
        ekEvent.location = event.location
        ekEvent.notes = event.notes
        ekEvent.url = event.url
        
        do {
            try eventStore.save(ekEvent, span: .thisEvent, commit: true)
            refreshEvents()
        } catch {
            throw CalendarError.catchError(error)
        }
    }
    
    func deleteEvent(withId eventId: String) async throws {
        guard authorizationStatus == .fullAccess else {
            throw CalendarError.noPermission
        }
        
        guard let ekEvent = eventStore.event(withIdentifier: eventId) else {
            throw CalendarError.eventNotFound
        }
        
        guard ekEvent.calendar.allowsContentModifications else {
            throw CalendarError.calendarNotModifiable
        }
        
        do {
            try eventStore.remove(ekEvent, span: .thisEvent, commit: true)
            refreshEvents()
        } catch {
            throw CalendarError.catchError(error)
        }
    }
    
    // MARK: 私有辅助类
    
    private func subscribeToCalendarChanges() {
        NotificationCenter.default
            .publisher(for: .EKEventStoreChanged, object: eventStore)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                Task {
                    await self?.loadCalendarInfo()
                    self?.refreshEvents()
                }
            }
            .store(in: &cancellables)
    }
    
    func syncAuthorizationStatus() {
        authorizationStatus = EKEventStore.authorizationStatus(for: .event)
    }
    
    func requestAccessIfNeeded() async {
        syncAuthorizationStatus()
        
        guard authorizationStatus == .notDetermined else { return }
        
        do {
            let granted = try await eventStore.requestFullAccessToEvents()
            authorizationStatus = granted ? .fullAccess : .denied
        } catch {
            authorizationStatus = .denied
        }
    }
    func getDisplayName(participant: EKParticipant) -> String {
        let rawName = participant.name ?? ""
        if rawName.contains("@") {
            let components = rawName.components(separatedBy: "@")
            if let firstPart = components.first, !firstPart.isEmpty {
                return firstPart
            }
        }
        return rawName
    }
    private func getEventsByDate(from startDate: Date, to endDate: Date) -> [CalendarEvent] {
        let cacheKey = "\(startDate.timeIntervalSince1970)-\(endDate.timeIntervalSince1970)"
        if let cached = eventsCache[cacheKey], cached.day == calendar.startOfDay(for: Date()) {
            return cached.events
        }
        
        var calendarsToFetch: [EKCalendar]? = nil
        
        if let ids = getFilterCalendarIds() {
            let allCalendars = eventStore.calendars(for: .event)
            calendarsToFetch = allCalendars.filter { ids.contains($0.calendarIdentifier) }
        }
        if calendarsToFetch == nil || calendarsToFetch?.isEmpty == true {
            return []
        }
        
        let predicate = eventStore.predicateForEvents(withStart: startDate, end: endDate, calendars: calendarsToFetch)
        let ekEvents = eventStore.events(matching: predicate)
        
        let events = ekEvents.map { ekEvent in
            CalendarEvent(
                id: ekEvent.eventIdentifier,
                calendar_title: ekEvent.calendar.title,
                allowsModify: ekEvent.calendar.allowsContentModifications,
                title: ekEvent.title,
                location:ekEvent.location,
                isAllDay: ekEvent.isAllDay,
                startDate: ekEvent.startDate,
                endDate: ekEvent.endDate,
                color: CodableColor(color: Color(nsColor: ekEvent.calendar.color)),
                notes: ekEvent.notes,
                url: ekEvent.url,
                organizer: ekEvent.organizer.map { CalendarEventPerson(name: $0.name, url: $0.url) },
                attendees: ekEvent.attendees?
                    .map { participant in
                        let prettyName = getDisplayName(participant: participant)
                        return CalendarEventPerson(name: prettyName, url: participant.url)
                    }
                    .sorted { person1, person2 in
                        let name1 = person1.name ?? ""
                        let name2 = person2.name ?? ""
                        return name1.localizedCaseInsensitiveCompare(name2) == .orderedAscending
                    }
                ?? [],
                isFloating: ekEvent.timeZone == nil
            )
        }
        
        // 缓存事件数据
        eventsCache[cacheKey] = (calendar.startOfDay(for: Date()), events)
        return events
    }
    
    private func setFilterCalendarIds() {
        let selectedIDs = calendarInfos.filter { $0.isSelected }.map { $0.id }
        
        if let data = try? JSONEncoder().encode(selectedIDs) {
            SettingsManager.filterCalendar = data
        }
        
        refreshEvents()
    }
    
    private func getFilterCalendarIds() -> Set<String>? {
        if let decodedIDs = try? JSONDecoder().decode([String].self, from: SettingsManager.filterCalendar), !decodedIDs.isEmpty {
            return Set(decodedIDs)
        }
        return nil
    }
    
    private func groupEventsByDay(events: [CalendarEvent], systemCalendar: Calendar, within range: Range<Date>) -> [Date: [CalendarEvent]] {
        let calendar = self.calendar
        var groupedEvents: [Date: [CalendarEvent]] = [:]

        for event in events {
            let usesSystemCalendar = event.isAllDay || event.isFloating
            let eventCalendar = usesSystemCalendar ? systemCalendar : calendar
            let startDay = eventCalendar.startOfDay(for: event.startDate)
            var currentDay = startDay
            while currentDay < event.endDate || currentDay == startDay {
                let components = eventCalendar.dateComponents([.year, .month, .day], from: currentDay)
                let day = usesSystemCalendar ? calendar.date(from: components) : currentDay
                if let day, calendar.dateComponents([.year, .month, .day], from: day) == components {
                    if day >= range.upperBound { break }
                    if range.contains(day) {
                        groupedEvents[calendar.startOfDay(for: day), default: []].append(event)
                    }
                }
                guard let nextDay = eventCalendar.dateInterval(of: .day, for: currentDay)?.end else { break }
                currentDay = nextDay
            }
        }
        return groupedEvents
    }

    private func generateCalendarGrid(for date: Date, events: [Date: [CalendarEvent]], firstDayInWeek: Int, showWeekNumber: Bool) -> [CalendarDay] {
        let basicDays = CalendarGridHelper.generateBasicCalendarData(for: date, firstDayInWeek: firstDayInWeek, timeZone: timeZone)
        var newDays: [CalendarDay] = []
        
        for day in basicDays {
            let dayEvents = events[day.date] ?? []
            
            newDays.append(CalendarDay(
                is_today: day.isToday,
                is_currentMonth: day.isCurrentMonth,
                date: day.date,
                short_lunar: day.shortLunar,
                full_lunar: day.fullLunar,
                holidays: day.holidays,
                solar_term: day.solarTerm,
                offday: day.offday,
                events: dayEvents
            ))
        }
        
        var _newDays: [CalendarDay] = []
        if showWeekNumber {
            let day_groups = stride(from: 0, to: newDays.count, by: 7).map {
                Array(newDays[$0..<min($0 + 7, newDays.count)])
            }
            
            for group in day_groups {
                let weekNum = CalendarGridHelper.calculateWeekOfYear(for: group.first?.date, firstDayInWeek: firstDayInWeek, timeZone: timeZone)
                
                let weekItem = CalendarDay(is_weekNumber: true, weekNumber: weekNum)
                
                _newDays.append(weekItem)
                _newDays.append(contentsOf: group)
            }
        } else {
            _newDays = newDays
        }
        
        return _newDays
    }
}
