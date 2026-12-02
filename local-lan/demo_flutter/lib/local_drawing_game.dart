import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gartic_phone_local_lan/local_lan.dart';

/// Offline reconstruction of the classic book-passing flow: everyone writes
/// a starting phrase, books rotate privately in parallel, and the final
/// screen reveals the full sequence of each book.
class LocalDrawingGame extends StatefulWidget {
  const LocalDrawingGame({
    super.key,
    required this.isHost,
    required this.playerId,
    required this.playerName,
    required this.playerCount,
    this.server,
    this.client,
  });

  final bool isHost;
  final String playerId;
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
  int _round = 0;
  int _maxRounds = 6;
  int _roundChoice = 6;
  String _taskFlow = 'write';
  String _taskFlowChoice = 'write';
  String _sharedPrompt = '';
  List<Map<String, Object?>> _turnOrder = const [];
  final Map<String, Map<String, Object?>> _books = {};
  final Set<String> _submittedPlayers = {};
  Map<String, dynamic>? _myTask;
  final List<Map<String, Object?>> _strokes = [];
  bool _taskActive = false;
  bool _submitted = false;
  bool _finished = false;
  bool _busy = false;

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
        _gameId != null && !_finished) {
      _handleRosterChange(event['players']);
      return;
    }
    if (event['type'] != 'game_event') return;

    final name = event['event'];
    final raw = event['payload'];
    final data = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};

    if (name == 'chain_started') {
      final rawPlayers = data['players'];
      setState(() {
        _gameId = (data['gameId'] ?? '').toString();
        _maxRounds = (data['maxRounds'] as num?)?.toInt() ?? 6;
        _round = 0;
        _taskFlow = (data['taskFlow'] ?? 'write').toString();
        _sharedPrompt = (data['sharedPrompt'] ?? '').toString();
        _turnOrder = rawPlayers is List
            ? rawPlayers.whereType<Map>().map(
                (p) => Map<String, Object?>.from(p),
              ).toList(growable: false)
            : const [];
        _books.clear();
        _submittedPlayers.clear();
        _myTask = null;
        _taskActive = false;
        _submitted = false;
        _finished = false;
        _strokes.clear();
      });
    } else if (name == 'turn_assigned' && !widget.isHost) {
      _activateTask(data);
    } else if (name == 'turn_submitted' && widget.isHost) {
      _acceptSubmission(
        playerId: (event['from'] ?? '').toString(),
        playerName: (event['playerName'] ?? 'Jugador').toString(),
        data: data,
      );
    } else if (name == 'chain_finished') {
      final rawBooks = data['books'];
      setState(() {
        _finished = true;
        _taskActive = false;
        _submitted = true;
        _myTask = null;
        _books
          ..clear()
          ..addEntries(
            rawBooks is List
                ? rawBooks.whereType<Map>().map((rawBook) {
                    final book = Map<String, Object?>.from(rawBook);
                    return MapEntry(
                      (book['ownerId'] ?? '').toString(),
                      book,
                    );
                  })
                : const <MapEntry<String, Map<String, Object?>>>[],
          );
      });
    }
  }

  void _startGame() {
    final server = widget.server;
    if (!widget.isHost || server == null || _busy || _gameId != null) return;
    final players = server.players;
    if (players.length < 2) {
      _showMessage('Conecta al menos a otro jugador para iniciar la partida.');
      return;
    }

    if (_taskFlowChoice == 'samePrompt' &&
        _promptController.text.trim().isEmpty) {
      _showMessage('Escribe la frase que todos van a dibujar.');
      return;
    }
    final gameId = DateTime.now().microsecondsSinceEpoch.toString();
    _taskFlow = _taskFlowChoice;
    _sharedPrompt = _taskFlow == 'samePrompt'
        ? _promptController.text.trim()
        : '';
    _turnOrder = players
        .map((player) => Map<String, Object?>.from(player))
        .toList(growable: false);
    _gameId = gameId;
    _round = 0;
    _maxRounds = _roundChoice;
    _books
      ..clear()
      ..addEntries(_turnOrder.map((player) {
        final id = (player['id'] ?? '').toString();
        return MapEntry(id, <String, Object?>{
          'ownerId': id,
          'ownerName': player['name'] ?? 'Jugador',
          'entries': <Map<String, Object?>>[
            if (_taskFlow == 'samePrompt')
              <String, Object?>{
                'round': -1,
                'playerId': 'host',
                'playerName': 'Frase compartida',
                'kind': 'prompt',
                'text': _sharedPrompt,
              },
          ],
        });
      }));
    _submittedPlayers.clear();

    setState(() {
      _busy = true;
      _finished = false;
      _taskActive = false;
      _submitted = false;
    });

    server.broadcastHostEvent('chain_started', {
      'gameId': gameId,
      'maxRounds': _maxRounds,
      'taskFlow': _taskFlow,
      'sharedPrompt': _sharedPrompt,
      'players': _turnOrder,
    });
    _assignRound();
    if (mounted) setState(() => _busy = false);
  }

  String _modeForRound() {
    switch (_taskFlow) {
      case 'draw':
      case 'samePrompt':
        if (_round == 0) return 'draw';
        return _round.isOdd ? 'guess' : 'draw';
      case 'onlyDraw':
        return 'draw';
      case 'onlyWrite':
        return _round == 0 ? 'write' : 'story';
      case 'writeStartEnd':
        if (_round == 0) return 'write';
        return _round >= _maxRounds ? 'guess' : 'draw';
      case 'writeStart':
        return _round == 0 ? 'write' : 'draw';
      case 'writeEnd':
        return _round >= _maxRounds ? 'guess' : 'draw';
      case 'write':
      default:
        if (_round == 0) return 'write';
        return _round.isOdd ? 'draw' : 'guess';
    }
  }

  void _assignRound() {
    final server = widget.server;
    if (server == null || _gameId == null || _turnOrder.isEmpty) return;

    _submittedPlayers.clear();
    final connected = server.players
        .map((player) => (player['id'] ?? '').toString())
        .toSet();

    for (var playerIndex = 0; playerIndex < _turnOrder.length; playerIndex++) {
      final player = _turnOrder[playerIndex];
      final playerId = (player['id'] ?? '').toString();
      if (!connected.contains(playerId)) {
        _markSkipped(playerId, (player['name'] ?? 'Jugador').toString());
        continue;
      }

      final ownerIndex = _round == 0
          ? playerIndex
          : (playerIndex - _round) % _turnOrder.length;
      final normalizedOwnerIndex = ownerIndex < 0
          ? ownerIndex + _turnOrder.length
          : ownerIndex;
      final owner = _turnOrder[normalizedOwnerIndex];
      final bookId = (owner['id'] ?? '').toString();
      final book = _books[bookId];
      if (book == null) continue;
      final entries = _entriesOf(book);
      final mode = _modeForRound();
      final validEntries = entries.where((entry) => entry['kind'] != 'skipped');
      final last = validEntries.isEmpty ? null : validEntries.last;
      final clue = _taskFlow == 'samePrompt' && _round == 0
          ? _sharedPrompt
          : (last == null
              ? null
              : (last['kind'] == 'drawing'
                  ? last['strokes']
                  : last['text']));
      final previousPlayer =
          last == null ? '' : (last['playerName'] ?? '').toString();

      final task = <String, dynamic>{
        'gameId': _gameId,
        'round': _round,
        'maxRounds': _maxRounds,
        'mode': mode,
        'taskFlow': _taskFlow,
        'bookId': bookId,
        'bookOwnerName': owner['name'] ?? 'Jugador',
        'clue': clue,
        'previousPlayer': previousPlayer,
      };

      if (playerId == widget.playerId) {
        _activateTask(task);
      } else {
        try {
          server.sendHostEventToPlayer(playerId, 'turn_assigned', task);
        } catch (_) {
          _markSkipped(playerId, (player['name'] ?? 'Jugador').toString());
        }
      }
    }
    _finishRoundIfReady();
  }

  void _activateTask(Map<String, dynamic> task) {
    if (task['gameId'] != _gameId) return;
    setState(() {
      _myTask = task;
      _round = (task['round'] as num?)?.toInt() ?? _round;
      _taskActive = true;
      _submitted = false;
      _strokes.clear();
      _promptController.clear();
      _captionController.clear();
    });
  }

  void _submitTurn() {
    final task = _myTask;
    if (!_taskActive || _submitted || _gameId == null || task == null) return;
    final mode = (task['mode'] ?? 'write').toString();
    Map<String, Object?> result;

    if (mode == 'write' || mode == 'guess' || mode == 'story') {
      final text = (mode == 'write'
              ? _promptController.text
              : _captionController.text)
          .trim();
      if (text.isEmpty) {
        _showMessage(mode == 'write'
            ? 'Escribe una frase para iniciar tu libro.'
            : 'Escribe qué crees que representa el dibujo.');
        return;
      }
      result = <String, Object?>{
        'kind': mode == 'write' ? 'prompt' : 'caption',
        'text': text,
      };
    } else {
      if (_strokes.isEmpty) {
        _showMessage('Haz el dibujo antes de enviarlo.');
        return;
      }
      result = <String, Object?>{
        'kind': 'drawing',
        'strokes': _copyStrokes(_strokes),
      };
    }

    final payload = <String, Object?>{
      'gameId': _gameId,
      'round': task['round'],
      'bookId': task['bookId'],
      'result': result,
    };

    setState(() {
      _taskActive = false;
      _submitted = true;
    });

    if (widget.isHost) {
      _acceptSubmission(
        playerId: widget.playerId,
        playerName: widget.playerName,
        data: Map<String, dynamic>.from(payload),
      );
    } else {
      try {
        widget.client?.sendGameEvent('turn_submitted', payload);
      } catch (error) {
        setState(() {
          _taskActive = true;
          _submitted = false;
        });
        _showMessage('No se pudo enviar el turno: $error');
      }
    }
  }

  void _acceptSubmission({
    required String playerId,
    required String playerName,
    required Map<String, dynamic> data,
  }) {
    if (data['gameId'] != _gameId ||
        (data['round'] as num?)?.toInt() != _round ||
        !_turnOrder.any((player) => player['id'] == playerId) ||
        _submittedPlayers.contains(playerId)) {
      return;
    }

    final playerIndex = _turnOrder.indexWhere(
      (player) => player['id'] == playerId,
    );
    final ownerIndex = _round == 0
        ? playerIndex
        : (playerIndex - _round) % _turnOrder.length;
    final normalizedOwnerIndex = ownerIndex < 0
        ? ownerIndex + _turnOrder.length
        : ownerIndex;
    final expectedBookId =
        (_turnOrder[normalizedOwnerIndex]['id'] ?? '').toString();
    final bookId = (data['bookId'] ?? '').toString();
    if (bookId != expectedBookId) return;

    final rawResult = data['result'];
    if (rawResult is! Map) return;
    final result = Map<String, dynamic>.from(rawResult);
    final expectedMode = _modeForRound();
    final expectedKind = expectedMode == 'write'
        ? 'prompt'
        : (expectedMode == 'draw' ? 'drawing' : 'caption');
    if (result['kind'] != expectedKind) return;

    final book = _books[bookId];
    if (book == null) return;
    _entriesOf(book).add(<String, Object?>{
      'round': _round,
      'playerId': playerId,
      'playerName': playerName,
      'kind': result['kind'],
      'text': result['text'],
      'strokes': result['strokes'],
    });
    _submittedPlayers.add(playerId);

    if (mounted && playerId == widget.playerId) {
      setState(() {
        _taskActive = false;
        _submitted = true;
      });
    }
    _finishRoundIfReady();
  }

  void _markSkipped(String playerId, String playerName) {
    if (_submittedPlayers.contains(playerId) || _turnOrder.isEmpty) return;
    final playerIndex = _turnOrder.indexWhere(
      (player) => player['id'] == playerId,
    );
    if (playerIndex < 0) return;
    final ownerIndex = _round == 0
        ? playerIndex
        : (playerIndex - _round) % _turnOrder.length;
    final normalizedOwnerIndex = ownerIndex < 0
        ? ownerIndex + _turnOrder.length
        : ownerIndex;
    final bookId = (_turnOrder[normalizedOwnerIndex]['id'] ?? '').toString();
    final book = _books[bookId];
    if (book != null) {
      _entriesOf(book).add(<String, Object?>{
        'round': _round,
        'playerId': playerId,
        'playerName': playerName,
        'kind': 'skipped',
        'text': 'Jugador desconectado',
      });
    }
    _submittedPlayers.add(playerId);
  }

  void _handleRosterChange(dynamic rawPlayers) {
    if (rawPlayers is! List) return;
    final connectedIds = rawPlayers
        .whereType<Map>()
        .map((player) => (player['id'] ?? '').toString())
        .toSet();
    for (final player in _turnOrder) {
      final id = (player['id'] ?? '').toString();
      if (!connectedIds.contains(id)) {
        _markSkipped(id, (player['name'] ?? 'Jugador').toString());
      }
    }
    _finishRoundIfReady();
  }

  void _finishRoundIfReady() {
    if (!widget.isHost || _gameId == null ||
        _submittedPlayers.length < _turnOrder.length) {
      return;
    }
    if (_round >= _maxRounds) {
      _finishGame();
    } else {
      _round++;
      _assignRound();
    }
  }

  void _finishGame() {
    final books = _turnOrder.map((player) {
      final id = (player['id'] ?? '').toString();
      final book = _books[id] ?? <String, Object?>{
        'ownerId': id,
        'ownerName': player['name'] ?? 'Jugador',
        'entries': <Map<String, Object?>>[],
      };
      return <String, Object?>{
        'ownerId': id,
        'ownerName': book['ownerName'] ?? player['name'] ?? 'Jugador',
        'entries': _entriesOf(book)
            .map((entry) => Map<String, Object?>.from(entry))
            .toList(growable: false),
      };
    }).toList(growable: false);

    widget.server?.broadcastHostEvent('chain_finished', {
      'gameId': _gameId,
      'books': books,
    });
    setState(() {
      _finished = true;
      _taskActive = false;
      _submitted = true;
      _myTask = null;
    });
  }

  List<Map<String, Object?>> _entriesOf(Map<String, Object?> book) {
    final raw = book['entries'];
    if (raw is List<Map<String, Object?>>) return raw;
    if (raw is List) {
      final entries = raw.whereType<Map>()
          .map((entry) => Map<String, Object?>.from(entry))
          .toList(growable: true);
      book['entries'] = entries;
      return entries;
    }
    final entries = <Map<String, Object?>>[];
    book['entries'] = entries;
    return entries;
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
    return raw.whereType<Map>()
        .map((stroke) => Map<String, Object?>.from(stroke))
        .toList(growable: false);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _resetGame() {
    setState(() {
      _gameId = null;
      _round = 0;
      _turnOrder = const [];
      _books.clear();
      _submittedPlayers.clear();
      _myTask = null;
      _taskActive = false;
      _submitted = false;
      _finished = false;
      _strokes.clear();
      _promptController.clear();
      _captionController.clear();
    });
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
    if (_taskActive && !_submitted) return _buildTaskPanel(context);
    return _buildWaitingPanel(context);
  }

  String _taskFlowDescription() {
    switch (_taskFlowChoice) {
      case 'draw':
        return 'Cada jugador empieza dibujando; los libros pasan después para que otros los interpreten.';
      case 'onlyDraw':
        return 'Los libros circulan entre jugadores y cada turno consiste en dibujar o continuar el dibujo.';
      case 'onlyWrite':
        return 'Cada libro comienza con una frase y los jugadores continúan la historia solo con texto.';
      case 'writeStartEnd':
        return 'Cada libro empieza con una frase, pasa por dibujos y termina con una descripción.';
      case 'writeStart':
        return 'Cada libro empieza con una frase y los siguientes turnos se dedican a dibujar.';
      case 'writeEnd':
        return 'Los libros empiezan con dibujos y terminan con una descripción escrita.';
      case 'samePrompt':
        return 'Todos dibujan la misma frase inicial y después los libros continúan circulando.';
      case 'write':
      default:
        return 'Cada jugador escribe una frase privada. Después, los libros circulan con turnos de dibujo y descripción.';
    }
  }

  Widget _buildStartPanel(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Libros de Gartic Phone',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                widget.isHost
                    ? '${_taskFlowDescription()} Al final se revelará la historia completa de cada libro.'
                    : 'Espera a que el anfitrión inicie una partida. Cada jugador tendrá su propio libro.',
              ),
              if (widget.isHost) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _taskFlowChoice,
                  decoration: const InputDecoration(
                    labelText: 'Orden de las rondas',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'write', child: Text('Normal: escribir y dibujar')),
                    DropdownMenuItem(value: 'draw', child: Text('Empezar dibujando')),
                    DropdownMenuItem(value: 'onlyDraw', child: Text('Solo dibujar')),
                    DropdownMenuItem(value: 'onlyWrite', child: Text('Solo escribir / continuar historia')),
                    DropdownMenuItem(value: 'writeStartEnd', child: Text('Escribir al principio y describir al final')),
                    DropdownMenuItem(value: 'writeStart', child: Text('Escribir solo al principio')),
                    DropdownMenuItem(value: 'writeEnd', child: Text('Escribir al final')),
                    DropdownMenuItem(value: 'samePrompt', child: Text('Una frase compartida para todos')),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _taskFlowChoice = value ?? 'write'),
                ),
                if (_taskFlowChoice == 'samePrompt') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _promptController,
                    maxLength: 180,
                    minLines: 2,
                    maxLines: 3,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Frase que todos van a dibujar',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: _roundChoice,
                  decoration: const InputDecoration(
                    labelText: 'Turnos adicionales por libro',
                    border: OutlineInputBorder(),
                  ),
                  items: const [2, 4, 6, 8, 10].map((value) =>
                    DropdownMenuItem<int>(
                      value: value,
                      child: Text('$value turnos'),
                    ),
                  ).toList(growable: false),
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _roundChoice = value ?? 6),
                ),
                const SizedBox(height: 8),
                Text('Jugadores en sala: ${widget.playerCount}'),
                FilledButton.icon(
                  onPressed: _busy ||
                          widget.playerCount < 2 ||
                          (_taskFlowChoice == 'samePrompt' &&
                              _promptController.text.trim().isEmpty)
                      ? null
                      : _startGame,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(_busy ? 'Iniciando…' : 'Iniciar partida'),
                ),
                if (widget.playerCount < 2)
                  const Text('Conecta al menos a otro teléfono para comenzar.'),
              ],
            ],
          ),
        ),
      );

  Widget _buildWaitingPanel(BuildContext context) {
    final mode = _myTask?['mode'] ?? 'turnos';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Partida en curso · ronda $_round de $_maxRounds',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              _submitted
                  ? 'Tu turno fue enviado. Los demás jugadores están terminando la ronda.'
                  : 'Esperando tu turno privado…',
            ),
            Text('Actividad: $mode'),
            const SizedBox(height: 10),
            const LinearProgressIndicator(),
            if (widget.isHost) ...[
              const SizedBox(height: 8),
              Text('Respuestas recibidas: ${_submittedPlayers.length}/${_turnOrder.length}'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTaskPanel(BuildContext context) {
    final task = _myTask!;
    final mode = (task['mode'] ?? 'write').toString();
    final isWrite = mode == 'write';
    final isDraw = mode == 'draw';
    final isStory = mode == 'story';
    final clueIsDrawing = task['clue'] is List;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isWrite
                  ? 'Tu frase inicial'
                  : (isDraw
                      ? 'Tu turno · DIBUJAR'
                      : (isStory ? 'Continúa la historia' : 'Tu turno · DESCRIBIR')),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text('Libro de: ${task['bookOwnerName'] ?? 'Jugador'}'),
            Text('Ronda $_round de $_maxRounds · Anterior: ${task['previousPlayer'] ?? '—'}'),
            const SizedBox(height: 10),
            if (isWrite) ...[
              const Text('Escribe una frase original para iniciar tu libro:'),
              const SizedBox(height: 8),
              TextField(
                controller: _promptController,
                maxLength: 180,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Frase inicial',
                  hintText: 'Ej.: Un pingüino conduciendo un cohete',
                  border: OutlineInputBorder(),
                ),
              ),
            ] else if (isDraw) ...[
              const Text('Dibuja lo que recibiste:'),
              const SizedBox(height: 8),
              if (clueIsDrawing)
                AspectRatio(
                  aspectRatio: 1.45,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Colors.black26),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: CustomPaint(
                      painter: _DrawingPainter(_decodeStrokes(task['clue'])),
                      child: const SizedBox.expand(),
                    ),
                  ),
                )
              else
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      task['clue']?.toString() ?? 'Dibuja una escena para comenzar',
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
              Text(isStory
                  ? 'Lee la frase anterior y continúa la historia:'
                  : 'Mira el dibujo y escribe qué crees que representa:'),
              const SizedBox(height: 8),
              if (isStory && task['clue'] != null)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(task['clue'].toString()),
                  ),
                )
              else if (clueIsDrawing)
                AspectRatio(
                  aspectRatio: 1.45,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Colors.black26),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: CustomPaint(
                      painter: _DrawingPainter(_decodeStrokes(task['clue'])),
                      child: const SizedBox.expand(),
                    ),
                  ),
                )
              else
                const Text('El dibujo de este turno no llegó correctamente.'),
              const SizedBox(height: 10),
              TextField(
                controller: _captionController,
                maxLength: 180,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: isStory ? 'Continúa la historia' : '¿Qué crees que representa?',
                  border: const OutlineInputBorder(),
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
              Text('¡Todos los libros están completos!',
                  style: Theme.of(context).textTheme.headlineSmall),
              const Text('Revelación final: cada libro, desde su frase inicial hasta el último dibujo o descripción.'),
              const SizedBox(height: 12),
              ..._turnOrder.map((player) {
                final id = (player['id'] ?? '').toString();
                final book = _books[id];
                if (book == null) return const SizedBox.shrink();
                final entries = _entriesOf(book);
                return Card(
                  child: ExpansionTile(
                    initiallyExpanded: true,
                    title: Text('Libro de ${book['ownerName'] ?? 'Jugador'}'),
                    subtitle: Text('${entries.length} aportaciones'),
                    children: entries.map((entry) {
                      final kind = entry['kind'];
                      final isDrawing = kind == 'drawing';
                      final isSkipped = kind == 'skipped';
                      final round = (entry['round'] as num?)?.toInt() ?? 0;
                      final title = kind == 'prompt'
                          ? 'Frase inicial'
                          : (isDrawing
                              ? 'Ronda $round · Dibujo'
                              : (isSkipped
                                  ? 'Turno omitido'
                                  : 'Ronda $round · Descripción'));
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('$title · ${entry['playerName'] ?? 'Jugador'}',
                                style: Theme.of(context).textTheme.titleSmall),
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
                    }).toList(growable: false),
                  ),
                );
              }),
              if (widget.isHost)
                FilledButton(
                  onPressed: _resetGame,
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
