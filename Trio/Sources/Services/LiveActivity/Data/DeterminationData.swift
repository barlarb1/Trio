import Foundation

struct DeterminationData {
    let cob: Int
    let tdd: Decimal
    let target: Decimal
    let date: Date?
    let minForecast: [Int]
    let maxForecast: [Int]
    let forecastLines: [(type: String, values: [Int])]
}

/// Insulin on board at one loop cycle.
struct IOBHistoryPoint {
    let date: Date
    let iob: Decimal
}
