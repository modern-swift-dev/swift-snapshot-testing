#if os(iOS) || os(tvOS)
    import UIKit

    extension UITraitCollection {
        /// Merges system and custom traits. A later collection wins over an earlier one for every trait
        /// that it sets, except for the system traits that `UITraitCollection(traitsFrom:)` takes from the
        /// first collection only. UIKit does not tell a trait set to its default value apart from an unset
        /// one.
        static func merging(_ traitCollections: [UITraitCollection]) -> UITraitCollection {
            let unspecified = UITraitCollection()
            let keptFromTheFirst = Set(traitsKeptFromTheFirst.map { ObjectIdentifier($0) })
            // NB: Start from the first collection, which keeps all of its traits, and add the later ones.
            return traitCollections.dropFirst().reduce(traitCollections.first ?? unspecified) { merged, later in
                merged.modifyingTraits { mutableTraits in
                    for trait in later.changedTraits(from: unspecified)
                        where !keptFromTheFirst.contains(ObjectIdentifier(trait)) {
                        // NB: The generic copy loses the typesetting language.
                        if ObjectIdentifier(trait) == ObjectIdentifier(UITraitTypesettingLanguage.self) {
                            mutableTraits.typesettingLanguage = later.typesettingLanguage
                        } else {
                            copyTrait(trait, from: later, to: &mutableTraits)
                        }
                    }
                }
            }
        }

        private static var traitsKeptFromTheFirst: [UITrait] {
            var traits: [UITrait] = []
            if #available(iOS 26.0, tvOS 26.0, *) {
                traits.append(UITraitSplitViewControllerLayoutEnvironment.self)
            }
            if #available(iOS 27.0, tvOS 27.0, *) {
                traits.append(UITraitSystemPrefersReducedResourceUsage.self)
            }
            return traits
        }
    }

    // NB: `UIMutableTraits` chooses how a trait is stored from its value type, at compile time, and traps
    //     when the trait is accessed any other way. A trait that is only known at run time is therefore
    //     copied by the first type below whose constraints its value type satisfies. There is one type for
    //     each subscript of `UIMutableTraits`, except for those of the underscored
    //     `_UICustomRawRepresentableTraitDefinition`.
    private func copyTrait<Trait: UITraitDefinition>(
        _: Trait.Type,
        from traits: UITraitCollection,
        to mutableTraits: inout any UIMutableTraits
    ) {
        let candidates: [Any.Type] = [
            CGFloatTrait<Trait>.self,
            OptionalCGFloatTrait<Trait>.self,
            DoubleTrait<Trait>.self,
            OptionalDoubleTrait<Trait>.self,
            IntTrait<Trait>.self,
            OptionalIntTrait<Trait>.self,
            BoolTrait<Trait>.self,
            CGFloatRawTrait<Trait>.self,
            DoubleRawTrait<Trait>.self,
            IntRawTrait<Trait>.self,
            RawTrait<Trait>.self
        ]
        let copier = candidates.lazy.compactMap { $0 as? any TraitCopying.Type }.first ?? ObjectTrait<Trait>.self
        copier.copy(from: traits, to: &mutableTraits)
    }

    private protocol TraitCopying {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits)
    }

    private enum ObjectTrait<Trait: UITraitDefinition>: TraitCopying {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }

    private enum CGFloatTrait<Trait: UITraitDefinition> {}

    extension CGFloatTrait: TraitCopying where Trait.Value == CGFloat {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }

    private enum OptionalCGFloatTrait<Trait: UITraitDefinition> {}

    extension OptionalCGFloatTrait: TraitCopying where Trait.Value == CGFloat? {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }

    private enum DoubleTrait<Trait: UITraitDefinition> {}

    extension DoubleTrait: TraitCopying where Trait.Value == Double {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }

    private enum OptionalDoubleTrait<Trait: UITraitDefinition> {}

    extension OptionalDoubleTrait: TraitCopying where Trait.Value == Double? {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }

    private enum IntTrait<Trait: UITraitDefinition> {}

    extension IntTrait: TraitCopying where Trait.Value == Int {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }

    private enum OptionalIntTrait<Trait: UITraitDefinition> {}

    extension OptionalIntTrait: TraitCopying where Trait.Value == Int? {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }

    private enum BoolTrait<Trait: UITraitDefinition> {}

    extension BoolTrait: TraitCopying where Trait.Value == Bool {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }

    private enum RawTrait<Trait: UITraitDefinition> {}

    extension RawTrait: TraitCopying where Trait.Value: RawRepresentable {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }

    private enum CGFloatRawTrait<Trait: UITraitDefinition> {}

    extension CGFloatRawTrait: TraitCopying
        where Trait.Value: RawRepresentable, Trait.Value.RawValue == CGFloat {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }

    private enum DoubleRawTrait<Trait: UITraitDefinition> {}

    extension DoubleRawTrait: TraitCopying
        where Trait.Value: RawRepresentable, Trait.Value.RawValue == Double {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }

    private enum IntRawTrait<Trait: UITraitDefinition> {}

    extension IntRawTrait: TraitCopying where Trait.Value: RawRepresentable, Trait.Value.RawValue == Int {
        static func copy(from traits: UITraitCollection, to mutableTraits: inout any UIMutableTraits) {
            mutableTraits[Trait.self] = traits[Trait.self]
        }
    }
#endif
