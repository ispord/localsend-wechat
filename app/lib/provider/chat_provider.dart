import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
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
  
  // 新增：传输进度和速度
  double progress; 
  String speed;

  ChatMessage({
    required this.text,
    required this.isMe,
    required this.senderIp,
    this.isFile = false,
    this.filePath,
    this.progress = 0.0,
    this.speed = '',
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  // 用于浅拷贝更新进度
  ChatMessage copyWith({double? progress, String? speed}) {
    return ChatMessage(
      text: text,
      isMe: isMe,
      senderIp: senderIp,
      isFile: isFile,
      filePath: filePath,
      timestamp: timestamp,
      progress: progress ?? this.progress,
      speed: speed ?? this.speed,
    );
  }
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

  Future<Directory> _getSafeDir() async {
    if (Platform.isAndroid) {
      return await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
    } else {
      final downloads = await getDownloadsDirectory();
      if (downloads != null) return downloads;
      return await getApplicationDocumentsDirectory();
    }
  }

  void _startListening() async {
    try {
      _serverSocket = await ServerSocket.bind(InternetAddress.anyIPv4, 8080);
      _serverSocket!.listen((Socket client) async {
        final clientIp = client.remoteAddress.address;
        String header = "";
        bool isHeaderRead = false;
        File? receivingFile;
        IOSink? fileSink;
        int receivedBytes = 0;
        int totalBytes = 0;
        List<int> buffer = [];
        String msgId = ''; // 用于精确定位气泡

        client.listen(
          (data) async {
            if (!isHeaderRead) {
              buffer.addAll(data);
              int separatorIndex = -1;
              for (int i = 0; i < buffer.length - 1; i++) {
                if (buffer[i] == 13 && buffer[i + 1] == 10) {
                  separatorIndex = i;
                  break;
                }
              }

              if (separatorIndex != -1) {
                header = utf8.decode(buffer.sublist(0, separatorIndex));
                isHeaderRead = true;
                
                if (header.startsWith('TEXT:')) {
                  addMessage(ChatMessage(text: header.substring(5), isMe: false, senderIp: clientIp));
                  client.destroy();
                  return;
                } else if (header.startsWith('FILE:')) {
                  final parts = header.substring(5).split('|');
                  if (parts.length == 2) {
                    final fileName = parts[0];
                    totalBytes = int.parse(parts[1]);
                    
                    final dir = await _getSafeDir();
                    receivingFile = File('${dir.path}/$fileName');
                    fileSink = receivingFile!.openWrite();

                    final remainingData = buffer.sublist(separatorIndex + 2);
                    if (remainingData.isNotEmpty) {
                      fileSink!.add(remainingData);
                      receivedBytes += remainingData.length;
                    }

                    final msg = ChatMessage(
                      text: '[文件] $fileName',
                      isMe: false,
                      senderIp: clientIp,
                      isFile: true,
                      filePath: receivingFile!.path,
                      progress: 0.0,
                    );
                    msgId = DateTime.now().microsecondsSinceEpoch.toString();
                    addMessage(msg);
                  }
                }
                buffer.clear();
              }
            } else {
              if (fileSink != null) {
                fileSink!.add(data);
                receivedBytes += data.length;
                
                // 计算接收进度
                final p = receivedBytes / totalBytes;
                updateProgress(msgId, p);

                if (receivedBytes >= totalBytes) {
                  await fileSink!.flush();
                  await fileSink!.close();
                  fileSink = null;
                  receivingFile = null;
                  updateProgress(msgId, 1.0);
                  client.destroy();
                }
              }
            }
          },
          onDone: () {
            fileSink?.close();
            client.destroy();
          },
          onError: (e) {
            fileSink?.close();
            debugPrint("Socket 接收错误: $e");
          },
        );
      });
    } catch (e) {
      debugPrint("端口绑定失败: $e");
    }
  }

  void addMessage(ChatMessage msg) {
    state = ChatState(messages: [...state.messages, msg]);
  }

  // 更新具体某条消息的进度
  void updateProgress(String msgId, double progress) {
    final index = state.messages.lastIndexWhere((m) => m.filePath != null && m.filePath!.contains(msgId));
    // 临时兼容没有 id 的情况，整体刷新
    bool changed = false;
    final newMessages = state.messages.map((m) {
      if (m.isFile && m.progress < 1.0 && m.isMe == false) {
        changed = true;
        return m.copyWith(progress: progress);
      }
      return m;
    }).toList();
    
    if (changed) {
      state = ChatState(messages: newMessages);
    }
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
    final msg = ChatMessage(text: '[文件] $fileName', isMe: true, senderIp: ip, isFile: true, filePath: filePath, progress: 0.0);
    addMessage(msg);

    try {
      final file = File(filePath);
      final fileSize = await file.length();
      
      final socket = await Socket.connect(ip, 8080, timeout: const Duration(seconds: 5));
      socket.write('FILE:$fileName|$fileSize\r\n');
      
      int sentBytes = 0;
      final startTime = DateTime.now().millisecondsSinceEpoch;

      // 分片读取发送，计算速度和进度
      final stream = file.openRead();
      await for (final chunk in stream) {
        socket.add(chunk);
        sentBytes += chunk.length;

        final currentTime = DateTime.now().millisecondsSinceEpoch;
        final elapsed = (currentTime - startTime) / 1000.0; // 秒
        
        if (elapsed > 0) {
          final speed = (sentBytes / elapsed) / 1024 / 1024; // MB/s
          final progress = sentBytes / fileSize;
          
          // 更新本地 UI
          final index = state.messages.indexOf(msg);
          if (index != -1) {
            state.messages[index] = msg.copyWith(
              progress: progress,
              speed: '${speed.toStringAsFixed(1)} MB/s',
            );
            state = ChatState(messages: [...state.messages]);
          }
        }
      }
      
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
