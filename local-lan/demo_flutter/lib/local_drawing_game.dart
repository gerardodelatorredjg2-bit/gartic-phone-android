import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gartic_phone_local_lan/local_lan.dart';

/// Local "telephone" chain: each turn is private, then the result passes
/// to the next player as alternating drawing and caption tasks.
class LocalDrawingGame extends StatefulWidget {
  const LocalDrawingGame({
    super.key,
    required this.isHost,
    required this.playerName,
    required this.playerCount,
    this.server,
    this.client,
  });

  final bool isHost;
  final String playerName;
  final int playerCount;
  final LocalRoomServer? server;
  final LocalRoomClient? client;

  @override
  State<LocalDrawingGame> createState() => _LocalDrawingGameState();
}

class _LocalDrawingGameState extends State<LocalDrawingGame> {
  final TextEditingController _promptController = TextEditingController();
  final TextEditingController _captionController = TextEditingController();
  StreamSubscription<Map<String, Object?>>? _hostSubscription;
  StreamSubscription<Map<String, dynamic>>? _clientSubscription;
  String? _gameId;
  int _step = 0;
  int _maxTurns = 0;
  int _turnIndex = 0;
  List<Map<String, Object?>> _turnOrder = const [];
  String _activePlayerId = '';
  String _mode = 'draw';
  String _previousPlayer = '';
  dynamic _clue;
  bool _taskActive = false;
  bool _submitted = false;
  bool _finished = false;
  bool _busy = false;
  final List<Map<String, Object?>> _strokes = [];
  final List<Map<String, Object?>> _history = [];

  @override
  void initState() {
    super.initState();
    if (widget.server != null) {
      _hostSubscription = widget.server!.events.listen(_onHostEvent);
    }
    if (widget.client != null) {
      _clientSubscription = widget.client!.events.listen(_onClientEvent);
    }
  }

  void _onHostEvent(Map<String, Object?> event) =>
      _handleEvent(Map<String, dynamic>.from(event));

  void _onClientEvent(Map<String, dynamic> event) => _handleEvent(event);

  void _handleEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    if (event['type'] == 'room_state' && widget.isHost &&
        _gameId != null && !_finished && _turnOrder.isNotEmpty) {
      final rawPlayers = event['players'];
      final connectedIds = rawPlayers is List
          ? rawPlayers.whereType<Map>().map((p) => p['id'].toString()).toSet()
          : <String>{'host'};
      if (_activePlayerId != 'host' &&
          !connectedIds.contains(_activePlayerId)) {
        _assignTurn(
          index: (_turnIndex + 1) % _turnOrder.length,
          step: _step,
          mode: _mode,
          clue: _clue,
          previousPlayer: _previousPlayer,
        );
      }
      return;
    }
    if (event['type'] != 'game_event') return;
    final name = event['event'];
    final raw = event['payload'];
    final data = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};

    if (name == 'chain_started') {
      setState(() {
        _gameId = (data['gameId'] ?? '').toString();
        _maxTurns = (data['maxTurns'] as num?)?.toInt() ?? 0;
        _step = 0;
        _taskActive = false;
        _submitted = false;
        _finished = false;
        _history.clear();
        _strokes.clear();
      });
    } else if (name == 'turn_assigned' && !widget.isHost) {
      _activateTask(data);
    } else if (name == 'turn_submitted' && widget.isHost) {
      _acceptGuestSubmission(
        playerId: (event['from'] ?? '').toString(),
        playerName: (event['playerName'] ?? 'Jugador').toString(),
        data: data,
      );
    } else if (name == 'chain_finished') {
      final entries = data['entries'];
      setState(() {
        _finished = true;
        _taskActive = false;
        _submitted = true;
        _history
          ..clear()
          ..addAll(entries is List
              ? entries.whereType<Map>().map(
                  (item) => Map<String, Object?>.from(item),
                )
              : const <Map<String, Object?>>[]);
      });
    }
  }

  void _startChain() {
    final server = widget.server;
    final phrase = _promptController.text.trim();
    if (!widget.isHost || server == null || phrase.isEmpty || _busy) return;
    final participants = server.players;
    if (participants.isEmpty) return;
    _turnOrder = participants
        .map((player) => Map<String, Object?>.from(player))
        .toList(growable: false);
    _turnIndex = 0;
    final gameId = DateTime.now().microsecondsSinceEpoch.toString();
    final maxTurns = (participants.length * 2).clamp(4, 24).toInt();

    setState(() {
      _busy = true;
      _gameId = gameId;
      _history
        ..clear()
        ..add(<String, Object?>{
          'step': -1,
          'playerName': 'Frase inicial',
          'kind': 'prompt',
          'text': phrase,
        });
      _step = 0;
      _maxTurns = maxTurns;
      _history.clear();
      _finished = false;
    });

    server.broadcastHostEvent('chain_started', {
      'gameId': gameId,
      'maxTurns': maxTurns,
      'playerCount': participants.length,
    });
    _assignTurn(
      index: 0,
      step: 0,
      mode: 'draw',
      clue: phrase,
      previousPlayer: 'Frase inicial',
    );
    setState(() => _busy = false);
  }

  void _assignTurn({
    required int index,
    required int step,
    required String mode,
    required dynamic clue,
    required String previousPlayer,
  }) {
    final server = widget.server;
    if (server == null) return;
    if (_turnOrder.isEmpty) return;
    final availableIds = server.players.map((p) => p['id']).toSet();
    var selectedIndex = index % _turnOrder.length;
    Map<String, Object?>? player;
    for (var offset = 0; offset < _turnOrder.length; offset++) {
      final candidateIndex = (selectedIndex + offset) % _turnOrder.length;
      final candidate = _turnOrder[candidateIndex];
      if (availableIds.contains(candidate['id'])) {
        selectedIndex = candidateIndex;
        player = candidate;
        break;
      }
    }
    if (player == null) {
      _showMessage('No quedan jugadores conectados para continuar.');
      return;
    }
    final playerId = (player['id'] ?? '').toString();
    final payload = <String, Object?>{
      'gameId': _gameId,
      'step': step,
      'maxTurns': _maxTurns,
      'mode': mode,
      'clue': clue,
      'previousPlayer': previousPlayer,
    };

    setState(() {
      _turnIndex = selectedIndex;
      _step = step;
      _activePlayerId = playerId;
      _mode = mode;
      _clue = clue;
      _previousPlayer = previousPlayer;
      _taskActive = playerId == 'host';
      _submitted = false;
      _strokes.clear();
      _captionController.clear();
    });

    if (playerId != 'host') {
      try {
        server.sendHostEventToPlayer(playerId, 'turn_assigned', payload);
      } catch (error) {
        _showMessage('No se pudo entregar el turno: $error');
      }
    }
  }

  void _activateTask(Map<String, dynamic> data) {
    if (data['gameId'] != _gameId) return;
    setState(() {
      _step = (data['step'] as num?)?.toInt() ?? 0;
      _maxTurns = (data['maxTurns'] as num?)?.toInt() ?? _maxTurns;
      _mode = (data['mode'] ?? 'draw').toString();
      _clue = data['clue'];
      _previousPlayer = (data['previousPlayer'] ?? '').toString();
      _activePlayerId = 'guest';
      _taskActive = true;
      _submitted = false;
      _strokes.clear();
      _captionController.clear();
    });
  }

  void _acceptGuestSubmission({
    required String playerId,
    required String playerName,
    required Map<String, dynamic> data,
  }) {
    if (data['gameId'] != _gameId ||
        (data['step'] as num?)?.toInt() != _step ||
        playerId != _activePlayerId) {
      return;
    }
    _recordAndAdvance(playerId, playerName, data);
  }

  void _submitTurn() {
    if (!_taskActive || _submitted || _gameId == null) return;
    Map<String, Object?> result;
    if (_mode == 'draw') {
      if (_strokes.isEmpty) {
        _showMessage('Haz el dibujo antes de enviarlo.');
        return;
      }
      result = <String, Object?>{
        'kind': 'drawing',
        'strokes': _copyStrokes(_strokes),
      };
    } else {
      final caption = _captionController.text.trim();
      if (caption.isEmpty) {
        _showMessage('Escribe lo que crees que representa el dibujo.');
        return;
      }
      result = <String, Object?>{'kind': 'caption', 'text': caption};
    }

    final payload = <String, Object?>{
      'gameId': _gameId,
      'step': _step,
      'result': result,
    };
    if (widget.isHost) {
      _recordAndAdvance('host', widget.playerName, payload);
    } else {
      try {
        widget.client?.sendGameEvent('turn_submitted', payload);
        setState(() {
          _taskActive = false;
          _submitted = true;
        });
      } catch (error) {
        _showMessage('No se pudo enviar el turno: $error');
      }
    }
  }

  void _recordAndAdvance(
    String playerId,
    String playerName,
    Map<String, dynamic> data,
  ) {
    final resultRaw = data['result'];
    if (resultRaw is! Map) return;
    final result = Map<String, dynamic>.from(resultRaw);
    _history.add(<String, Object?>{
      'step': _step,
      'playerName': playerName,
      'kind': result['kind'],
      'text': result['text'],
      'strokes': result['strokes'],
    });

    if (_step + 1 >= _maxTurns) {
      final entries = _history
          .map((item) => Map<String, Object?>.from(item))
          .toList(growable: false);
      widget.server?.broadcastHostEvent('chain_finished', {
        'gameId': _gameId,
        'entries': entries,
      });
      setState(() {
        _finished = true;
        _taskActive = false;
        _submitted = true;
      });
      return;
    }

    if (_turnOrder.isEmpty) return;
    final nextIndex = (_turnIndex + 1) % _turnOrder.length;
    final nextMode = _mode == 'draw' ? 'guess' : 'draw';
    final clue = result['kind'] == 'drawing'
        ? result['strokes']
        : result['text'];
    _assignTurn(
      index: nextIndex,
      step: _step + 1,
      mode: nextMode,
      clue: clue,
      previousPlayer: playerName,
    );
  }

  List<Map<String, Object?>> _copyStrokes(
    List<Map<String, Object?>> strokes,
  ) =>
      strokes.map((stroke) {
        final rawPoints = stroke['p'];
        final points = rawPoints is List
            ? rawPoints
                .map((point) => List<double>.from(point as List))
                .toList(growable: false)
            : <List<double>>[];
        return <String, Object?>{
          'c': stroke['c'],
          'w': stroke['w'],
          'p': points,
        };
      }).toList(growable: false);

  List<Map<String, Object?>> _decodeStrokes(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((stroke) => Map<String, Object?>.from(stroke))
        .toList(growable: false);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    unawaited(_hostSubscription?.cancel() ?? Future<void>.value());
    unawaited(_clientSubscription?.cancel() ?? Future<void>.value());
    _promptController.dispose();
    _captionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_finished) return _buildReveal(context);
    if (_gameId == null) return _buildStartPanel(context);
    if (!_taskActive || _submitted) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Teléfono descompuesto · turno ${_step + 1}/$_maxTurns',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'La cadena está en marcha. Cada dibujo o frase se entrega en privado al siguiente jugador.',
              ),
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
              const SizedBox(height: 6),
              const Text('Esperando tu próximo turno…'),
            ],
          ),
        ),
      );
    }
    return _buildTurnPanel(context);
  }

  Widget _buildStartPanel(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Teléfono descompuesto',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                widget.isHost
                    ? 'Escribe la frase inicial. La aplicación alternará turnos privados de dibujo y descripción entre los jugadores y mostrará la cadena al final.'
                    : 'Espera a que el anfitrión inicie una cadena de frases y dibujos.',
              ),
              if (widget.isHost) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _promptController,
                  maxLength: 150,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Frase inicial',
                    hintText: 'Ej.: Un pingüino conduciendo un cohete',
                    border: OutlineInputBorder(),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _busy || _promptController.text.trim().isEmpty
                      ? null
                      : _startChain,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(_busy ? 'Iniciando…' : 'Iniciar cadena'),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _buildTurnPanel(BuildContext context) {
    final isDraw = _mode == 'draw';
    final clueDrawing = _clue is List;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tu turno · ${isDraw ? 'DIBUJAR' : 'DESCRIBIR'}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              'Turno ${_step + 1} de $_maxTurns · Anterior: $_previousPlayer',
            ),
            const SizedBox(height: 10),
            if (isDraw) ...[
              const Text('Dibuja exactamente lo que dice la frase:'),
              const SizedBox(height: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _clue?.toString() ?? '',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _DrawingPad(
                strokes: _strokes,
                onStart: _startStroke,
                onMove: _moveStroke,
              ),
              Row(
                children: [
                  TextButton(
                    onPressed: _strokes.isEmpty
                        ? null
                        : () => setState(() => _strokes.removeLast()),
                    child: const Text('Deshacer'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _strokes.isEmpty
                        ? null
                        : () => setState(_strokes.clear),
                    child: const Text('Borrar'),
                  ),
                ],
              ),
            ] else ...[
              const Text('Mira el dibujo y escribe qué crees que representa:'),
              const SizedBox(height: 8),
              if (clueDrawing)
                AspectRatio(
                  aspectRatio: 1.45,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Colors.black26),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: CustomPaint(
                      painter: _DrawingPainter(_decodeStrokes(_clue)),
                      child: const SizedBox.expand(),
                    ),
                  ),
                )
              else
                const Text('No se recibió el dibujo de este turno.'),
              const SizedBox(height: 10),
              TextField(
                controller: _captionController,
                maxLength: 150,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Tu descripción',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            FilledButton.icon(
              onPressed: _submitted ? null : _submitTurn,
              icon: const Icon(Icons.send),
              label: const Text('Enviar al siguiente jugador'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReveal(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('¡Cadena completa!',
                  style: Theme.of(context).textTheme.headlineSmall),
              const Text('Así fue cambiando la frase entre dibujos y descripciones:'),
              const SizedBox(height: 12),
              ..._history.map((entry) {
                final isDrawing = entry['kind'] == 'drawing';
                final turn = ((entry['step'] as num?)?.toInt() ?? -1) + 1;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (entry['kind'] == 'prompt'
                            ? 'Frase inicial'
                            : 'Turno $turn · ${entry['playerName'] ?? 'Jugador'} · ${isDrawing ? 'Dibujo' : 'Descripción'}'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 5),
                      if (isDrawing)
                        AspectRatio(
                          aspectRatio: 1.45,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(color: Colors.black12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: CustomPaint(
                              painter: _DrawingPainter(
                                _decodeStrokes(entry['strokes']),
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        )
                      else
                        Text((entry['text'] ?? '').toString()),
                    ],
                  ),
                );
              }),
              if (widget.isHost)
                FilledButton(
                  onPressed: () => setState(() {
                    _gameId = null;
                    _finished = false;
                    _taskActive = false;
                    _submitted = false;
                    _history.clear();
                    _promptController.clear();
                  }),
                  child: const Text('Nueva partida'),
                ),
            ],
          ),
        ),
      );

  void _startStroke(Offset position, Size size) {
    if (!_taskActive || _strokes.length >= 40 || size.isEmpty) return;
    setState(() => _strokes.add({
          'c': 0xFF252525,
          'w': 4.0,
          'p': <List<double>>[
            <double>[
              (position.dx / size.width).clamp(0.0, 1.0).toDouble(),
              (position.dy / size.height).clamp(0.0, 1.0).toDouble(),
            ],
          ],
        }));
  }

  void _moveStroke(Offset position, Size size) {
    if (!_taskActive || _strokes.isEmpty || size.isEmpty) return;
    final points = _strokes.last['p'] as List<List<double>>;
    if (points.length >= 160) return;
    points.add(<double>[
      (position.dx / size.width).clamp(0.0, 1.0).toDouble(),
      (position.dy / size.height).clamp(0.0, 1.0).toDouble(),
    ]);
    setState(() {});
  }
}

class _DrawingPad extends StatelessWidget {
  const _DrawingPad({
    required this.strokes,
    required this.onStart,
    required this.onMove,
  });

  final List<Map<String, Object?>> strokes;
  final void Function(Offset position, Size size) onStart;
  final void Function(Offset position, Size size) onMove;

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 1.45,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (details) => onStart(details.localPosition, size),
              onPanUpdate: (details) => onMove(details.localPosition, size),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.black26),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: CustomPaint(
                  painter: _DrawingPainter(strokes),
                  child: const SizedBox.expand(),
                ),
              ),
            );
          },
        ),
      );
}

class _DrawingPainter extends CustomPainter {
  const _DrawingPainter(this.strokes);

  final List<Map<String, Object?>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      final rawPoints = stroke['p'];
      if (rawPoints is! List || rawPoints.isEmpty) continue;
      final points = <Offset>[];
      for (final rawPoint in rawPoints) {
        if (rawPoint is! List || rawPoint.length < 2) continue;
        final x = (rawPoint[0] as num).toDouble() * size.width;
        final y = (rawPoint[1] as num).toDouble() * size.height;
        points.add(Offset(x, y));
      }
      if (points.isEmpty) continue;
      final paint = Paint()
        ..color = Color((stroke['c'] as num?)?.toInt() ?? 0xFF252525)
        ..strokeWidth = (stroke['w'] as num?)?.toDouble() ?? 4.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (points.length == 1) {
        canvas.drawCircle(
          points.first,
          paint.strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
      } else {
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        for (final point in points.skip(1)) {
          path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DrawingPainter oldDelegate) => true;
}
