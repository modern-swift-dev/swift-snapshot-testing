#if os(iOS) || os(macOS) || os(tvOS)
    import SpriteKit
    #if os(macOS)
        import AppKit
    #else
        import UIKit
    #endif

    @MainActor extension View {
        /// Saves the size and position of this view.
        ///
        /// - Returns: A closure that restores them.
        func saveGeometry() -> @MainActor @Sendable () -> Void {
            let geometry = Geometry(self)
            let descendantGeometries = resizableDescendants.map(Geometry.init)
            // NB: On iOS, a scene that fills its view would only get its size back in the next layout.
            let scene = (self as? SKView)?.scene
            let sceneSize = scene?.size
            return {
                // NB: A view can't become smaller than zero together with its superview, so it would be too
                //     large when the superview gets its size back.
                let squeezedGeometries = descendantGeometries.filter { geometry in
                    sequence(first: geometry.view, next: \.superview)
                        .prefix { $0 !== self }
                        .contains(where: \.frame.isEmpty)
                }
                geometry.restore()
                squeezedGeometries.forEach { $0.restore() }
                if let scene, let sceneSize, scene.size != sceneSize {
                    scene.size = sceneSize
                }
            }
        }

        /// The views inside of this view that change their size together with it.
        private var resizableDescendants: [View] {
            guard autoresizesSubviews else {
                return []
            }
            return subviews
                .filter { $0.translatesAutoresizingMaskIntoConstraints && !$0.autoresizingMask.isEmpty && !$0.frame.isEmpty }
                .flatMap { [$0] + $0.resizableDescendants }
        }

        /// This view and the views inside of it, from the outside to the inside.
        var descendants: [View] {
            [self] + subviews.flatMap(\.descendants)
        }
    }

    /// The size and position of a view.
    @MainActor private struct Geometry {
        let view: View
        #if os(macOS)
            private let frame: CGRect
        #else
            private let size: CGSize
            private let center: CGPoint
            private let autoresizingMask: UIView.AutoresizingMask
        #endif

        init(_ view: View) {
            self.view = view
            #if os(macOS)
                frame = view.frame
            #else
                size = view.bounds.size
                center = view.center
                autoresizingMask = view.autoresizingMask
            #endif
        }

        func restore() {
            #if os(macOS)
                if view.frame != frame {
                    view.frame = frame
                }
            #else
                // NB: The origin of the bounds is how far a scroll view is scrolled, which UIKit adjusts
                //     together with the safe area.
                if view.bounds.size != size || view.center != center {
                    view.bounds.size = size
                    view.center = center
                }
                view.autoresizingMask = autoresizingMask
            #endif
        }
    }

    #if os(iOS) || os(tvOS)
        /// Saves where a view, its view controller and the view controllers inside of it are, to host them
        /// elsewhere.
        ///
        /// - Parameters:
        ///   - view: The view to snapshot, which is or will be inside of the view controller's view.
        ///   - viewController: The view controller to host. It becomes the parent of the view controllers
        ///     whose views are in `view`, and whose parent isn't.
        /// - Returns: A closure that puts them back, to call when they are no longer hosted.
        @MainActor func saveHierarchy(
            of view: UIView,
            in viewController: UIViewController
        ) -> @MainActor () -> Void {
            let restoreGeometry = view.saveGeometry()
            let restoreSuperview = view.saveSuperview()
            let restoreParent = viewController.saveParent()
            let appears = viewController.viewIfLoaded?.window?.isHidden == false
                && !viewController.parentForwardsAppearance
            let restoreChildren = view.childrenWithOutsideParent(hostedIn: viewController).map { child in
                let restoreParent = child.saveParent()
                let traits = child.parent?.overrideTraitCollection(forChild: child)
                viewController.addChild(child)
                viewController.setOverrideTraitCollection(traits, forChild: child)
                child.didMove(toParent: viewController)
                return restoreParent
            }
            return {
                restoreChildren.forEach { $0 {} }
                // NB: UIKit doesn't update the safe area of a view controller that doesn't appear.
                if appears {
                    viewController.beginAppearanceTransition(true, animated: false)
                }
                restoreGeometry()
                restoreParent(restoreSuperview)
                if appears {
                    viewController.endAppearanceTransition()
                }
            }
        }

        private extension UIView {
            /// The view controllers whose views are inside of this view, and whose parent isn't. UIKit can
            /// raise an exception when such a view moves to another window without the parent.
            func childrenWithOutsideParent(hostedIn viewController: UIViewController) -> [UIViewController] {
                descendants.compactMap(\.viewController).filter { child in
                    guard child !== viewController, let parent = child.parent else {
                        return false
                    }
                    return !sequence(first: parent, next: \.parent).contains {
                        $0 === viewController || $0.viewIfLoaded?.isDescendant(of: self) == true
                    }
                }
            }

            func saveSuperview() -> @MainActor () -> Void {
                guard let superview, let index = superview.subviews.firstIndex(of: self) else {
                    return { self.removeFromSuperview() }
                }
                if let effectView = superview as? UIVisualEffectView, effectView.contentView === self {
                    // NB: The view adds its content view again when something accesses it, and doesn't allow
                    //     others to do so.
                    return { _ = effectView.contentView }
                }
                let stackView = superview as? UIStackView
                let arrangedIndex = stackView?.arrangedSubviews.firstIndex(of: self)
                let spacing = stackView?.customSpacing(after: self)
                // NB: UIKit removes the constraints between this view and views outside of it. It creates
                //     its own constraints again.
                let constraints = sequence(first: superview, next: \.superview)
                    .flatMap(\.constraints)
                    .filter { !$0.isManagedByUIKit }
                return {
                    if let stackView, let arrangedIndex {
                        stackView.insertArrangedSubview(self, at: min(arrangedIndex, stackView.arrangedSubviews.count))
                        if let spacing {
                            stackView.setCustomSpacing(spacing, after: self)
                        }
                    }
                    superview.insertSubview(self, at: min(index, superview.subviews.count))
                    NSLayoutConstraint.activate(constraints.filter { !$0.isActive })
                }
            }
        }

        private extension NSLayoutConstraint {
            /// Whether UIKit creates this constraint, for example for an autoresizing mask or a stack view.
            var isManagedByUIKit: Bool {
                guard type(of: self) != NSLayoutConstraint.self else {
                    return identifier?.hasPrefix("UISV-") == true
                }
                return Bundle(for: type(of: self)).bundleIdentifier?.hasPrefix("com.apple.") == true
            }
        }

        extension UIView {
            /// The view controller whose view this is.
            var viewController: UIViewController? {
                // NB: SwiftUI has another responder between a view and its hosting controller.
                sequence(first: self as UIResponder, next: \.next)
                    .dropFirst()
                    .prefix { !($0 is UIView) }
                    .lazy
                    .compactMap { $0 as? UIViewController }
                    .first { $0.viewIfLoaded === self }
            }
        }

        extension UIViewController {
            /// Whether this view controller has a parent, is presented, or is the root of a window. UIKit
            /// only accepts its view in another place together with it.
            var isInHierarchy: Bool {
                parent != nil || presentingViewController != nil || viewIfLoaded?.window?.rootViewController === self
            }

            /// Whether the parent tells this view controller when its view returns to a visible window.
            fileprivate var parentForwardsAppearance: Bool {
                parent is UINavigationController || parent?.shouldAutomaticallyForwardAppearanceMethods == true
            }

            /// - Returns: A closure that puts this view controller back, and takes a closure that puts its
            ///   view back.
            fileprivate func saveParent() -> @MainActor (_ restoreView: @MainActor () -> Void) -> Void {
                switch parent {
                    case nil:
                        return { $0() }
                    case let parent as UINavigationController where parent.viewControllers.contains(self):
                        let viewControllers = parent.viewControllers
                        return { _ in parent.setViewControllers(viewControllers, animated: false) }
                    case let parent as UITabBarController where parent.viewControllers?.contains(self) == true:
                        let viewControllers = parent.viewControllers
                        let selectedViewController = parent.selectedViewController
                        return { restoreView in
                            parent.setViewControllers(viewControllers, animated: false)
                            parent.selectedViewController = selectedViewController
                            // NB: The tab bar controller doesn't do this when it isn't in a window.
                            if self.view.superview == nil {
                                restoreView()
                            }
                        }
                    case let parent?:
                        // NB: The child goes to the end of the children. Moving the others back to their places
                        //     would tell them that they have a new parent.
                        let traits = parent.overrideTraitCollection(forChild: self)
                        return { restoreView in
                            parent.addChild(self)
                            restoreView()
                            parent.setOverrideTraitCollection(traits, forChild: self)
                            self.didMove(toParent: parent)
                        }
                }
            }
        }
    #endif
#endif
