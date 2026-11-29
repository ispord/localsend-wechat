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

  ChatMessage({
    required this.text,
    required this.isMe,
    required this.senderIp,
    this.isFile = false,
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
        final clientIp = client.remoteAddress.address;
        List<int> buffer = [];

        client.listen(
          (data) {
            buffer.addAll(data);
            // 简单的文本协议判断，如果包含 EOF 标记，则说明接收完毕
            if (data.contains(13)) { // 13 是回车符 \r
              final text = utf8.decode(buffer);
              if (text.startsWith('FILE:')) {
                // 文件消息
                final fileName = text.substring(5).trim();
                addMessage(ChatMessage(text: '[文件] $fileName', isMe: false, senderIp: clientIp, isFile: true));
              } else {
                // 普通文本消息
                addMessage(ChatMessage(text: text.trim(), isMe: false, senderIp: clientIp));
              }
              buffer.clear();
            }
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

  // 发送普通文字
  Future<void> sendMessage(String ip, String text) async {
    final msg = ChatMessage(text: text, isMe: true, senderIp: ip);
    addMessage(msg);

    try {
      final socket = await Socket.connect(ip, 8080, timeout: const Duration(seconds: 3));
      socket.write('$text\r'); // 加上回车符作为结束标记
      await socket.flush();
      socket.destroy();
    } catch (e) {
      debugPrint("发送失败: $e");
      throw Exception("发送失败");
    }
  }

  // 发送文件（只发送文件名，因为完整文件走 Socket 会阻塞，这里实现一个轻量通知）
  Future<void> sendFile(String ip, String fileName) async {
    final msg = ChatMessage(text: '[文件] $fileName', isMe: true, senderIp: ip, isFile: true);
    addMessage(msg);

    try {
      final socket = await Socket.connect(ip, 8080, timeout: const Duration(seconds: 3));
      socket.write('FILE:$fileName\r');
      await socket.flush();
      socket.destroy();
    } catch (e) {
      debugPrint("文件发送失败: $e");
      throw Exception("文件发送失败");
    }
  }

  @override
  void dispose() {
    _serverSubscription?.cancel();
    _serverSocket?.close();
    super.dispose();
  }
}
