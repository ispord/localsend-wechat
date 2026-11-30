import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

class ChatMessage {
  final String text;
  final bool isMe;
  final DateTime timestamp;
  final String senderIp;
  final bool isFile;
  final String? filePath; // <--- 关键点：必须有这个字段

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
      
      _serverSubscription = _serverSocket!.listen((Socket client) async {
        final clientIp = client.remoteAddress.address;
        List<int> buffer = [];

        client.listen(
          (data) {
            buffer.addAll(data);
            if (data.contains(13)) { // 13 是回车符
              final text = utf8.decode(buffer, allowMalformed: true).trim();
              if (text.startsWith('TEXT:')) {
                addMessage(ChatMessage(text: text.substring(5), isMe: false, senderIp: clientIp));
              } else if (text.startsWith('FILE:')) {
                final parts = text.substring(5).split('|');
                if (parts.length == 2) {
                  final fileName = parts[0];
                  final base64Data = parts[1];
                  _saveFile(clientIp, fileName, base64Data);
                }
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

  void _saveFile(String senderIp, String fileName, String base64Data) async {
    try {
      final bytes = base64Decode(base64Data);
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes);
      
      addMessage(ChatMessage(
        text: '[文件] $fileName',
        isMe: false,
        senderIp: senderIp,
        isFile: true,
        filePath: file.path,
      ));
    } catch (e) {
      debugPrint("保存文件失败: $e");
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

  Future<void> sendFile(String ip, String fileName, String filePath) async {
    final msg = ChatMessage(text: '[文件] $fileName', isMe: true, senderIp: ip, isFile: true, filePath: filePath);
    addMessage(msg);

    try {
      final file = File(filePath);
      final bytes = await file.readAsBytes();
      final base64Data = base64Encode(bytes);

      final socket = await Socket.connect(ip, 8080, timeout: const Duration(seconds: 3));
      socket.write('FILE:$fileName|$base64Data\r');
      await socket.flush();
      socket.destroy();
    } catch (e) {
      debugPrint("发送文件失败: $e");
      throw Exception("发送文件失败");
    }
  }

  @override
  void dispose() {
    _serverSubscription?.cancel();
    _serverSocket?.close();
    super.dispose();
  }
}
