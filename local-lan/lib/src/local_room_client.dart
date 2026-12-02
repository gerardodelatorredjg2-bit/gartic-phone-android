import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Client for a room hosted on the same Wi-Fi or phone hotspot.
/// The host must be an IPv4 address; this deliberately avoids DNS/Internet.
class LocalRoomClient {
  WebSocket? _socket;
  final StreamController<Map<String, dynamic>> _events =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get events => _events.stream;
  bool _disposed = false;

  bool get isConnected => _socket?.readyState == WebSocket.open;

  void _emit(Map<String, dynamic> event) {
    if (!_events.isClosed) _events.add(event);
  }

  static bool _isLocalIpv4(InternetAddress address) {
    if (address.type != InternetAddressType.IPv4) return false;
    final p = address.address.split('.').map(int.tryParse).toList();
    if (p.length != 4 || p.any((v) => v == null)) return false;
    final a = p[0]!;
    final b = p[1]!;
    return a == 127 || a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
  }

  Future<void> connect({
    required String hostIp,
    required String playerName,
    required String pin,
    int port = 38741,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (_disposed) throw StateError('Client has been disposed');
    if (_socket != null) {
      throw StateError('Already connected to a local room');
    }
    final parsed = InternetAddress.tryParse(hostIp.trim());
    if (parsed == null || !_isLocalIpv4(parsed)) {
      throw const FormatException('Escribe una IP IPv4, por ejemplo 192.168.43.1');
    }
    if (port < 1 || port > 65535) {
      throw RangeError.range(port, 1, 65535, 'port');
    }

    final uri = Uri(
      scheme: 'ws',
      host: parsed.address,
      port: port,
      path: '/ws',
    );
    final socket = await WebSocket.connect(
      uri.toString(),
      headers: const {'Origin': 'http://gartic-phone.local'},
    ).timeout(timeout);
    _socket = socket;
    socket.pingInterval = const Duration(seconds: 20);
    socket.listen(
      (dynamic raw) {
        if (raw is String) {
          try {
            final decoded = jsonDecode(raw);
            if (decoded is Map<String, dynamic>) _emit(decoded);
          } on FormatException {
            _emit({'type': 'error', 'code': 'invalid_server_message'});
          }
        }
      },
      onDone: () {
        if (identical(_socket, socket)) _socket = null;
        _emit({'type': 'disconnected'});
      },
      onError: (Object error, StackTrace stack) {
        if (identical(_socket, socket)) _socket = null;
        _emit({'type': 'connection_error', 'message': error.toString()});
      },
      cancelOnError: true,
    );
    _send({
      'type': 'join',
      'name': playerName.trim(),
      'pin': pin.trim(),
    });
  }

  void setReady(bool ready) => _send({'type': 'ready', 'ready': ready});

  void sendGameEvent(String event, [Object? payload]) => _send({
        'type': 'game_event',
        'event': event,
        'payload': payload,
      });

  void sendChat(String text) => _send({'type': 'chat', 'text': text});

  void _send(Map<String, Object?> message) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) {
      throw StateError('No estás conectado a la sala local');
    }
    socket.add(jsonEncode(message));
  }

  Future<void> disconnect() async {
    final socket = _socket;
    _socket = null;
    if (socket != null && socket.readyState == WebSocket.open) {
      socket.add(jsonEncode({'type': 'leave'}));
      await socket.close(WebSocketStatus.normalClosure);
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await disconnect();
    await _events.close();
  }
}
