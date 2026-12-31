#if os(macOS)
    import Cocoa

    typealias Image = NSImage
    typealias View = NSView
#elseif os(iOS) || os(tvOS)
    import UIKit

    typealias Image = UIImage
    typealias View = UIView
#elseif os(watchOS)
    import UIKit

    typealias Image = UIImage
#endif
