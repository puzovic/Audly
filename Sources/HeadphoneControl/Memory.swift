import Foundation
import HeadphoneLink

package enum Finish: String, CaseIterable, Sendable {
    case black, silver, blue, pink, sandstone, olive

    init?(code: UInt8) {
        switch code & 0x0F {
        case 1: self = .black
        case 2, 3: self = .silver
        case 5, 14: self = .blue
        case 4, 6: self = .pink
        case 7, 10, 11, 12, 13: self = .sandstone
        case 8, 9: self = .olive
        default: return nil
        }
    }
}

@MainActor
package protocol Memory: AnyObject {
    var model: Model? { get set }
    var finish: Finish? { get set }
}

package final class SavedMemory: Memory {
    private let defaults = UserDefaults.standard

    package init() {}

    package var model: Model? {
        get { defaults.string(forKey: "model").map(Model.init) }
        set { defaults.set(newValue?.name, forKey: "model") }
    }

    package var finish: Finish? {
        get { defaults.string(forKey: "finish").flatMap(Finish.init) }
        set { defaults.set(newValue?.rawValue, forKey: "finish") }
    }
}
