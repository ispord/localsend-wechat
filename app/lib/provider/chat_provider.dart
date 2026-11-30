import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:refena_flutter/refena_flutter.dart';

class ChatMessage {
  final String text;
  final bool isMe;
  final DateTime timestamp;
  final String senderIp;
  final bool isFile;
  final String? filePath;

  ChatMessage({
    required this.text,
    required this.isMe,
    required this.senderIp,
    this.isFile = false,
    this.filePath,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

class ChatState {
  final List<ChatMessage> messages;
  ChatState({required this.messages});
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>((ref) {
  return ChatNotifier();
});

class ChatNotifier extends Notifier<ChatState> {
  ServerSocket? _serverSocket;

  @override
  ChatState init() {
    _startListening();
    return ChatState(messages: []);
  }

  // 这个全局监听只用来收纯文字！文件交给原版底层了！
  void _startListening() async {
    try {
      _serverSocket = await ServerSocket.bind(InternetAddress.anyIPv4, 8080);
      _serverSocket!.listen((Socket client) async {
        final clientIp = client.remoteAddress.address;
        List<int> buffer = [];

        client.listen(
          (data) {
            buffer.addAll(data);
            if (data.contains(13)) { // 回车符
              final text = utf8.decode(buffer, allowMalformed: true).trim();
              if (text.startsWith('TEXT:')) {
                addMessage(ChatMessage(text: text.substring(5), isMe: false, senderIp: clientIp));
              }
              buffer.clear();
            }
          },
          onDone: () => client.destroy(),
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
      socket.write('TEXT:$text\r');
      await socket.flush();
      socket.destroy();
    } catch (e) {
      debugPrint("发送失败: $e");
      throw Exception("发送失败");
    }
  }

  @override
  void dispose() {
    _serverSocket?.close();
    super.dispose();
  }
}
