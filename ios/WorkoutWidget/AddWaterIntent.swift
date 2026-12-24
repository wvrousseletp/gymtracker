import AppIntents
import WidgetKit
import Foundation

@available(iOS 16.0, macOS 13.0, watchOS 9.0, *)
struct AddWaterIntent: AppIntent {
    static var title: LocalizedStringResource = "Adicionar Água"
    
    @Parameter(title: "Quantidade")
    var amount: Int
    
    init() {}
    
    init(amount: Int) {
        self.amount = amount
    }
    
    func perform() async throws -> some IntentResult {
        let sharedDefaults = UserDefaults(suiteName: "group.com.vicente.losmooscles")
        let now = Date()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        let todayStr = formatter.string(from: now)
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)

        let savedDate = sharedDefaults?.string(forKey: "waterIntakeDate")
            ?? sharedDefaults?.string(forKey: "cached_water_date")
            ?? ""
        let baseWater: Int
        if savedDate == todayStr {
            let stored = sharedDefaults?.integer(forKey: "waterIntakeCurrent") ?? 0
            baseWater = stored > 0 ? stored : (sharedDefaults?.integer(forKey: "cached_water_intake") ?? 0)
        } else {
            baseWater = 0
        }
        let updatedWater = max(0, baseWater + amount)

        let savedDeltaDate = sharedDefaults?.string(forKey: "waterPendingDeltaDate") ?? ""
        let existingDelta = (savedDeltaDate == todayStr)
            ? (sharedDefaults?.integer(forKey: "waterPendingDelta") ?? 0)
            : 0
        let newPendingDelta = existingDelta + amount

        sharedDefaults?.set(updatedWater, forKey: "waterIntakeCurrent")
        sharedDefaults?.set(updatedWater, forKey: "cached_water_intake")
        sharedDefaults?.set(todayStr, forKey: "waterIntakeDate")
        sharedDefaults?.set(todayStr, forKey: "cached_water_date")
        sharedDefaults?.set(nowMs, forKey: "waterUpdatedAtMs")
        sharedDefaults?.set(newPendingDelta, forKey: "waterPendingDelta")
        sharedDefaults?.set(todayStr, forKey: "waterPendingDeltaDate")
        sharedDefaults?.set("widget", forKey: "waterLastSource")
        sharedDefaults?.synchronize()

        // Allow cfprefsd a moment to flush before requesting a single reload for all widgets
        try? await Task.sleep(nanoseconds: 150_000_000)
        await MainActor.run {
            WidgetCenter.shared.reloadAllTimelines()
        }

        return .result()
    }
}
