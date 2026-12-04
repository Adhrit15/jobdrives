import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/config/app_config.dart';
import 'drive_models.dart';

/// A live feed of one drive's enrollments. [connected] drives the "Live" indicator.
abstract class LiveConnection {
  Stream<LiveUpdate> get updates;
  ValueListenable<bool> get connected;
  void close();
}

typedef LiveConnector = LiveConnection Function(String driveId);

/// STOMP over WebSocket (docs/api.md, "Live updates"). Reconnects with a fresh access token
/// after any drop, so a 15-minute token expiry doesn't end the live view.
class StompLiveConnection implements LiveConnection {
  StompLiveConnection(this.driveId, this._token, this._refresh) {
    _start();
  }

  final String driveId;
  final String? Function() _token;
  final Future<String?> Function() _refresh;
  final _updates = StreamController<LiveUpdate>.broadcast();
  final _connected = ValueNotifier(false);
  StompClient? _client;
  Timer? _retry;
  bool _closed = false;
  int _failures = 0;

  @override
  Stream<LiveUpdate> get updates => _updates.stream;

  @override
  ValueListenable<bool> get connected => _connected;

  static String socketUrl() {
    final base = Uri.parse(AppConfig.apiBaseUrl);
    return base.replace(scheme: base.scheme == 'https' ? 'wss' : 'ws', path: '/ws').toString();
  }

  Future<void> _start() async {
    if (_closed) return;
    var token = _token();
    if (_failures > 0) token = await _refresh() ?? token;
    if (token == null || _closed) return;
    final client = StompClient(
      config: StompConfig(
        url: socketUrl(),
        reconnectDelay: Duration.zero, // reconnection is handled here, with a fresh token
        heartbeatIncoming: const Duration(seconds: 10),
        heartbeatOutgoing: const Duration(seconds: 10),
        stompConnectHeaders: {'Authorization': 'Bearer $token'},
        onConnect: (_) {
          _failures = 0;
          _connected.value = true;
          _client?.subscribe(
            destination: '/topic/drives/$driveId/enrollments',
            callback: (frame) {
              final body = frame.body;
              if (body == null) return;
              _updates.add(LiveUpdate.fromJson(jsonDecode(body) as Map<String, dynamic>));
            },
          );
        },
        onStompError: (_) => _dropped(),
        onWebSocketError: (_) => _dropped(),
        onWebSocketDone: _dropped,
        onDisconnect: (_) => _dropped(),
      ),
    );
    _client = client;
    client.activate();
  }

  void _dropped() {
    _connected.value = false;
    if (_closed || _retry?.isActive == true) return;
    _failures++;
    _client?.deactivate();
    // 2 s, 4 s, 8 s … up to 30 s.
    final delay = Duration(seconds: (1 << _failures.clamp(1, 5)).clamp(2, 30));
    _retry = Timer(delay, _start);
  }

  @override
  void close() {
    _closed = true;
    _retry?.cancel();
    _client?.deactivate();
    _updates.close();
    _connected.dispose();
  }
}

final liveConnectorProvider = Provider<LiveConnector>((ref) {
  final auth = ref.read(authControllerProvider.notifier);
  return (driveId) => StompLiveConnection(driveId, () => auth.accessToken, auth.refreshAccessToken);
});
