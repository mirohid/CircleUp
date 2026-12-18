import Foundation

/// Lets a multi-step flow share one view model across pushed routes without Core knowing the type.
/// Equality/hash use object identity, so two pushes of the same flow compare equal.
struct FlowRef: Hashable {
    let object: AnyObject
    init(_ object: AnyObject) { self.object = object }
    static func == (l: FlowRef, r: FlowRef) -> Bool { l.object === r.object }
    func hash(into h: inout Hasher) { h.combine(ObjectIdentifier(object)) }
    func resolve<T: AnyObject>(_ type: T.Type) -> T? { object as? T }
}
