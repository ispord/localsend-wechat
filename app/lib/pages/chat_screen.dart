import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

class ChatMessage {
  final String text;
  final bool isMe;
  final DateTime timestamp;

  ChatMessage({
    required this.text,
    required this.isMe,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

class ChatScreen extends StatefulWidget {
  final String deviceName;
  final String deviceIp;

  const ChatScreen({super.key, required String this.deviceName, required String this.deviceIp});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final List<ChatMessage> _messages = [];
  final ScrollController _scrollController = ScrollController();

  // 1. 发送文字（打包成虚拟文件）
  void _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _messages.add(ChatMessage(text: text, isMe: true));
    });
    _controller.clear();
    _scrollToBottom();

    try {
      // 把文本转成字节
      final bytes = Uint8List.fromList(utf8.encode(text));
      
      // 伪装成一个文本文件
      final crossFile = CrossFile(
        name: 'message_${DateTime.now().millisecondsSinceEpoch}.txt',
        size: bytes.length,
        fileType: FileType.text,
        bytes: bytes,
        lastModified: DateTime.now(),
      );

      // 调用原版的发送引擎
      final ref = context.ref;
      final sessionId = await ref.notifier(sendProvider).startSession(
        target: targetDevice, // 这里需要原版的 Device 对象，由于我们传的是 IP，得想办法转换
        files: [crossFile],
        background: false,
      );
    } catch (e) {
      debugPrint("发送失败: $e");
    }
  }
  
  // ... 省略 UI 代码，我们马上补全
}
