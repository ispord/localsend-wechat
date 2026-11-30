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

  Future<Directory> _getDownloadDir() async {
    if (Platform.isAndroid) {
      final dir = Directory('/storage/emulated/0/Download');
      if (await dir.exists()) return dir;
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

        client.listen(
          (data) async {
            if (!isHeaderRead) {
              buffer.addAll(data);
              final str = utf8.decode(buffer, allowMalformed: true);
              final endIndex = str.indexOf('\r\n');
              
              if (endIndex != -1) {
                header = str.substring(0, endIndex);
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
                    
                    final dir = await _getDownloadDir();
                    receivingFile = File('${dir.path}/$fileName');
                    fileSink = receivingFile!.openWrite();

                    // 处理头部的残余字节
                    final headerBytesLength = utf8.encode(header).length + 2; // +2 是 \r\n
                    final remainingData = buffer.sublist(headerBytesLength);
                    
                    if (remainingData.isNotEmpty) {
                      fileSink!.add(remainingData);
                      receivedBytes += remainingData.length;
                    }

                    // 立刻推送到 UI 触发刷新（此时虽然文件还没写完，但会先显示占位）
                    addMessage(ChatMessage(
                      text: '[文件] $fileName',
                      isMe: false,
                      senderIp: clientIp,
                      isFile: true,
                      filePath: receivingFile!.path,
                    ));
                  }
                }
                buffer.clear();
              }
            } else {
              // 持续接收文件本体数据
              if (fileSink != null) {
                fileSink!.add(data);
                receivedBytes += data.length;
                if (receivedBytes >= totalBytes) {
                  await fileSink!.flush();
                  await fileSink!.close();
                  fileSink = null;
                  receivingFile = null;
                  
                  // 写完后再推一次状态，触发 UI 重绘（加载出真实的图片/视频缩略图）
                  addMessage(ChatMessage(
                    text: '[文件] 接收完成',
                    isMe: false,
                    senderIp: clientIp,
                    isFile: true,
                    filePath: receivingFile?.path,
                  )); 
                  
                  // 实际上我们通过下面这个方法去触发局部刷新
                  state = ChatState(messages: [...state.messages]);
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
    // 如果要发给自己，说明是本地发送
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
      
      final socket = await Socket.connect(ip, 8080, timeout: const Duration(seconds: 5));
      socket.write('FILE:$fileName|$fileSize\r\n');
      
      // 使用流式写入，避免大文件爆内存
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
