import 'dart:async';

import 'package:gartic_phone_local_lan/local_lan.dart';
import 'package:test/test.dart';

void main() {
  group('Local Wi-Fi room', () {
    late LocalRoomServer server;
    late LocalRoomClient client;
    late int port;

    setUp(() async {
      server = LocalRoomServer(port: 0, roomPin: '2468');
      await server.start();
      port = server.boundPort;
      client = LocalRoomClient();
    });

    tearDown(() async {
      await client.dispose();
      await server.close();
    });

    test('a phone joins by private IP and appears in the host room', () async {
      final roomState = Completer<Map<String, dynamic>>();
      final sub = client.events.listen((event) {
        if (event['type'] == 'room_state' && !roomState.isCompleted) {
          final players = event['players'] as List<dynamic>;
          if (players.length == 2) roomState.complete(event);
        }
      });

      await client.connect(
        hostIp: '127.0.0.1',
        playerName: 'Invitado',
        pin: '2468',
        port: port,
      );

      final state = await roomState.future.timeout(const Duration(seconds: 3));
      final players = state['players'] as List<dynamic>;
      expect(players.length, 2);
      expect(players.map((p) => (p as Map)['name']), contains('Invitado'));
      await sub.cancel();
    });

    test('game events are relayed through the local host', () async {
      final received = Completer<Map<String, dynamic>>();
      final sub = client.events.listen((event) {
        if (event['type'] == 'game_event') received.complete(event);
      });
      final joined = client.events.firstWhere((event) => event['type'] == 'joined');
      await client.connect(
        hostIp: '127.0.0.1',
        playerName: 'Dibujo',
        pin: '2468',
        port: port,
      );
      await joined;
      server.broadcastHostEvent('round_started', {'round': 1});
      final event = await received.future.timeout(const Duration(seconds: 3));
      expect(event['event'], 'round_started');
      expect(event['payload'], {'round': 1});
      await sub.cancel();
    });


    test('guest drawing events are delivered to the host UI', () async {
      final received = Completer<Map<String, Object?>>();
      final sub = server.events.listen((event) {
        if (event['type'] == 'game_event') received.complete(event);
      });
      final joined = client.events.firstWhere((event) => event['type'] == 'joined');
      await client.connect(
        hostIp: '127.0.0.1',
        playerName: 'Invitado',
        pin: '2468',
        port: port,
      );
      await joined;
      client.sendGameEvent('drawing_submitted', {'strokes': 3});
      final event = await received.future.timeout(const Duration(seconds: 3));
      expect(event['from'], 'p1');
      expect(event['event'], 'drawing_submitted');
      expect(event['payload'], {'strokes': 3});
      await sub.cancel();
    });



    test('host can deliver a private turn to exactly one guest', () async {
      final second = LocalRoomClient();
      addTearDown(second.dispose);
      final firstJoined = client.events.firstWhere((event) => event['type'] == 'joined');
      await client.connect(
        hostIp: '127.0.0.1',
        playerName: 'Jugador uno',
        pin: '2468',
        port: port,
      );
      await firstJoined;

      final secondJoined = second.events.firstWhere((event) => event['type'] == 'joined');
      await second.connect(
        hostIp: '127.0.0.1',
        playerName: 'Jugador dos',
        pin: '2468',
        port: port,
      );
      await secondJoined;

      final privateTurn = Completer<Map<String, dynamic>>();
      var leakedToSecond = false;
      final firstSub = client.events.listen((event) {
        if (event['type'] == 'game_event' &&
            event['event'] == 'turn_assigned' &&
            !privateTurn.isCompleted) {
          privateTurn.complete(event);
        }
      });
      final secondSub = second.events.listen((event) {
        if (event['type'] == 'game_event' && event['event'] == 'turn_assigned') {
          leakedToSecond = true;
        }
      });

      server.sendHostEventToPlayer('p1', 'turn_assigned', {
        'step': 0,
        'mode': 'draw',
        'clue': 'Solo para el jugador uno',
      });
      final event = await privateTurn.future.timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(event['payload']['clue'], 'Solo para el jugador uno');
      expect(leakedToSecond, isFalse);
      await firstSub.cancel();
      await secondSub.cancel();
    });

    test('private turn submissions reach the host but not other guests', () async {
      final second = LocalRoomClient();
      addTearDown(second.dispose);
      final firstJoined = client.events.firstWhere((event) => event['type'] == 'joined');
      await client.connect(
        hostIp: '127.0.0.1',
        playerName: 'Jugador uno',
        pin: '2468',
        port: port,
      );
      await firstJoined;
      final secondJoined = second.events.firstWhere((event) => event['type'] == 'joined');
      await second.connect(
        hostIp: '127.0.0.1',
        playerName: 'Jugador dos',
        pin: '2468',
        port: port,
      );
      await secondJoined;

      final hostReceived = Completer<Map<String, Object?>>();
      var leakedToSecond = false;
      final hostSub = server.events.listen((event) {
        if (event['type'] == 'game_event' &&
            event['event'] == 'turn_submitted' &&
            !hostReceived.isCompleted) {
          hostReceived.complete(event);
        }
      });
      final secondSub = second.events.listen((event) {
        if (event['type'] == 'game_event' && event['event'] == 'turn_submitted') {
          leakedToSecond = true;
        }
      });

      client.sendGameEvent('turn_submitted', {
        'gameId': 'test-game',
        'step': 1,
        'result': {'kind': 'caption', 'text': 'respuesta secreta'},
      });
      final event = await hostReceived.future.timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(event['from'], 'p1');
      final payload = Map<String, dynamic>.from(event['payload'] as Map);
      final result = Map<String, dynamic>.from(payload['result'] as Map);
      expect(result['text'], 'respuesta secreta');
      expect(leakedToSecond, isFalse);
      await hostSub.cancel();
      await secondSub.cancel();
    });

    test('guest cannot forge host-only room or game control events', () async {
      final second = LocalRoomClient();
      addTearDown(second.dispose);
      final received = <Map<String, dynamic>>[];
      final sub = server.events.listen((event) {
        if (event['type'] == 'game_event') {
          received.add(Map<String, dynamic>.from(event));
        }
      });
      final joined = client.events.firstWhere((event) => event['type'] == 'joined');
      await client.connect(
        hostIp: '127.0.0.1',
        playerName: 'Invitado',
        pin: '2468',
        port: port,
      );
      await joined;
      final forbidden = Completer<Map<String, dynamic>>();
      final guestSub = client.events.listen((event) {
        if (event['type'] == 'error' &&
            event['code'] == 'host_event_forbidden' &&
            !forbidden.isCompleted) {
          forbidden.complete(event);
        }
      });
      client.sendGameEvent('chain_finished', {'books': []});
      final error = await forbidden.future.timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(error['code'], 'host_event_forbidden');
      expect(received, isEmpty);
      await sub.cancel();
      await guestSub.cancel();
    });

    test('ready status updates the room roster without Internet', () async {
      final readyState = Completer<Map<String, Object?>>();
      final sub = server.events.listen((event) {
        if (event['type'] != 'room_state') return;
        final roster = event['players'] as List<dynamic>;
        final guest = roster.whereType<Map>().where((p) => p['id'] == 'p1');
        if (guest.isNotEmpty && guest.first['ready'] == true && !readyState.isCompleted) {
          readyState.complete(event);
        }
      });
      final joined = client.events.firstWhere((event) => event['type'] == 'joined');
      await client.connect(
        hostIp: '127.0.0.1',
        playerName: 'Invitado',
        pin: '2468',
        port: port,
      );
      await joined;
      client.setReady(true);
      final event = await readyState.future.timeout(const Duration(seconds: 3));
      final roster = event['players'] as List<dynamic>;
      final guest = roster.whereType<Map>().firstWhere((p) => p['id'] == 'p1');
      expect(guest['ready'], true);
      await sub.cancel();
    });

    test('public IPs and hostnames are rejected without DNS', () async {
      await expectLater(
        client.connect(
          hostIp: '8.8.8.8',
          playerName: 'NoInternet',
          pin: '2468',
          port: port,
        ),
        throwsFormatException,
      );
      await expectLater(
        client.connect(
          hostIp: 'example.com',
          playerName: 'NoInternet',
          pin: '2468',
          port: port,
        ),
        throwsFormatException,
      );
    });

    test('wrong PIN is rejected', () async {
      final failed = Completer<Map<String, dynamic>>();
      final sub = client.events.listen((event) {
        if (event['type'] == 'error') failed.complete(event);
      });
      await client.connect(
        hostIp: '127.0.0.1',
        playerName: 'Intruso',
        pin: '0000',
        port: port,
      );
      final event = await failed.future.timeout(const Duration(seconds: 3));
      expect(event['code'], 'wrong_pin');
      await sub.cancel();
    });
  });
}
