//
//  OffdayHelper.swift
//  MacCalendar
//
//  Created by ruihelin on 2025/12/12.
//

import Foundation

public class OffdayHelper {
    private static var cache: [Int: [String: Bool]] = [:]
    public static func checkOffdayStatus(for date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> Bool? {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year, let month = components.month, let day = components.day else { return nil }
        
        if cache[year] == nil {
            let fileName = "\(year)"
            
            // 优先尝试从 data 目录读取
            var targetURL: URL? = Bundle.main.url(forResource: fileName, withExtension: "json", subdirectory: "data")
            
            // 尝试从资源根目录读取
            if targetURL == nil {
                targetURL = Bundle.main.url(forResource: fileName, withExtension: "json")
            }
            
            guard let fileURL = targetURL,
                  let data = try? Data(contentsOf: fileURL),
                  let decoded = try? JSONDecoder().decode(OffdayDataResponse.self, from: data) else {
                return nil
            }
            
            var index: [String: Bool] = [:]
            index.reserveCapacity(decoded.days.count)
            for item in decoded.days {
                index[item.date] = item.isOffDay
            }
            cache[year] = index
        }
        
        let dateString = String(format: "%04d-%02d-%02d", year, month, day)
        return cache[year]?[dateString]
    }
}
