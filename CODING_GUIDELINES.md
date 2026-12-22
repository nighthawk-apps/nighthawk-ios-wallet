# Coding Guidelines

Your contributions are very welcome, however we'd like you to please follow our coding guidelines. We've created them to be able to have a base structure that enable our maintainer to evaluate and review all contributions equally.

Some rules are being enforced by SwiftLint. Please look at [SwiftLint guidelines](SWIFTLINT.md) for more information.

# Creating new files
[CODE_STRUCTURE.md](CODE_STRUCTURE.md) shows what a feature looks like. The templates in `xctemplates` are for TCA before version 1.0 and no longer compile.

# Type definition structure

When defining new type or modifying an existing one, please follow the convention below:

````
Type
-nested types
-static properties
-constants
-variables
-computed properties
-init methods
-instance methods

# extension for static functions (optional)
# private extension for private functions (optional)
# extension for Type conformances to individual protocols (not optional)

(# denotes the usage of a mandatory pragma mark)
````