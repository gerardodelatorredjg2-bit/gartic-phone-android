import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gartic_phone_local_lan/local_lan.dart';

/// Offline drawing round shared by every phone in the room.
/// The host chooses a prompt; everyone draws locally and submissions are
/// relayed over the room's WebSocket connection.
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
  StreamSubscription<Map<String, Object?>>? _hostSubscription;
  StreamSubscription<Map<String, dynamic>>? _clientSubscription;

  String _prompt = '';
  int _round = 0;
  bool _submitted = false;
  final List<Map<String, Object?>> _strokes = [];
  final Map<String, _DrawingSubmission> _drawings = {};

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
    if (!mounted || event['type'] != 'game_event') return;
    if (event['event'] == 'round_started') {
      final raw = event['payload'];
      final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      setState(() {
        _prompt = (data['prompt'] ?? '').toString();
        _round = (data['round'] as num?)?.toInt() ?? (_round + 1);
        _submitted = false;
        _strokes.clear();
        _drawings.clear();
      });
      return;
    }

    if (event['event'] != 'drawing_submitted') return;
    final raw = event['payload'];
    if (raw is! Map) return;
    final data = Map<String, dynamic>.from(raw);
    final submittedRound = (data['round'] as num?)?.toInt() ?? _round;
    if (submittedRound != _round) return;

    final playerId = (event['from'] ?? 'unknown').toString();
    final playerName = (event['playerName'] ?? 'Jugador').toString();
    setState(() {
      _drawings[playerId] = _DrawingSubmission(
        playerName: playerName,
        strokes: _decodeStrokes(data['strokes']),
      );
      if ((!widget.isHost && playerName == widget.playerName) ||
          (widget.isHost && playerId == 'host')) {
        _submitted = true;
      }
    });
  }

  List<Map<String, Object?>> _decodeStrokes(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((stroke) => Map<String, Object?>.from(stroke))
        .toList(growable: false);
  }

  void _startRound() {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty || widget.server == null) return;
    final nextRound = _round + 1;
    widget.server!.broadcastHostEvent('round_started', {
      'prompt': prompt,
      'round': nextRound,
    });
    setState(() {
      _prompt = prompt;
      _round = nextRound;
      _submitted = false;
      _strokes.clear();
      _drawings.clear();
    });
  }

  void _submitDrawing() {
    if (_submitted || _prompt.isEmpty || _strokes.isEmpty) return;
    final copy = _strokes.map((stroke) {
      final rawPoints = stroke['p'];
      final points = rawPoints is List
          ? rawPoints.map((point) => List<double>.from(point as List)).toList()
          : <List<double>>[];
      return <String, Object?>{
        'c': stroke['c'],
        'w': stroke['w'],
        'p': points,
      };
    }).toList(growable: false);
    final payload = <String, Object?>{'round': _round, 'strokes': copy};

    try {
      if (widget.isHost) {
        widget.server?.broadcastHostEvent('drawing_submitted', payload);
        _handleEvent({
          'type': 'game_event',
          'event': 'drawing_submitted',
          'from': 'host',
          'playerName': widget.playerName,
          'payload': payload,
        });
      } else {
        widget.client?.sendGameEvent('drawing_submitted', payload);
        setState(() => _submitted = true);
      }
    } catch (error) {
      _showMessage('No se pudo enviar el dibujo: $error');
    }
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final received = _drawings.length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Partida local', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Ronda $_round · $received dibujo(s) recibido(s)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            if (widget.isHost) ...[
              TextField(
                controller: _promptController,
                maxLength: 80,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Frase que todos van a dibujar',
                  hintText: 'Ej.: Un gato astronauta en la luna',
                  border: OutlineInputBorder(),
                ),
              ),
              FilledButton.icon(
                onPressed: _promptController.text.trim().isEmpty ? null : _startRound,
                icon: const Icon(Icons.play_arrow),
                label: Text(_round == 0 ? 'Empezar partida' : 'Iniciar siguiente ronda'),
              ),
            ],
            if (_prompt.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Esperando a que el anfitrión inicie la partida.'),
              )
            else ...[
              const SizedBox(height: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _prompt,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (!_submitted) ...[
                const Text('Dibuja la frase en el espacio de abajo:'),
                const SizedBox(height: 8),
                _DrawingPad(strokes: _strokes, onStart: _startStroke, onMove: _moveStroke),
                const SizedBox(height: 8),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: _strokes.isEmpty
                          ? null
                          : () => setState(() => _strokes.removeLast()),
                      icon: const Icon(Icons.undo),
                      label: const Text('Deshacer'),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _strokes.isEmpty ? null : () => setState(_strokes.clear),
                      child: const Text('Borrar todo'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _strokes.isEmpty ? null : _submitDrawing,
                      child: const Text('Enviar dibujo'),
                    ),
                  ],
                ),
              ] else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    '¡Dibujo enviado! Espera a que termine el resto de jugadores.',
                    textAlign: TextAlign.center,
                  ),
                ),
              if (_drawings.isNotEmpty) ...[
                const Divider(height: 24),
                Text('Galería de la ronda', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                ..._drawings.values.map(
                  (drawing) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(drawing.playerName),
                        const SizedBox(height: 4),
                        AspectRatio(
                          aspectRatio: 1.45,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(color: Colors.black12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: CustomPaint(
                              painter: _DrawingPainter(drawing.strokes),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (received < widget.playerCount)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Faltan ${widget.playerCount - received} jugador(es) por enviar su dibujo.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text('¡Todos los dibujos están listos! El anfitrión puede iniciar otra ronda.'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  void _startStroke(Offset position, Size size) {
    if (_submitted || _prompt.isEmpty || size.isEmpty) return;
    final point = <double>[
      (position.dx / size.width).clamp(0.0, 1.0).toDouble(),
      (position.dy / size.height).clamp(0.0, 1.0).toDouble(),
    ];
    setState(() => _strokes.add({
          'c': 0xFF252525,
          'w': 4.0,
          'p': <List<double>>[point],
        }));
  }

  void _moveStroke(Offset position, Size size) {
    if (_submitted || _strokes.isEmpty || size.isEmpty) return;
    final points = _strokes.last['p'] as List<List<double>>;
    if (points.length >= 400) return;
    points.add(<double>[
      (position.dx / size.width).clamp(0.0, 1.0).toDouble(),
      (position.dy / size.height).clamp(0.0, 1.0).toDouble(),
    ]);
    setState(() {});
  }
}

class _DrawingSubmission {
  const _DrawingSubmission({required this.playerName, required this.strokes});

  final String playerName;
  final List<Map<String, Object?>> strokes;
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
        canvas.drawCircle(points.first, paint.strokeWidth / 2, paint..style = PaintingStyle.fill);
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
  bool shouldRepaint(covariant _DrawingPainter oldDelegate) => oldDelegate.strokes != strokes;
}
