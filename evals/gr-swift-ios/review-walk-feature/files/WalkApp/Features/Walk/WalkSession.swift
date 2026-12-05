import Foundation
import SwiftData

@Model
final class WalkSession {
    var id: String
    var petName: String
    var distance: Double
    var startedAt: Date
    var status: String

    init(id: String, petName: String, distance: Double = 0, startedAt: Date = .now, status: String = "active") {
        self.id = id
        self.petName = petName
        self.distance = distance
        self.startedAt = startedAt
        self.status = status
    }
}

enum WalkState {
    case idle
    case walking
    case paused
    case finished
}

struct WalkSummaryDTO: Decodable {
    let id: String
    let distance: Double
    let calories: Int
}
