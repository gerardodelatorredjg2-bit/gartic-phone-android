import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Pure-LAN room server. It never performs DNS lookups or contacts an Internet
/// service. The host and every player must be on the same Wi-Fi/hotspot LAN.
class LocalRoomServer {
  LocalRoomServer({
    this.port = 38741,
    this.maxPlayers = 12,
    String hostName = 'Anfitrión',
    String? roomPin,
  })  : roomPin = roomPin ?? _makePin(),
        roomId = _makeRoomId() {
    _players['host'] = _LocalPlayer(
      id: 'host',
      name: _cleanName(hostName),
      isHost: true,
      ready: true,
    );
  }

  final int port;
  final int maxPlayers;
  final String roomPin;
  final String roomId;

  final Map<String, _LocalPlayer> _players = {};
  final Map<WebSocket, String> _sockets = {};
  HttpServer? _httpServer;
  int _nextPlayer = 0;
  bool _closed = false;
  bool _started = false;

  final StreamController<Map<String, Object?>> _hostEvents =
      StreamController<Map<String, Object?>>.broadcast();

  /// Events for the host UI: room_state, game_event and chat.
  Stream<Map<String, Object?>> get events => _hostEvents.stream;
  bool get isRunning => _httpServer != null && !_closed;
  int get boundPort => _httpServer?.port ?? port;
  int get playerCount => _players.length;
  List<Map<String, Object?>> get players =>
      _players.values.map((p) => p.toJson()).toList(growable: false);

  /// Binds to every local interface (0.0.0.0), including a phone hotspot.
  /// No public address or Internet connection is required.
  Future<void> start() async {
    if (_started) return;
    _httpServer = await HttpServer.bind(
      InternetAddress.anyIPv4,
      port,
      shared: false,
    );
    _started = true;
    _httpServer!.listen(
      _handleRequest,
      onError: (Object error, StackTrace stack) {},
      cancelOnError: false,
    );
    _broadcastState();
  }

  Future<void> _handleRequest(HttpRequest request) async {
    if (_closed) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
      return;
    }

    if (request.method == 'GET' && request.uri.path == '/health') {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(<String, Object?>{
        'service': 'gartic-phone-local-room',
        'running': true,
        'roomId': roomId,
        'players': playerCount,
        'maxPlayers': maxPlayers,
        'internetRequired': false,
      }));
      await request.response.close();
      return;
    }

    if (request.method == 'GET' && request.uri.path == '/ws') {
      // Reject public peers before upgrading: the game transport is LAN-only.
      final remoteAddress = request.connectionInfo?.remoteAddress;
      if (remoteAddress == null || !_isPrivateIpv4(remoteAddress.address)) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      try {
        final socket = await WebSocketTransformer.upgrade(request);
        socket.pingInterval = const Duration(seconds: 20);
        _handleSocket(socket);
      } on WebSocketException {
        request.response.statusCode = HttpStatus.badRequest;
        await request.response.close();
      }
      return;
    }

    request.response.statusCode = HttpStatus.notFound;
    request.response.headers.contentType = ContentType.text;
    request.response.write('Local room endpoint not found');
    await request.response.close();
  }

  void _handleSocket(WebSocket socket) {
    String? playerId;
    socket.listen(
      (dynamic raw) {
        if (raw is! String || raw.length > 512 * 1024) {
          _send(socket, {'type': 'error', 'code': 'invalid_message'});
          return;
        }

        Map<String, dynamic> message;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is! Map<String, dynamic>) {
            throw const FormatException('Expected JSON object');
          }
          message = decoded;
        } on FormatException {
          _send(socket, {'type': 'error', 'code': 'invalid_json'});
          return;
        }

        final type = message['type'];
        if (playerId == null) {
          if (type != 'join') {
            _send(socket, {'type': 'error', 'code': 'join_required'});
            return;
          }
          final suppliedPin = (message['pin'] ?? '').toString();
          if (suppliedPin != roomPin) {
            _send(socket, {'type': 'error', 'code': 'wrong_pin'});
            unawaited(socket.close(WebSocketStatus.policyViolation));
            return;
          }
          if (_players.length >= maxPlayers) {
            _send(socket, {'type': 'error', 'code': 'room_full'});
            unawaited(socket.close(WebSocketStatus.policyViolation));
            return;
          }

          playerId = 'p${++_nextPlayer}';
          final name = _cleanName((message['name'] ?? '').toString());
          _players[playerId!] = _LocalPlayer(
            id: playerId!,
            name: name,
            isHost: false,
            ready: false,
          );
          _sockets[socket] = playerId!;
          _send(socket, {
            'type': 'joined',
            'playerId': playerId,
            'roomId': roomId,
            'host': true,
          });
          _broadcastState();
          return;
        }

        switch (type) {
          case 'ready':
            final player = _players[playerId];
            if (player != null && !player.isHost) {
              player.ready = message['ready'] == true;
              _broadcastState();
            }
            break;
          case 'game_event':
            final eventName = (message['event'] ?? '').toString();
            if (!_validEventName(eventName)) {
              _send(socket, {'type': 'error', 'code': 'invalid_event'});
              break;
            }
            // Guests may submit only their own turn result. Room creation,
            // private assignment and game completion are host-authoritative.
            if (eventName != 'turn_submitted' &&
                eventName != 'drawing_submitted') {
              _send(socket, {'type': 'error', 'code': 'host_event_forbidden'});
              break;
            }
            final event = <String, Object?>{
              'type': 'game_event',
              'event': eventName,
              'from': playerId,
              'playerName': _players[playerId]?.name ?? '',
              'payload': message['payload'],
            };
            if (!_hostEvents.isClosed) _hostEvents.add(event);
            // Turn submissions contain the private answer/drawing. Only the
            // host coordinator receives them; it sends the next clue privately.
            if (eventName != 'turn_submitted') _broadcast(event);
            break;
          case 'chat':
            final text = (message['text'] ?? '').toString().trim();
            if (text.isNotEmpty && text.runes.length <= 300) {
              final event = <String, Object?>{
                'type': 'chat',
                'from': playerId,
                'playerName': _players[playerId]?.name ?? '',
                'text': text,
              };
              if (!_hostEvents.isClosed) _hostEvents.add(event);
              _broadcast(event);
            }
            break;
          case 'leave':
            unawaited(socket.close(WebSocketStatus.normalClosure));
            break;
          case 'ping':
            _send(socket, {'type': 'pong'});
            break;
          default:
            _send(socket, {'type': 'error', 'code': 'unknown_event'});
        }
      },
      onDone: () => _removeSocket(socket),
      onError: (Object error, StackTrace stack) => _removeSocket(socket),
      cancelOnError: true,
    );
  }

  /// Send a private game event to one connected guest. The host uses
  /// this for secret prompts/turns so other players cannot see the clue early.
  void sendHostEventToPlayer(String playerId, String event, [Object? payload]) {
    if (!_validEventName(event)) {
      throw ArgumentError.value(event, 'event', 'Invalid local game event');
    }
    if (playerId == 'host') return;
    for (final entry in _sockets.entries) {
      if (entry.value == playerId) {
        _send(entry.key, <String, Object?>{
          'type': 'game_event',
          'event': event,
          'from': 'host',
          'playerName': _players['host']!.name,
          'payload': payload,
        });
        return;
      }
    }
    throw StateError('El jugador $playerId ya no está conectado');
  }

  /// Send the same game event format from the host UI.
  void broadcastHostEvent(String event, [Object? payload]) {
    if (!_validEventName(event)) {
      throw ArgumentError.value(event, 'event', 'Invalid local game event');
    }
    final message = <String, Object?>{
      'type': 'game_event',
      'event': event,
      'from': 'host',
      'playerName': _players['host']!.name,
      'payload': payload,
    };
    _broadcast(message);
  }


  void broadcastHostChat(String text) {
    final clean = text.trim();
    if (clean.isEmpty || clean.runes.length > 300) return;
    _broadcast({
      'type': 'chat',
      'from': 'host',
      'playerName': _players['host']!.name,
      'text': clean,
    });
  }

  void setHostName(String name) {
    _players['host']!.name = _cleanName(name);
    _broadcastState();
  }

  void _removeSocket(WebSocket socket) {
    final id = _sockets.remove(socket);
    if (id != null) {
      _players.remove(id);
      _broadcastState();
    }
  }

  void _broadcastState() {
    final event = <String, Object?>{
      'type': 'room_state',
      'roomId': roomId,
      'players': players,
      'internetRequired': false,
    };
    if (!_hostEvents.isClosed) _hostEvents.add(event);
    _broadcast(event);
  }

  void _broadcast(Map<String, Object?> data) {
    final encoded = jsonEncode(data);
    for (final socket in _sockets.keys.toList(growable: false)) {
      _sendRaw(socket, encoded);
    }
  }

  void _send(WebSocket socket, Map<String, Object?> data) =>
      _sendRaw(socket, jsonEncode(data));

  void _sendRaw(WebSocket socket, String data) {
    if (socket.readyState == WebSocket.open) {
      try {
        socket.add(data);
      } on WebSocketException {
        _removeSocket(socket);
      } on StateError {
        _removeSocket(socket);
      }
    }
  }

  /// Returns private IPv4 addresses usable by another phone on the same LAN.
  /// On common Android hotspots this includes 192.168.43.1.
  static Future<List<String>> localIpv4Addresses() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
      includeLinkLocal: false,
    );
    final found = <String>{};
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        final value = address.address;
        if (_isPrivateIpv4(value)) found.add(value);
      }
    }
    final result = found.toList();
    result.sort((a, b) {
      int score(String value) {
        if (value == '192.168.43.1') return 0;
        if (value.startsWith('192.168.')) return 1;
        if (value.startsWith('10.')) return 2;
        return 3;
      }
      return score(a).compareTo(score(b));
    });
    return result;
  }

  static bool _isPrivateIpv4(String value) {
    final parts = value.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((v) => v == null || v < 0 || v > 255)) {
      return false;
    }
    final a = parts[0]!;
    final b = parts[1]!;
    return (a == 127) || a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168);
  }

  static bool _validEventName(String event) =>
      event.isNotEmpty &&
      event.length <= 40 &&
      RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(event);

  static String _cleanName(String value) {
    final clean = value.trim().replaceAll(RegExp(r'[\r\n\t]'), ' ');
    final runes = clean.runes.take(18).toList();
    return runes.isEmpty ? 'Jugador' : String.fromCharCodes(runes);
  }

  static String _makePin() =>
      (1000 + Random.secure().nextInt(9000)).toString();

  static String _makeRoomId() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    return List.generate(
      5,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final socket in _sockets.keys.toList(growable: false)) {
      await socket.close(WebSocketStatus.goingAway);
    }
    _sockets.clear();
    _players.clear();
    await _httpServer?.close(force: true);
    _httpServer = null;
    await _hostEvents.close();
  }
}

class _LocalPlayer {
  _LocalPlayer({
    required this.id,
    required this.name,
    required this.isHost,
    required this.ready,
  });

  final String id;
  String name;
  final bool isHost;
  bool ready;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'isHost': isHost,
        'ready': ready,
      };
}
