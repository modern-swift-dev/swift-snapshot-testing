import Foundation

extension AnyKeyPath: CustomDumpStringConvertible {
    /// The key path's `debugDescription`, such as `\String.count`. On OS versions that lack it, the
    /// key path type with its root and value types.
    public var customDumpDescription: String {
        if #available(macOS 13.3, iOS 16.4, watchOS 9.4, tvOS 16.4, *) {
            return self.debugDescription
        }
        return """
        \(typeName(Self.self))<\
        \(typeName(Self.rootType, genericsAbbreviated: false)), \
        \(typeName(Self.valueType, genericsAbbreviated: false))>
        """
    }
}
