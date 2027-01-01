import LiftCore
import SwiftUI

/// The four kinds of a set, as the workout screen calls them.
enum SetKind: String, CaseIterable, Identifiable {
    case warmup, normal, drop, failure

    var id: String { rawValue }

    var type: SetType {
        switch self {
        case .warmup: .warmup
        case .normal: .working
        case .drop: .drop
        case .failure: .failure
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .warmup: LocalizedStringResource("Warm-up", comment: "Kind of a set")
        case .normal: LocalizedStringResource("Normal", comment: "Kind of a set")
        case .drop: LocalizedStringResource("Drop set", comment: "Kind of a set")
        case .failure: LocalizedStringResource("To failure", comment: "Kind of a set")
        }
    }
}
