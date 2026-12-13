import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform, WebSocket;

import 'package:flutter/foundation.dart' show kIsWeb;

class PusherEvent {
  final String channel;
  final String event;
  final Map<String, dynamic> data;

  const PusherEvent({
    required this.channel,
    required this.event,
    required this.data,
  });
}

/// Pure-Dart Pusher Channels WebSocket client (zero external dependencies).
class PusherRealtimeClient {
  final StreamController<PusherEvent> _controller =
      StreamController<PusherEvent>.broadcast();
  final Set<String> _wantedChannels = {};
  final Set<String> _subscribedChannels = {};

  WebSocket? _socket;
  Timer? _keepaliveTimer;
  Timer? _reconnectTimer;
  String? _key;
  String? _cluster;
  String? _socketId;
  Future<String?> Function(String socketId, String channel)? _authProvider;
  bool _disposed = false;
  int _reconnectAttempts = 0;

  Stream<PusherEvent> get events => _controller.stream;
  bool get isConnected => _socket != null && _socketId != null;

  static bool get _canUseSocket =>
      !kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST');

  Future<void> connect({
    required String key,
    required String cluster,
    required Future<String?> Function(String socketId, String channel)
        authProvider,
  }) async {
    if (_disposed || !_canUseSocket) return;
    if (key.trim().isEmpty || cluster.trim().isEmpty) return;

    final sameTarget = _key == key && _cluster == cluster;
    _key = key;
    _cluster = cluster;
    _authProvider = authProvider;

    if (sameTarget && _socket != null) return;
    await _openSocket();
  }

  Future<void> _openSocket() async {
    if (_disposed || !_canUseSocket) return;
    final key = _key;
    final cluster = _cluster;
    if (key == null || cluster == null) return;

    _closeSocketOnly();
    final uri =
        'wss://ws-$cluster.pusher.com/app/$key?protocol=7&client=dart&version=1.0&flash=false';
    try {
      final ws = await WebSocket.connect(uri);
      if (_disposed) {
        await ws.close();
        return;
      }
      _socket = ws;
      _reconnectAttempts = 0;
      _keepaliveTimer = Timer.periodic(
        const Duration(seconds: 50),
        (_) => _sendRaw({'event': 'pusher:ping', 'data': {}}),
      );
      ws.listen(
        _onRawMessage,
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _onRawMessage(dynamic raw) {
    if (raw is! String || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final eventName = (decoded['event'] ?? '').toString();
      final channel = (decoded['channel'] ?? '').toString();

      Map<String, dynamic> dataMap = const {};
      final rawData = decoded['data'];
      if (rawData is String && rawData.isNotEmpty) {
        final inner = jsonDecode(rawData);
        if (inner is Map<String, dynamic>) dataMap = inner;
      } else if (rawData is Map<String, dynamic>) {
        dataMap = rawData;
      }

      if (eventName == 'pusher:connection_established') {
        _socketId = dataMap['socket_id']?.toString();
        _subscribedChannels.clear();
        for (final ch in _wantedChannels.toList()) {
          unawaited(_subscribeChannel(ch));
        }
        return;
      }

      if (eventName == 'pusher:ping') {
        _sendRaw({'event': 'pusher:pong', 'data': {}});
        return;
      }

      if (eventName == 'pusher:pong' ||
          eventName.startsWith('pusher_internal:')) {
        return;
      }

      if (!_controller.isClosed) {
        _controller.add(
          PusherEvent(channel: channel, event: eventName, data: dataMap),
        );
      }
    } catch (_) {}
  }

  void subscribe(String channel) {
    _wantedChannels.add(channel);
    if (isConnected && !_subscribedChannels.contains(channel)) {
      unawaited(_subscribeChannel(channel));
    }
  }

  Future<void> _subscribeChannel(String channel) async {
    final socketId = _socketId;
    if (socketId == null || _socket == null) return;
    if (_subscribedChannels.contains(channel)) return;

    String? auth;
    if (channel.startsWith('private-')) {
      final provider = _authProvider;
      if (provider == null) return;
      auth = await provider(socketId, channel);
      if (auth == null || auth.isEmpty) return;
    }

    _subscribedChannels.add(channel);
    _sendRaw({
      'event': 'pusher:subscribe',
      'data': {
        'channel': channel,
        if (auth != null) 'auth': auth,
      },
    });
  }

  void _sendRaw(Map<String, dynamic> payload) {
    try {
      _socket?.add(jsonEncode(payload));
    } catch (_) {}
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _closeSocketOnly();
    if (_reconnectTimer?.isActive == true) return;
    const delays = [1, 2, 4, 8, 15];
    final sec = delays[_reconnectAttempts.clamp(0, delays.length - 1)];
    _reconnectAttempts++;
    _reconnectTimer = Timer(Duration(seconds: sec), () {
      if (!_disposed) unawaited(_openSocket());
    });
  }

  void reconnectNow() {
    if (_disposed || !_canUseSocket) return;
    if (isConnected) return;
    _reconnectTimer?.cancel();
    _reconnectAttempts = 0;
    unawaited(_openSocket());
  }

  void _closeSocketOnly() {
    _keepaliveTimer?.cancel();
    _keepaliveTimer = null;
    _socketId = null;
    _subscribedChannels.clear();
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _closeSocketOnly();
    _controller.close();
  }
}
