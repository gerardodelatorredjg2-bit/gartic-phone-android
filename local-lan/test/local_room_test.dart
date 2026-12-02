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
