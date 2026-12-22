# Code structure

The app uses [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture) (TCA). [docs/Architecture.md](docs/Architecture.md) shows how the parts fit together; this page is about writing a feature.

## Where code goes

| Folder in `modules/Sources` | What belongs there |
|---|---|
| `Features/<Name>` | A screen or flow, with its business logic |
| `UIComponents` | Reusable views such as buttons, text fields and chips. Anything that could be used twice, even if it is used once today |
| `Dependencies/<Name>` | A client that reducers reach through `@Dependency`, so that tests can replace it |
| `Models` | Data shared by several features |
| `Utils` | Extensions and helpers |
| `Generated` | SwiftGen output. Edit the `.strings` files and asset catalogues, not `L10n.swift` or `Assets.swift` |

Every folder is a target in `modules/Package.swift`. A new one needs an entry there.

## A feature

`Features/Receive` is a short example. A feature has a reducer in `<Name>.swift` and a view in `<Name>View.swift`:

```swift
@Reducer
public struct Receive {
    @ObservableState
    public struct State: Equatable {
        public init() {}
    }

    public enum Action: Equatable {
        case closeButtonTapped
        case delegate(Delegate)

        public enum Delegate: Equatable {
            case showAddresses
        }
    }

    @Dependency(\.sdkSynchronizer) var sdkSynchronizer

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .closeButtonTapped, .delegate:
                return .none
            }
        }
    }
}
```

```swift
public struct ReceiveView: View {
    @Bindable var store: StoreOf<Receive>
}
```

- Name actions after what happened (`closeButtonTapped`), not after what to do.
- Switch over actions without a `default`, so that the compiler finds a missing case.
- A child tells its parent something through `.delegate`. The parent does not react to other child actions.
- Present screens with `@Presents`, and push them with a `StackState` path.
- Split a large reducer by topic into `<Name>+<Topic>.swift`, as `Features/Home/Chat` does.
- Work that waits, and every call into the native library, belongs in `.run`.

## Dependencies

| File | Contents |
|---|---|
| `<Name>Interface.swift` | The client struct and its `DependencyKey` |
| `<Name>Live.swift` or `<Name>LiveKey.swift` | The real implementation |
| `<Name>Test.swift` or `<Name>TestKey.swift` | Values for tests and previews |

## Tests

Tests are in `stealthTests/<Name>Tests` and use `TestStore`. A bug fix comes with a test that fails without it.
