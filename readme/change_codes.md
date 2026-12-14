# Reasons for detected changes

dart-apitool has a set of rules it applies in order to detect (breaking) changes.
Those are often not clear at the first glance this is why this page tries to explain the different situations that lead to (breaking) changes and dart-apitool complaining about the selected version.

The general rule of thumb: If a change can break a user's code without the user changing something (but using semver) then we have a breaking change.
Therefore, we only consider changes in the public API of a package (meaning: things reachable without including stuff from the src directory).

The rules follow the official [Dart semantic versioning guide](https://dart.dev/tools/pub/semver-rules). Most importantly, a change has to be safe for *all* the ways external code can use a declaration: calling it, but also implementing, extending or mixing in the type that declares it. Dart 3 class modifiers (`base`, `interface`, `final`, `sealed`, `mixin class`) restrict those ways and are taken into account (see [Overridable members](#overridable-members)).

## Interfaces

Dart-apitool treats classes, interfaces (abstract classes), enums, mixins, and extension classes as interfaces.

### CI01

> An interface is removed

This is a breaking change because it is possible that a user of the library is using the interface. If the interface is removed, the user will get a compile error.

### CI02

> An interface is added

Adding a new interface is an API change but a non-breaking one.

### CI03

> An interface is renamed

dart-apitool is treating this as removal of the old interface and addition of the new interface. So a breaking change (remove) and a non-breaking change (add).

### CI04

> Supertype added

Adding a supertype extends the API of the interface and therefore is a non-breaking change.

### CI05

> Supertype removed

Removing a supertype potentially reduces the API of an interface and therefore is a breaking change.

### CI06

> The type parameters of an interface are changed (generic)

This is a breaking change because it is possible that a user of the library is using the interface. If the type parameters are changed, the user will get a compile error.
This is a very generic error message that gets used if the name of the type parameters are ignored (number of type parameters changed).

### CI07

> Type parameter added

A type parameter has been added to the interface. This is a breaking change.

### CI08

> Type parameter removed

A type parameter has been removed from the interface. This is a breaking change.

### CI09

> The deprecated status of an interface is changed

This is a non-breaking change.

### CI10

> The experimental status of an interface is changed

If the flag got removed then this change is non-breaking. Adding an experimental flag is considered a breaking change.

### CI11

> The sealed status of an interface is changed

Adding `sealed` is a breaking change. Removing `sealed` is breaking as well, because users may rely on switches over the subtypes being exhaustive. The only exception is a sealed type that already had non-public subtypes: users could never switch over it exhaustively, so removing `sealed` is non-breaking.

### CI12

> Supertype changed

A supertype of an interface changed. dart_apitool tries to differentiate "change" from "remove" (CI05) and "add" (CI04) where possible.

### CI13

> Class modifiers / kind changed

The kind of the declaration (class, mixin, enum, extension, extension type) or its Dart 3 class modifiers (`base`, `interface`, `final`, `mixin class`) changed.
Changing the kind is always breaking. A modifier change is breaking if it takes away a capability users had (implementing, extending or mixing in the type, e.g. adding `final`, `base` or `interface` or dropping `mixin`). A change that only adds capabilities is non-breaking (minor).

### CI14

> Abstract modifier changed

Making a class `abstract` is breaking if it still declares a public constructor (users could call a generative constructor). Removing `abstract` is non-breaking (minor).

### CI15

> Sealed subtypes changed

Adding a public subtype to a `sealed` type breaks exhaustive switches and is therefore breaking. This is not the case if the sealed type already had non-public subtypes (users could not switch exhaustively anyway). Removing a subtype is reported as non-breaking here (the removal itself is reported as CI01).

### CI16

> Mixin superclass constraint added

Adding a superclass constraint (`on` clause) to a mixin is breaking, as existing applications of the mixin might no longer satisfy it.

### CI17

> Extended type changed

The `on` type of an extension changed. Widening it (e.g. `int` → `num`) is non-breaking (minor). Narrowing it or changing it to an unrelated type is breaking.

### CI18

> Type parameter bound changed

Adding or tightening a bound of a type parameter is breaking. Loosening or removing a bound is non-breaking (minor), unless the type parameter belongs to an overridable member: then any bound change is breaking because existing overrides no longer match.

## Type aliases

### CT01

> Type alias removed

This is a breaking change.

### CT02

> Type alias added

This is a non-breaking change.

### CT03

> Aliased type changed

Changing the type a `typedef` refers to is a breaking change.

### CT04

> Type alias replaced by interface (or vice versa)

Replacing a class with a `typedef` pointing to another class (and the other way around, replacing a `typedef` to a private class by a class with that name) is non-breaking if the resulting type keeps the API. dart_apitool compares the APIs of both types and reports differences as usual. Replacing a function type alias by a class (or vice versa) is breaking.

### CT05

> Type alias deprecated status changed

This is a non-breaking change.

### CT06

> Type alias experimental status changed

If the flag got removed then this change is non-breaking. Adding an experimental flag is considered a breaking change.

## Executables
Executables are constructors, methods, and functions. They are all treated the same way.

### CE01

> Executable parameter(s) are removed

Removing a parameter of an executable is always a breaking change as a library user might be using the parameter.

### CE02

> Executable parameter(s) are added

Adding a required parameter is always breaking.
Adding an optional parameter is non-breaking, unless the executable is an overridable member (see [Overridable members](#overridable-members)): existing overrides don't have the new parameter and stop compiling, so the change is breaking.

### CE03

> Executable parameter(s) are renamed

dart-apitool tries to detect renames (by using type / order of parameters). If it can detect a renaming then it depends on the fact if the parameter is named or not.
If a renaming of a named parameter is detected, then this change is breaking. A renaming of a positional parameter is not breaking.

### CE04

> Executable parameters are reordered

That's a tricky one. Dart-apitool tries to match the old and the new parameters based on name and type to try to follow the reordering. If a reordering happened with named parameters and dart-apitool is able to match them then we have a non-breaking change. If it has (or dart-apitool thinks that it has) any effect on the user's code then we have a breaking change.

### CE05

> Executable parameter requiredness is changed

Making a parameter required is a breaking change. Making a parameter optional is non-breaking, unless the executable is an overridable member (overrides would have to change their signature).

### CE06

> Executable parameter deprecated status changed

This is a non-breaking change.

### CE07

> Executable parameter named status changed

This is a breaking change.

### CE08

> Executable parameter type is changed

This change is considered breaking if the new type of the parameter is narrower than or completely unrelated to the old type.
If the new type is wider (like making it nullable or using a supertype) then the change is non-breaking.
For overridable members (see [Overridable members](#overridable-members)) any change of the parameter type is breaking, as existing overrides would no longer be valid.

### CE09

> Executable return type is changed

Narrowing the return type (e.g. `num` → `int`, `int?` → `int`, `void` → `T`, `T` → `Never`) is non-breaking (minor) for executables that can't be overridden.
Widening the return type, changing it to an unrelated type, changing it *to* `void` or changing it *from* `dynamic` to anything else is breaking.
This only applies to the return type itself: `dynamic` nested in type arguments (e.g. `Map<String, dynamic>` → `Map<String, Object?>`) is treated like `Object?`, so tightening it is non-breaking (minor). Strictly speaking, callers relying on dynamic invocations on the elements might be affected, but such changes are common when cleaning up loosely typed (e.g. JSON) APIs and are deliberately not reported as breaking.
For overridable members (see [Overridable members](#overridable-members)) any change of the return type is breaking.

### CE10

> Executable is removed

This is always a breaking change.

### CE11

> Executable is added

Adding a static member, a constructor or a top-level function is non-breaking. Adding an instance member is breaking if the declaring type can be implemented by other packages (or extended/mixed in while being abstract), as those implementations no longer satisfy the interface. See [Overridable members](#overridable-members).

Adding a type parameter to a previously non-generic function or non-overridable method is non-breaking (minor) as long as type inference produces the old signature (reported as CI06/CI07).

### CE12

> Executable is renamed

This is treated as removal of the old executable and addition of the new one. So a breaking change (remove) and a (non-)breaking change (add).

### CE13

> The deprecated status of an executable is changed

This is a non-breaking change.

### CE14

> The declaration of an executable changed from/to non-static/static

This is a breaking change.

### CE15

> The experimental status of an executable is changed

If the flag got removed then this change is non-breaking. Adding an experimental flag is considered a breaking change.

### CE16

> Executable parameter experimental status is changed

If the flag got removed then this change is non-breaking. Adding an experimental flag is considered a breaking change.

### CE17

> Executable parameter default value is changed

Changing the default value of an optional parameter is a non-breaking change that requires a minor version bump: callers still compile, but callers omitting the parameter will observe different behavior.

Default values that reference non-public declarations (e.g. `const _Impl()`) cannot be represented and are treated like a missing default. Changing such a default to another non-representable value is not detected, and the message shows `<none or not representable>` for it.

## Fields

### CF01

> Field is removed

This is always a breaking change.

### CF02

> Field added

Adding a static or `const` field is non-breaking. Adding an instance field (getter/setter) follows the same rules as adding an instance method (see CE11).
Adding an enum value is breaking, because switches over the enum are no longer exhaustive.

### CF03

> Field deprecated status changed

This is a non-breaking change.

### CF04

> Field type changed

For fields that can't be overridden, the type of a read-only field (getter) may be narrowed and the type of a write-only field (setter) may be widened without breaking users. Every other type change is breaking.
For overridable members (see [Overridable members](#overridable-members)) any type change is breaking.

### CF05

> Field declaration changed from/to non-static/static

This is a breaking change.

### CF06

> Field experimental status changed

If the flag got removed then this change is non-breaking. Adding an experimental flag is considered a breaking change.

### CF07

> Field readability changed

The fact that a field can be read changed.
If it is not readable anymore then this is a breaking change.
If it is now readable then this is a non-breaking change, unless the declaring type can be implemented by other packages (implementations would miss the new getter).

### CF08

> Field writability changed

The fact that a field can be written to, changed.
If it is not writable anymore then this is a breaking change.
If it is now writable then this is a non-breaking change, unless the declaring type can be implemented by other packages (implementations would miss the new setter).

### CF09

> Field constant value changed

Changing the value of a `const` field is a non-breaking change that requires a minor version bump: callers still compile, but observe a different value.

Constant values that reference non-public declarations (e.g. `const _Impl()`) cannot be represented and are shown as `<not representable>`. Changing such a value to another non-representable value is not detected.

### CF10

> Field const modifier changed

Removing `const` from a field is a breaking change, as the field can no longer be used in const contexts (const expressions, default values, annotations, switch cases). Making a non-const field `const` is non-breaking (minor).

## Entry points

Entry points are the imports that lead to this type being usable. Any change in those entry points is an API change.

### CP01

> New entry point

Means a type is accessible through an additional entry point. Non-breaking change

### CP02

> Entry point removed

Means a type is no longer accessible through an entry point. This is a breaking change as it can break users code

## Dependencies

### CD01

> A dependency is added

Adding a dependency is non-breaking. If the dependency is exposed in the public API of the package, the change requires a minor version bump, otherwise a patch version bump is enough.

### CD02

> A dependency is removed

This is a non-breaking change. The user's code might rely on that dependency transitively, but this is bad practice anyway ;)

### CD03

> A dependency version is changed

If the dependency is exposed in the public API of the package (one of its types appears in the public API) and the new version range doesn't overlap the old one (e.g. a major upgrade), then the change is breaking.
In all other cases the change is non-breaking and only requires a patch level version bump.

## Platform

Changes to the platform and its constraints are breaking if they are stricter than before. This means if the user's code is not compatible with the new constraints then the user's code will not build.

### CPI01

> iOS platform added

Platform got added. This is a breaking change.

### CPI02

> iOS platform removed

Platform got removed. This is a breaking change.

### CPI03

> iOS platform constraint changed

The version of the iOS platform constraint changed. This is a breaking change if the new constraint is stricter than the old one.

### CPA01

> Android platform added

Platform got added. This is a breaking change.

### CPA02

> Android platform removed

Platform got removed. This is a breaking change.

### CPA03

> Android platform min SDK version added

Min SDK Version for Android got added. This is a breaking change.

### CPA04

> Android platform min SDK version removed

Min SDK Version for Android got removed. This is a non-breaking change.

### CPA05

> Android platform min SDK version changed

Min SDK Version for Android got changed. This is a breaking change if the new constraint is stricter than the old one.

### CPA06

> Android platform target SDK version added

Target SDK Version for Android got added. This is a breaking change.

### CPA07

> Android platform target SDK version removed

Target SDK Version for Android got removed. This is a non-breaking change.

### CPA08

> Android platform target SDK version changed

Target SDK Version for Android got changed. This is a breaking change if the new constraint is stricter than the old one.

### CPA09

> Android platform compile SDK version added

Compile SDK Version for Android got added. This is a breaking change.

### CPA10

> Android platform compile SDK version removed

Compile SDK Version for Android got removed. This is a non-breaking change.

### CPA11

> Android platform compile SDK version changed

Compile SDK Version for Android got changed. This is a breaking change if the new constraint is stricter than the old one.

## SDK constraints

### CSDK01

> SDK Type changed

This is a breaking change. (e.g. Dart → Flutter)

### CSDK02

> Min SDK version got raised

Raising the minimum SDK version requires a minor version bump.
Crossing a major SDK version changes the default language version of the package. When moving from Dart 2 to Dart 3, classes can no longer be used as mixins unless they are declared as `mixin class`. If the old version contained classes that could be used as mixins (classes without declared constructors) and the new version doesn't allow mixing them in, the change is breaking. The affected classes are listed in the message.

## Overridable members

Following the Dart semantic versioning guide, dart_apitool assumes that every public type that *can* be implemented, extended or mixed in by other packages *is* implemented, extended or mixed in by someone. This has two consequences:

- **Adding instance members** (methods, getters, setters, fields) is breaking for types that can be implemented (classes and mixins without `base`, `final` or `sealed`) and for abstract types that can be extended or mixed in. Adding members to `final` classes, enums, extensions and extension types, and adding concrete members to non-abstract `base` classes is non-breaking. For `sealed` types the rule is derived from their public subtypes.
- **Changing the signature of overridable instance members** (members of types that can be implemented, extended or mixed in) is breaking in either direction: adding optional parameters, making parameters optional, widening parameter types and narrowing return types all break existing overrides.

Members of `final` classes, enums, extensions and extension types, as well as static members, constructors and top-level functions, are only checked from a caller's point of view.

Private classes that show up in the public API (e.g. as return types) can't be named, implemented, extended or constructed by other packages, unless a public `typedef` refers to them. Their members are therefore only checked from a caller's point of view and changes to their constructors are non-breaking.

Because the analysis can't see whether individual members are abstract, adding any member to an abstract `base` class or a `base` mixin is treated as breaking.

The `--ignore-requiredness` option switches back to the caller-only view for all members: it ignores that other packages might implement, extend or mix in types.
