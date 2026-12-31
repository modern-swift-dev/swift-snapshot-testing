#if os(macOS)
    import Cocoa

    typealias Image = NSImage
    typealias View = NSView
    typealias LayoutPriority = NSLayoutConstraint.Priority
    typealias LayoutGuide = NSLayoutGuide
#elseif os(iOS) || os(tvOS)
    import UIKit

    typealias Image = UIImage
    typealias View = UIView
    typealias LayoutPriority = UILayoutPriority
    typealias LayoutGuide = UILayoutGuide
#elseif os(watchOS)
    import UIKit

    typealias Image = UIImage
#endif
