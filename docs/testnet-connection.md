# Connecting to the testnet

The testnet edition works without any setup: it connects to `https://testnet.lightwalletd.com`, run by Nighthawk Apps, over Nym.

```
Nighthawk ──gRPC──► darkfi-lightwalletd ──JSON-RPC──► darkfid ──P2P──► DarkFi testnet
```

## Using your own server

1. Run `darkfid` for the testnet, and [`darkfi-lightwalletd`](https://github.com/nighthawk-apps/darkfi-lightwalletd) next to it. Its [operations guide](https://github.com/nighthawk-apps/darkfi-lightwalletd/blob/main/docs/OPERATIONS.md) covers the setup.
2. In the Simulator, use `http://127.0.0.1:9067`: it shares the Mac's network. A phone needs `https://<host>` with a certificate.
3. Enter it in Settings → Network → Server. Choose **Direct**, because Nym and Tor cannot reach a private address.

The app must know the certificate of any server except loopback. Set `LIGHTWALLET_TLS_PIN_SHA256` in the Xcode build settings to the value from

```bash
openssl x509 -in server.crt -outform DER | openssl dgst -sha256 -hex
```

## Getting test DRK

There is no faucet. Mine it with [Nighthawk Desktop](https://github.com/nighthawk-apps/nighthawk-desktop) or `xmrig`, or ask in `#nighthawk`. Testnet DRK has no value.

## When it does not connect

| Sign | Cause |
|---|---|
| Stuck on connecting with Nym | The mixnet can take a minute on the first start. Try Tor to tell a network problem from a server problem |
| "lightwalletd has not reached darkfid recently" | The server is up, but its `darkfid` is not. Nothing to fix on the phone |
| Height does not move | The testnet may have no miner. Compare with the [explorer](https://explorer.testnet.dark.fi) |
| Certificate error | The server changed its certificate. Update the app |
