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
- `broadcastHostEvent()`: relays host-originated public game actions.
- `sendHostEventToPlayer()`: delivers a private prompt/turn to exactly one guest.
- Guest `turn_submitted` events are delivered to the host coordinator only; they are not broadcast to the other guests.

`LocalRoomClient`:
- `connect(hostIp, pin, playerName)`: connects directly by IP.
- `events`: receives `joined`, `room_state`, `game_event`, `chat`, and error events.
- `sendGameEvent()`, `setReady()`, `sendChat()`: sends local game actions.

## Current status / honesty

The current Flutter demo is a new offline LAN rebuild, not a byte-for-byte edit of the original compiled APK. It reconstructs the parallel-book flow: every player starts a book (or all draw one shared prompt), books rotate privately in parallel, and the final reveal shows the phrase, drawings and descriptions in each book. The task-flow selector includes normal, draw-first, only-draw, only-write/story, write-start/end, write-start, write-end and same-prompt variants. Guests can submit only turn results; host-only game-control events are rejected. The complete original set of special game modes, original screen-by-screen UI, drawing tools/replay, timers and scoring are not yet reconstructed. The universal build workflow packages both `armeabi-v7a` and `arm64-v8a` in one APK. CI checks transport and event isolation on loopback; a two-physical-phone hotspot test remains necessary.
