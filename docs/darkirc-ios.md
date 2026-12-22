# DarkIRC on iOS

DarkIRC runs inside the app, as part of Blackhawk. There is no separate program and no IRC server. Android and desktop use the same code.

```
ChatView ── Chat (reducer) ── DarkircDaemonManager ── start_darkirc ── DarkIRC peers
                 ▲                                          │
                 └───── AsyncStream ◄── ChatEventRelay ◄────┘ callback
```

- `DarkircDaemon.swift` starts and stops DarkIRC. The callback object turns events into an `AsyncStream`, which the `Chat` reducer reads.
- `send_chat_message` publishes a channel message. Direct messages are encrypted first and then published the same way, so others see only that an encrypted message exists.
- `DarkfiChatDefaults.swift` lists the channels. `#nighthawk` is first, followed by the upstream list.

## Route

Chat uses the same route as the wallet:

| Route | Seeds |
|---|---|
| Nym (default) | The public `tcp+tls` seeds `lilith0.dark.fi:9600` and `lilith1.dark.fi:9600`, through the mixnet |
| Tor | The `.onion` seeds, through the built-in Arti client |
| Direct | The public seeds, without a proxy |

Joining over Nym can take a few minutes. **Continue without Nym** switches this session to a direct connection; it is not offered when Disable Direct Connections is on. The connection line says connected only when DarkIRC has peers and has synced the messages, and names the route in use.

## In the background

iOS stops the app shortly after it goes to the background. DarkIRC gets the short extra time that iOS allows, and reconnects and catches up when the app returns. While a call is ringing or active, the audio background mode keeps the connection open. With Nearby mesh on, iOS may wake the app for Bluetooth.

Messages older than the synced history are not available. Chat Settings sets how many hours are fetched.

## Contacts and keys

| What | Where |
|---|---|
| Contacts and direct-message keys | Keychain, through `DarkircCryptoStore` |
| Messages and unsent messages | AES-GCM files, through `ChatEncryptedFileStore` |
| Double Ratchet state | Encrypted by Blackhawk in the chat folder |

Deleting the wallet deletes all of them.

## Tests

Unit tests are in `stealthTests/ChatTests`. Live tests post only in `#random`, see [darkirc-testing.md](darkirc-testing.md).
