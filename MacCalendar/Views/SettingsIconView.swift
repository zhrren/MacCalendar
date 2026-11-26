//
//  SettingsIconView.swift
//  MacCalendar
//
//  Created by ruihelin on 2025/10/6.
//

import SwiftUI

struct SettingsIconView: View {
    @AppStorage("displayMode", store: SettingsManager.sharedDefaults) private var displayMode: DisplayMode = SettingsManager.displayMode
    @AppStorage("customIconOption", store: SettingsManager.sharedDefaults) private var customIconOption: IconDisplayOption = SettingsManager.customIconOption
    @AppStorage("customFormatString", store: SettingsManager.sharedDefaults) private var customFormatString: String = SettingsManager.customFormatString
    @AppStorage("enableDoubleLine", store: SettingsManager.sharedDefaults) private var enableDoubleLine: Bool = SettingsManager.enableDoubleLine
    @AppStorage("doubleLineTopFormat", store: SettingsManager.sharedDefaults) private var doubleLineTopFormat: String = SettingsManager.doubleLineTopFormat
    @AppStorage("doubleLineBottomFormat", store: SettingsManager.sharedDefaults) private var doubleLineBottomFormat: String = SettingsManager.doubleLineBottomFormat
    @AppStorage("firstDayInWeek", store: SettingsManager.sharedDefaults) private var firstDayInWeek: FirstDayInWeek = SettingsManager.firstDayInWeek
    @AppStorage("showWeekNumber", store: SettingsManager.sharedDefaults) private var showWeekNumber: Bool = SettingsManager.showWeekNumber
    @AppStorage("showDaysIndicator", store: SettingsManager.sharedDefaults) private var showDaysIndicator: Bool = SettingsManager.showDaysIndicator
    @AppStorage("appearanceMode", store: SettingsManager.sharedDefaults) private var appearanceMode: AppearanceMode = SettingsManager.appearanceMode
    @AppStorage("customFormatLocale", store: SettingsManager.sharedDefaults) private var customFormatLocale: FormatLocale = SettingsManager.customFormatLocale
    @AppStorage("displayTimeZoneIdentifier", store: SettingsManager.sharedDefaults) private var displayTimeZoneIdentifier = ""
    @State private var isTimeZonePickerPresented = false

    private var timeZonePickerButton: some View {
        Button {
            isTimeZonePickerPresented.toggle()
        } label: {
            HStack(spacing: 6) {
                Text(DisplayTimeZonePicker.label(for: displayTimeZoneIdentifier))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel("显示时区")
        .accessibilityValue(DisplayTimeZonePicker.label(for: displayTimeZoneIdentifier))
        .popover(isPresented: $isTimeZonePickerPresented, arrowEdge: .trailing) {
            DisplayTimeZonePicker(selection: $displayTimeZoneIdentifier) {
                isTimeZonePickerPresented = false
            }
        }
    }

    private var formatCodeHint: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("格式化代码参考: yyyy(年)，MM(月)，d(日)，dd(补零日)，ddd(序数日 1st)，E/EEE(星期缩写)，EEEE(星期全称)，HH(24时)，h(12时)，m(分)，s(秒)，a(上午/下午)，w(周数)，gy(干支年)，gm(干支月)，lm(农历月)，ld(农历日)")
            Text("格式语言选 English 显示 Nov 1 Sun 13:35:10；跟随系统在中文环境显示 11月 1 周日 13:35:10。")
        }
        .font(.caption)
        .foregroundColor(.secondary)
        .lineLimit(nil)
    }

    private var isCustomMode: Bool {
        switch displayMode {
        case .icon, .dateIcon, .custom:
            return true
        default:
            return false
        }
    }

    private var menuBarDisplayModeBinding: Binding<DisplayMode> {
        Binding(
            get: {
                switch displayMode {
                case .date: return .date
                case .time: return .time
                default: return .custom
                }
            },
            set: { newValue in
                displayMode = newValue
            }
        )
    }

    private var doubleLineBinding: Binding<Bool> {
        Binding(
            get: { enableDoubleLine },
            set: { newValue in
                enableDoubleLine = newValue
                if newValue {
                    displayMode = .custom
                }
            }
        )
    }

    private var customIconOptionBinding: Binding<IconDisplayOption> {
        Binding(
            get: { customIconOption },
            set: { newValue in
                customIconOption = newValue
                displayMode = .custom
            }
        )
    }

    var body: some View {
        Form {
            Section {
                Picker("外观模式", selection: $appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)

                LabeledContent("显示时区") {
                    timeZonePickerButton
                }

                Picker("菜单栏显示", selection: menuBarDisplayModeBinding) {
                    Text("日期").tag(DisplayMode.date)
                    Text("时间").tag(DisplayMode.time)
                    Text("自定义").tag(DisplayMode.custom)
                }
                .pickerStyle(.radioGroup)
            }

            if isCustomMode {
                Section {
                    Picker("格式语言", selection: $customFormatLocale) {
                        ForEach(FormatLocale.allCases) { locale in
                            Text(locale.displayName).tag(locale)
                        }
                    }
                    .pickerStyle(.radioGroup)

                    Toggle("双行显示", isOn: doubleLineBinding)
                    
                    if enableDoubleLine {
                        TextField("上行格式", text: $doubleLineTopFormat)
                        TextField("下行格式", text: $doubleLineBottomFormat)
                        
                        formatCodeHint
                    } else {
                        Picker("显示图标", selection: customIconOptionBinding) {
                            Text("默认图标").tag(IconDisplayOption.defaultIcon)
                            Text("动态图标").tag(IconDisplayOption.dynamicIcon)
                            Text("不显示").tag(IconDisplayOption.none)
                        }
                        .pickerStyle(.radioGroup)
                        
                        TextField("输入自定义格式", text: $customFormatString)
                        
                        formatCodeHint
                    }
                }
            }
            
            Section {
                Picker("周起始日", selection: $firstDayInWeek) {
                    ForEach(FirstDayInWeek.allCases) { day in
                        Text(day.rawValue).tag(day)
                    }
                }
                .pickerStyle(.radioGroup)
                
                Toggle("显示周数", isOn: $showWeekNumber)
                Toggle("显示天数指示器", isOn: $showDaysIndicator)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct DisplayTimeZonePicker: View {
    @Binding var selection: String
    let onSelect: () -> Void
    @State private var query = ""
    @FocusState private var isSearchFocused: Bool

    private static let zones: [(identifier: String, label: String)] = {
        // Unicode's VVV format supplies a localized exemplar city for an IANA zone.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "VVV"
        let referenceDate = Date()
        return (["UTC"] + TimeZone.knownTimeZoneIdentifiers)
            .map { identifier in
                formatter.timeZone = TimeZone(identifier: identifier)
                let city = formatter.string(from: referenceDate)
                let label = if identifier == "Asia/Shanghai" {
                    "上海（北京时间）"
                } else if city == "未知地点" || city.isEmpty {
                    identifier
                } else {
                    city
                }
                return (identifier: identifier, label: label)
            }
            .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }()

    static func label(for identifier: String) -> String {
        if let zone = zones.first(where: { $0.identifier == identifier }) {
            return zone.label
        }
        return TimeZone(identifier: identifier) == nil ? "跟随系统" : identifier
    }

    var body: some View {
        let searchText = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let showSystem = searchText.isEmpty || "跟随系统".localizedStandardContains(searchText)
        let matches = Self.zones.filter { zone in
            searchText.isEmpty || zone.label.localizedStandardContains(searchText)
                || zone.identifier.localizedStandardContains(searchText)
                || zone.identifier.replacingOccurrences(of: "_", with: " ").localizedStandardContains(searchText)
                || (zone.identifier == "Asia/Shanghai" && "Beijing".localizedStandardContains(searchText))
        }

        VStack(alignment: .leading, spacing: 8) {
            TextField("搜索城市或时区", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($isSearchFocused)

            List {
                if showSystem {
                    option(identifier: "", label: "跟随系统")
                }
                ForEach(matches, id: \.identifier) { zone in
                    option(identifier: zone.identifier, label: zone.label)
                }
                if !showSystem && matches.isEmpty {
                    Text("未找到时区")
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.plain)
        }
        .padding(12)
        .frame(width: 310, height: 300)
        .onAppear { isSearchFocused = true }
    }

    private func option(identifier: String, label: String) -> some View {
        Button {
            selection = identifier
            onSelect()
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(label)
                    if !identifier.isEmpty && identifier != label {
                        Text(identifier)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if selection == identifier {
                    Image(systemName: "checkmark")
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == identifier ? .isSelected : [])
    }
}
