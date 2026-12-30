import ActivityKit
import Foundation

struct BrewActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var origin: Date
        var paused: Int?
        var action: String
        var target: Int
        var until: Date
    }
    var recipe: String
    var sessionID: UUID
}
