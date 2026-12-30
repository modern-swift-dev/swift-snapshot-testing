/// The identity of an object to diff or of an identifiable value, or `nil` when the value has none.
func identity(of value: Any) -> AnyHashable? {
    struct Identity: Hashable {
        let type: ObjectIdentifier
        let id: AnyHashable
    }
    func open<Value: Identifiable>(_ value: Value) -> AnyHashable {
        Identity(type: ObjectIdentifier(Value.self), id: value.id)
    }
    if let object = value as? any _CustomDiffObject {
        return object._objectIdentifier
    }
    return (value as? any Identifiable).map { open($0) }
}
