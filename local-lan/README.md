# Local-only Wi-Fi / hotspot multiplayer

This package is the transport foundation for the Gartic Phone local-mode rebuild. It does not use a remote backend, cloud room service, DNS, Firebase, or the original server-discovery endpoint.

## Intended phone flow

1. On the host phone, the user turns on **Personal hotspot** in Android Quick Settings (or connects the phone to a shared Wi-Fi router).
2. The app starts the room server on port **38741**, bound to `0.0.0.0`, so it listens on every local network interface.
3. The app reads the phone's private IPv4 addresses and displays the hotspot/Wi-Fi IP, room PIN and a copy/share control. Common hotspot gateways include `192.168.43.1`, but the app must display the actual address detected on that phone.
4. Every guest joins the same hotspot/Wi-Fi network, opens the same APK, selects **Unirse por IP**, types the host IP and PIN, and is added to the room player list in real time.
5. The host starts the game. Drawing, ready-state, text and round events are relayed over the local WebSocket. The game continues when mobile data is disabled and the Wi-Fi network has no Internet access.

The APK should not try to turn Android's full tethering hotspot on silently. Android versions and manufacturers restrict that operation. For the first version, the host activates hotspot in system settings, then the app detects and shows its local IP. A later optional system-settings shortcut can open the hotspot panel.

## Compatibility and network constraints

- Works on a normal Wi-Fi LAN or a phone hotspot, provided client isolation is disabled.
- Host and guests must be on the **same local subnet**.
- The guest enters a numeric IPv4 address directly; no DNS or Internet lookup is used.
- All traffic is local TCP/WebSocket on port 38741.
- A 4-digit room PIN protects against accidental joins by other devices on the same LAN.
- The server binds to all local IPv4 interfaces. Android's existing `INTERNET` permission is required for TCP sockets; no location permission is needed for direct-IP joining.
- If the router has AP/client isolation enabled, clients may not reach the host. A phone hotspot is the recommended fallback.
- The OS may pause networking when the host app is backgrounded; keep the host room screen active in the initial version.

## Package contract

`LocalRoomServer`:
- `start()`: binds the host on every IPv4 interface.
- `/health`: local health endpoint for diagnosis.
- `/ws`: WebSocket lobby and game-event endpoint.
- `localIpv4Addresses()`: enumerates private addresses available on the phone.
- `broadcastHostEvent()`: relays host-originated game actions.

`LocalRoomClient`:
- `connect(hostIp, pin, playerName)`: connects directly by IP.
- `events`: receives `joined`, `room_state`, `game_event`, `chat`, and error events.
- `sendGameEvent()`, `setReady()`, `sendChat()`: sends local game actions.

## Current status / honesty

This is a new, testable local-network module, not yet wired into the recovered Flutter AOT app. The original APK contains only ARM64 native Flutter binaries and has no recoverable project source. The next integration step is to rebuild the app UI around the recovered visual assets and this LAN transport, then package true `armeabi-v7a` and `arm64-v8a` builds.
