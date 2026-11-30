import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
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

  void _startListening() async {
    try {
      _serverSocket = await ServerSocket.bind(InternetAddress.anyIPv4, 8080);
      debugPrint("全局监听端口 8080 启动成功");
      
      _serverSocket!.listen((Socket client) async {
        final clientIp = client.remoteAddress.address;
        
        // 解析协议：如果是文本，第一行是 TEXT:xxx
        // 如果是文件，第一行是 FILE:文件名|大小
        String header = "";
        bool isHeaderRead = false;
        File? receivingFile;
        int receivedBytes = 0;
        int totalBytes = 0;

        client.listen(
          (data) async {
            if (!isHeaderRead) {
              // 读取数据，判断是否是第一行
              final str = utf8.decode(data, allowMalformed: true);
              final endIndex = str.indexOf('\r\n');
              if (endIndex != -1) {
                header = str.substring(0, endIndex);
                isHeaderRead = true;
                
                if (header.startsWith('TEXT:')) {
                  addMessage(ChatMessage(text: header.substring(5), isMe: false, senderIp: clientIp));
                  client.destroy();
                } else if (header.startsWith('FILE:')) {
                  final parts = header.substring(5).split('|');
                  if (parts.length == 2) {
                    final fileName = parts[0];
                    totalBytes = int.parse(parts[1]);
                    
                    final dir = await getApplicationDocumentsDirectory();
                    receivingFile = File('${dir.path}/$fileName');
                    final sink = receivingFile!.openWrite();

                    // 处理第一行之后残余的字节
                    final remainingData = str.substring(endIndex + 2);
                    if (remainingData.isNotEmpty) {
                      final bytes = utf8.encode(remainingData);
                      sink.add(bytes);
                      receivedBytes += bytes.length;
                    }

                    // 创建气泡
                    addMessage(ChatMessage(
                      text: '[文件] $fileName',
                      isMe: false,
                      senderIp: clientIp,
                      isFile: true,
                      filePath: receivingFile!.path,
                    ));
                  }
                }
              }
            } else {
              // 后续都是文件的数据流，直接写入文件
              if (receivingFile != null) {
                receivingFile!.writeAsBytesSync(data, mode: FileMode.append);
                receivedBytes += data.length;
                if (receivedBytes >= totalBytes) {
                  client.destroy();
                  receivingFile = null;
                }
              }
            }
          },
          onDone: () {
            client.destroy();
          },
          onError: (e) => debugPrint("Socket 接收错误: $e"),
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
      socket.write('TEXT:$text\r\n');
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
      final fileSize = await file.length();
      
      final socket = await Socket.connect(ip, 8080, timeout: const Duration(seconds: 3));
      // 先发送文件头
      socket.write('FILE:$fileName|$fileSize\r\n');
      
      // 以流的形式发送文件内容，不占用大量内存
      await socket.addStream(file.openRead());
      await socket.flush();
      socket.destroy();
    } catch (e) {
      debugPrint("发送文件失败: $e");
      throw Exception("发送文件失败");
    }
  }

  @override
  void dispose() {
    _serverSocket?.close();
    super.dispose();
  }
}
