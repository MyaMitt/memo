import 'dart:async';
import 'dart:convert';
// removed dart:html import
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

void main() {
  runApp(const MemoApp());
}

class MemoApp extends StatelessWidget {
  const MemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Memo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.amber),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: const MemoScreen(),
    );
  }
}

class MemoScreen extends StatefulWidget {
  const MemoScreen({super.key});

  @override
  State<MemoScreen> createState() => _MemoScreenState();
}

class _MemoScreenState extends State<MemoScreen> {
  final TextEditingController _controller = TextEditingController();
  WebSocketChannel? _channel;
  String? _roomId;
  String? _userId;
  Timer? _syncTimer;
  bool _hasUnsentChanges = false;
  bool _isUpdatingFromRemote = false;

  @override
  void initState() {
    super.initState();
    _initParams();
    _connectWebSocket();

    _controller.addListener(_onTextChanged);

    // 2초마다 통신: 밀린 변경사항이 있으면 소켓으로 전송
    _syncTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _sendUpdateIfNeeded();
    });
  }

  void _initParams() {
    // 쿼리 매개변수 확인 (sessionId, roomId 모두 대응)
    final uri = Uri.base;
    final params = uri.queryParameters;

    _roomId = params['sessionId'] ?? params['sessionid'] ?? params['roomId'];
    _userId = params['userId'] ?? params['userid'];

    // Unreal 브라우저가 강제로 주입하는 환경변수가 혹시 있다면 대비
    _roomId ??= 'test-room';
    _userId ??= 'test-user';

    debugPrint('Memo start -> roomId: $_roomId, userId: $_userId');
  }

  void _connectWebSocket() {
    final host = Uri.base.host;
    late final Uri wsUrl;

    if (host.isEmpty) {
      // 로컬 개발 모드 fallback
      wsUrl = Uri.parse("ws://10.2.52.122:8080/ws/");
    } else {
      final scheme = Uri.base.scheme == 'https' ? 'wss' : 'ws';
      final port = Uri.base.port;
      final portStr = (port != 0 && port != 80 && port != 443) ? ':$port' : '';
      wsUrl = Uri.parse('$scheme://$host$portStr/ws/');
    }

    try {
      debugPrint('Connecting to WebSocket => $wsUrl');
      _channel = WebSocketChannel.connect(wsUrl);

      _channel!.ready.then((_) {
        debugPrint('✅ WS Connection EXACTLY OPENED! Sending join message...');
        _channel!.sink.add(jsonEncode({
          'type': 'join',
          'roomId': _roomId,
          'userId': _userId,
        }));
      }).catchError((err) {
        debugPrint('❌ WS Connection Failed at ready state: $err');
      });

      _channel!.stream.listen((message) {
        debugPrint('📥 WS Received RAW: $message');
        try {
          final data = jsonDecode(message);
          _handleServerMessage(data);
        } catch (e) {
          debugPrint('Error parsing message: $e');
        }
      }, onError: (error) {
        debugPrint('❌ WebSocket Error Stream: $error');
      }, onDone: () {
        debugPrint('🛑 WebSocket Connection Closed.');
      });
    } catch (e) {
      debugPrint('❌ WebSocket Connection Exception: $e');
    }
  }

  void _handleServerMessage(Map<String, dynamic> data) {
    final type = data['type'];

    if (type == 'init_memo') {
      final content = data['content'] as String?;
      if (content != null) {
        _applyRemoteText(content);
      }
    } else if (type == 'update_memo') {
      final content = data['content'] as String?;
      if (content != null && content != _controller.text) {
        _applyRemoteText(content);
      }
    }
  }

  void _applyRemoteText(String newText) {
    if (_controller.text != newText) {
      // ★ 동시 편집 방지: 로컬에서 편집 중(미전송 변경 있음)이면 원격 업데이트 스킵
      if (_hasUnsentChanges) {
        debugPrint('[Memo] Skipping remote update - local changes pending');
        return;
      }
      _isUpdatingFromRemote = true;
      // 현재 포커스 유지 처리
      var selection = _controller.selection;
      _controller.text = newText;
      if (selection.baseOffset <= newText.length) {
        _controller.selection = selection;
      } else {
        _controller.selection = TextSelection.collapsed(offset: newText.length);
      }
      // 마이크로태스크를 사용하여 플래그 해제 지연
      Future.microtask(() {
        _isUpdatingFromRemote = false;
      });
    }
  }

  void _onTextChanged() {
    if (_isUpdatingFromRemote) return;
    // 변경사항이 생겼음을 플래그로만 기록
    _hasUnsentChanges = true;
  }

  void _sendUpdateIfNeeded() {
    if (_hasUnsentChanges && _channel != null && _roomId != null) {
      debugPrint('WS Send => [update_memo]: ${_controller.text}');
      _channel!.sink.add(jsonEncode({
        'type': 'update_memo',
        'roomId': _roomId,
        'userId': _userId,
        'content': _controller.text,
      }));
      _hasUnsentChanges = false; // 전송 후엔 플래그 초기화
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _channel?.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: SizedBox(
          width: 620.0,
          height: 580.0,
          child: Container(
            color: Colors.white,
            child: TextField(
              controller: _controller,
              maxLines: null,
              expands: true,
              keyboardType: TextInputType.multiline,
              textAlignVertical: TextAlignVertical.top,
              decoration: const InputDecoration(
                border: InputBorder.none,
                contentPadding: EdgeInsets.all(16.0),
                hintText: '메모를 입력하세요...',
                hintStyle: TextStyle(color: Colors.black38),
              ),
              style: const TextStyle(
                fontSize: 18.0,
                color: Colors.black87,
                height: 1.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
