import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gartic_phone_local_lan/local_lan.dart';

import 'local_drawing_game.dart';

void main() => runApp(const GarticLocalLanDemo());

class GarticLocalLanDemo extends StatelessWidget {
  const GarticLocalLanDemo({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Gartic Phone · Local',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5746C7)),
          useMaterial3: true,
        ),
        home: const LocalLobbyPage(),
      );
}

class LocalLobbyPage extends StatefulWidget {
  const LocalLobbyPage({super.key});

  @override
  State<LocalLobbyPage> createState() => _LocalLobbyPageState();
}

class _LocalLobbyPageState extends State<LocalLobbyPage> {
  final _name = TextEditingController(text: 'Jugador');
  final _ip = TextEditingController();
  final _pin = TextEditingController();
  final _chat = TextEditingController();

  LocalRoomServer? _server;
  LocalRoomClient? _client;
  StreamSubscription<Map<String, Object?>>? _hostSubscription;
  StreamSubscription<Map<String, dynamic>>? _clientSubscription;
  Timer? _ipTimer;

  bool _hosting = false;
  bool _joining = false;
  bool _connected = false;
  bool _ready = false;
  bool _busy = false;
  String _playerId = '';
  List<String> _addresses = const [];
  List<Map<String, Object?>> _players = const [];
  final List<String> _activity = [];

  Future<void> _refreshAddresses() async {
    try {
      final addresses = await LocalRoomServer.localIpv4Addresses();
      if (!mounted) return;
      if (addresses.join('|') != _addresses.join('|')) {
        setState(() => _addresses = addresses);
      }
    } catch (error) {
      _addActivity('No se pudo leer la IP local: $error');
    }
  }

  Future<void> _createRoom() async {
    if (_busy || _server != null) return;
    setState(() => _busy = true);
    final server = LocalRoomServer(
      hostName: _name.text.trim().isEmpty ? 'Anfitrión' : _name.text.trim(),
    );
    _hostSubscription = server.events.listen(_onHostEvent);
    try {
      await server.start();
      _server = server;
      if (!mounted) return;
      setState(() {
        _hosting = true;
        _players = server.players;
        _busy = false;
      });
      await _refreshAddresses();
      // Keep refreshing while this screen is visible. If hotspot is enabled
      // after room creation, its private IP appears without restarting the app.
      _ipTimer?.cancel();
      _ipTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => _refreshAddresses(),
      );
      _addActivity('Sala local creada. No necesita Internet.');
    } catch (error) {
      await _hostSubscription?.cancel();
      _hostSubscription = null;
      await server.close();
      if (mounted) {
        setState(() => _busy = false);
        _addActivity('No se pudo abrir la sala: $error');
      }
    }
  }

  void _onHostEvent(Map<String, Object?> event) {
    if (!mounted) return;
    if (event['type'] == 'room_state') {
      final players = (event['players'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((player) => Map<String, Object?>.from(player))
          .toList(growable: false);
      setState(() => _players = players);
    } else if (event['type'] == 'game_event') {
      _addActivity('${event['playerName'] ?? 'Jugador'}: ${event['event']}');
    } else if (event['type'] == 'chat') {
      _addActivity('${event['playerName'] ?? 'Jugador'}: ${event['text']}');
    }
  }

  void _onClientEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    switch (event['type']) {
      case 'joined':
        setState(() {
          _connected = true;
          _playerId = (event['playerId'] ?? '').toString();
        });
        _addActivity('Conectado a la sala ${event['roomId']}.');
        break;
      case 'room_state':
        final players = (event['players'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((player) => Map<String, Object?>.from(player))
            .toList(growable: false);
        setState(() => _players = players);
        break;
      case 'game_event':
        _addActivity('${event['playerName'] ?? 'Jugador'}: ${event['event']}');
        break;
      case 'chat':
        _addActivity('${event['playerName'] ?? 'Jugador'}: ${event['text']}');
        break;
      case 'error':
        _addActivity('Error: ${event['code']}');
        unawaited(_resetGuest());
        break;
      case 'connection_error':
        _addActivity('Error de conexión local: ${event['message']}');
        unawaited(_resetGuest());
        break;
      case 'disconnected':
        if (_connected) _addActivity('Conexión cerrada.');
        unawaited(_resetGuest());
        break;
    }
  }

  Future<void> _joinRoom() async {
    if (_busy || _client != null) return;
    setState(() => _busy = true);
    final client = LocalRoomClient();
    _client = client;
    _clientSubscription = client.events.listen(_onClientEvent);
    try {
      await client.connect(
        hostIp: _ip.text.trim(),
        playerName: _name.text.trim().isEmpty ? 'Jugador' : _name.text.trim(),
        pin: _pin.text.trim(),
      );
      if (mounted) setState(() => _busy = false);
    } catch (error) {
      await _clientSubscription?.cancel();
      _clientSubscription = null;
      await client.dispose();
      _client = null;
      if (mounted) {
        setState(() => _busy = false);
        _addActivity('No se pudo conectar por IP: $error');
      }
    }
  }

  Future<void> _resetGuest() async {
    await _clientSubscription?.cancel();
    _clientSubscription = null;
    await _client?.dispose();
    _client = null;
    if (mounted) {
      setState(() {
        _connected = false;
        _ready = false;
        _playerId = '';
        _busy = false;
      });
    }
  }

  Future<void> _leave() async {
    _ipTimer?.cancel();
    _ipTimer = null;
    await _clientSubscription?.cancel();
    _clientSubscription = null;
    await _client?.dispose();
    _client = null;
    if (mounted) {
      setState(() {
        _connected = false;
        _ready = false;
        _playerId = '';
        _joining = false;
        _players = const [];
      });
    }
  }

  Future<void> _closeRoom() async {
    _ipTimer?.cancel();
    _ipTimer = null;
    await _hostSubscription?.cancel();
    _hostSubscription = null;
    await _server?.close();
    _server = null;
    if (mounted) {
      setState(() {
        _hosting = false;
        _players = const [];
        _addresses = const [];
      });
      _addActivity('Sala cerrada.');
    }
  }

  void _sendChat() {
    final text = _chat.text.trim();
    if (text.isEmpty) return;
    try {
      if (_hosting) {
        _server?.broadcastHostChat(text);
        _addActivity('Tú: $text');
      } else {
        _client?.sendChat(text);
      }
      _chat.clear();
    } catch (error) {
      _addActivity('$error');
    }
  }

  void _addActivity(String message) {
    if (!mounted) return;
    setState(() {
      _activity.insert(0, message);
      if (_activity.length > 20) _activity.removeLast();
    });
  }

  @override
  void dispose() {
    _ipTimer?.cancel();
    unawaited(_hostSubscription?.cancel() ?? Future<void>.value());
    unawaited(_clientSubscription?.cancel() ?? Future<void>.value());
    unawaited(_server?.close() ?? Future<void>.value());
    unawaited(_client?.dispose() ?? Future<void>.value());
    _name.dispose();
    _ip.dispose();
    _pin.dispose();
    _chat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = _hosting || _connected;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gartic Phone · Juego local'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Image.asset(
                  'assets/original/images/share/logo.png',
                  height: 74,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stack) => const Text('GARTIC PHONE'),
                ),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SIN INTERNET · SOLO WI-FI / HOTSPOT',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Un teléfono crea la sala. Los demás se conectan a la misma Wi-Fi o zona Wi-Fi y entran usando la IP del anfitrión.',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              enabled: !active,
              maxLength: 18,
              decoration: const InputDecoration(
                labelText: 'Tu nombre',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Crear sala')),
                ButtonSegment(value: true, label: Text('Unirse por IP')),
              ],
              selected: {_joining},
              onSelectionChanged: active || _busy
                  ? null
                  : (selection) => setState(() => _joining = selection.first),
            ),
            const SizedBox(height: 16),
            if (!_joining) _buildHostPanel(context) else _buildJoinPanel(context),
            const SizedBox(height: 16),
            _buildPlayers(context),
            if (_hosting || _connected) ...[
              const SizedBox(height: 16),
              LocalDrawingGame(
                isHost: _hosting,
                playerId: _hosting ? 'host' : _playerId,
                server: _hosting ? _server : null,
                client: _connected ? _client : null,
                playerName: _name.text.trim().isEmpty ? 'Jugador' : _name.text.trim(),
                playerCount: _players.length,
              ),
            ],
            const SizedBox(height: 16),
            _buildActivity(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHostPanel(BuildContext context) {
    if (!_hosting) {
      return FilledButton.icon(
        onPressed: _busy ? null : _createRoom,
        icon: const Icon(Icons.wifi_tethering),
        label: Text(_busy ? 'Creando sala...' : 'Crear sala local'),
      );
    }
    final server = _server!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sala ${server.roomId}', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text('Activa Zona Wi-Fi / Hotspot en los ajustes rápidos. Puedes activarlo ahora; la app seguirá buscando la IP.'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    _addresses.isEmpty ? 'Buscando IP local...' : _addresses.join('\n'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  onPressed: _refreshAddresses,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Actualizar IP',
                ),
              ],
            ),
            SelectableText('Puerto: ${server.boundPort}'),
            const SizedBox(height: 8),
            SelectableText(
              'PIN: ${server.roomPin}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _closeRoom,
              child: const Text('Cerrar sala'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJoinPanel(BuildContext context) {
    if (_connected) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Conectado a la sala local'),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: () {
                  setState(() => _ready = !_ready);
                  _client?.setReady(_ready);
                },
                child: Text(_ready ? 'Quitar estado listo' : 'Estoy listo'),
              ),
              OutlinedButton(
                onPressed: _leave,
                child: const Text('Desconectar'),
              ),
            ],
          ),
        ),
      );
    }
    if (_client != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Conexión no completada. Comprueba que ambos teléfonos estén en la misma Wi-Fi o hotspot.'),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _resetGuest, child: const Text('Volver a intentar')),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        TextField(
          controller: _ip,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'IP del anfitrión',
            hintText: '192.168.43.1',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pin,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: const InputDecoration(
            labelText: 'PIN de la sala',
            border: OutlineInputBorder(),
          ),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _joinRoom,
          icon: const Icon(Icons.login),
          label: Text(_busy ? 'Conectando...' : 'Conectarme'),
        ),
      ],
    );
  }

  Widget _buildPlayers(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Jugadores conectados (${_players.length})',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (_players.isEmpty)
              const Text('Todavía no hay jugadores en la sala.')
            else
              ..._players.map((player) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(player['isHost'] == true ? Icons.star : Icons.person),
                    title: Text((player['name'] ?? 'Jugador').toString()),
                    trailing: Text(player['isHost'] == true ? 'ANFITRIÓN' : (player['ready'] == true ? 'LISTO' : 'CONECTADO')),
                  )),
            if (activeCanSendChat)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _chat,
                      decoration: const InputDecoration(
                        hintText: 'Mensaje local...',
                        isDense: true,
                      ),
                      onSubmitted: (_) => _sendChat(),
                    ),
                  ),
                  IconButton(onPressed: _sendChat, icon: const Icon(Icons.send)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  bool get activeCanSendChat => _hosting || _connected;

  Widget _buildActivity(BuildContext context) {
    if (_activity.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Actividad local', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ..._activity.take(8).map((line) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(line),
                )),
          ],
        ),
      ),
    );
  }
}
