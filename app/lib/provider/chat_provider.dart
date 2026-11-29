import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart'; // 增加这行
import 'package:refena_flutter/refena_flutter.dart';

class ChatMessage {
  final String text;
  final bool isMe;
  final DateTime timestamp;
  final String senderIp;

  ChatMessage({
    required this.text,
    required this.isMe,
    required this.senderIp,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

class ChatState {
  final List<ChatMessage> messages;
  ChatState({required this.messages});
}

// 全局的聊天状态 Provider
final chatProvider = NotifierProvider<ChatNotifier, ChatState>((ref) {
  return ChatNotifier();
});

class ChatNotifier extends Notifier<ChatState> {
  ServerSocket? _serverSocket;
  StreamSubscription? _serverSubscription;

  @override
  ChatState init() {
    _startListening();
    return ChatState(messages: []);
  }

  void _startListening() async {
    try {
      _serverSocket = await ServerSocket.bind(InternetAddress.anyIPv4, 8080);
      debugPrint("全局监听端口 8080 启动成功");
      
      _serverSubscription = _serverSocket!.listen((Socket client) {
        // 获取对方的 IP
        final clientIp = client.remoteAddress.address;
        
        client.listen(
          (data) {
            final text = utf8.decode(data);
            addMessage(ChatMessage(text: text, isMe: false, senderIp: clientIp));
          },
          onDone: () => client.destroy(),
          onError: (e) => debugPrint("Socket 错误: $e"),
        );
      });
    } catch (e) {
      debugPrint("端口绑定失败: $e");
    }
  }

  void addMessage(ChatMessage msg) {
    state = ChatState(messages: [...state.messages, msg]);
  }

  Future<void> sendMessage(String ip, String text) async {
    final msg = ChatMessage(text: text, isMe: true, senderIp: ip);
    addMessage(msg);

    try {
      final socket = await Socket.connect(ip, 8080, timeout: const Duration(seconds: 3));
      socket.write(text);
      await socket.flush();
      socket.destroy();
    } catch (e) {
      debugPrint("发送失败: $e");
      throw Exception("发送失败");
    }
  }

  @override
  void dispose() {
    _serverSubscription?.cancel();
    _serverSocket?.close();
    super.dispose();
  }
}
