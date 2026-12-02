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
  final String? filePath;
  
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
        double lastProgress = 0.0;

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

                    addMessage(ChatMessage(
                      text: '[文件] $fileName',
                      isMe: false,
                      senderIp: clientIp,
                      isFile: true,
                      filePath: receivingFile!.path,
                      progress: 0.0,
                    ));
                  }
                }
                buffer.clear();
              }
            } else {
              if (fileSink != null) {
                fileSink!.add(data);
                receivedBytes += data.length;
                
                final p = receivedBytes / totalBytes;
                if (p - lastProgress > 0.01 || p >= 1.0) {
                  lastProgress = p;
                  _updateLatestProgress(p);
                }

                if (receivedBytes >= totalBytes) {
                  await fileSink!.flush();
                  await fileSink!.close();
                  
                  // 【终极修复】：强制系统同步文件到硬盘，确保彻底释放占用
                  if (receivingFile != null && await receivingFile.exists()) {
                    final raf = await receivingFile.open(mode: FileMode.append);
                    await raf.close();
                  }
                  
                  fileSink = null;
                  receivingFile = null;
                  
                  final index = state.messages.lastIndexWhere((m) => m.isFile && m.progress < 1.0);
                  if (index != -1) {
                    state.messages[index].progress = 1.0;
                    state = ChatState(messages: [...state.messages]);
                  }
                  
                  client.destroy();
                }
                  
                  _updateLatestProgress(1.0);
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

  void _updateLatestProgress(double progress) {
    final index = state.messages.lastIndexWhere((m) => m.isFile && m.progress < 1.0);
    if (index != -1) {
      state.messages[index].progress = 1.0;
      state = ChatState(messages: [...state.messages]);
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
      double lastProgress = 0.0;

      final stream = file.openRead();
      await for (final chunk in stream) {
        socket.add(chunk);
        sentBytes += chunk.length;

        final currentTime = DateTime.now().millisecondsSinceEpoch;
        final elapsed = (currentTime - startTime) / 1000.0;
        
        if (elapsed > 0) {
          final speed = (sentBytes / elapsed) / 1024 / 1024;
          final progress = sentBytes / fileSize;
          
          if (progress - lastProgress > 0.01 || progress >= 1.0) {
            lastProgress = progress;
            final index = state.messages.indexOf(msg);
            if (index != -1) {
              state.messages[index] = msg.copyWith(
                progress: progress > 1.0 ? 1.0 : progress,
                speed: '${speed.toStringAsFixed(1)} MB/s',
              );
              state = ChatState(messages: [...state.messages]);
            }
          }
        }
        
        await Future.delayed(const Duration(milliseconds: 1));
      }
      
      await socket.flush();
      socket.destroy();

      final index = state.messages.indexOf(msg);
      if (index != -1) {
        state.messages[index] = msg.copyWith(progress: 1.0);
        state = ChatState(messages: [...state.messages]);
      }
      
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
