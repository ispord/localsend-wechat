import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';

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
  
  // 用于接收消息的 ServerSocket
  ServerSocket? _serverSocket;
  // 监听端口的 StreamSubscription
  StreamSubscription? _serverSubscription;

  @override
  void initState() {
    super.initState();
    _startListening();
  }

  @override
  void dispose() {
    _serverSubscription?.cancel();
    _serverSocket?.close();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // 启动本地服务器监听（端口 8080）
  void _startListening() async {
    try {
      // 绑定所有网卡的 8080 端口，这样局域网内其他设备才能连进来
      _serverSocket = await ServerSocket.bind(InternetAddress.anyIPv4, 8080);
      debugPrint("监听端口 8080 启动成功");
      
      _serverSubscription = _serverSocket!.listen((Socket client) {
        // 收到连接后读取数据
        client.listen(
          (data) {
            final text = utf8.decode(data);
            setState(() {
              _messages.add(ChatMessage(text: text, isMe: false));
            });
            _scrollToBottom();
          },
          onDone: () {
            client.destroy();
          },
          onError: (e) {
            debugPrint("Socket 错误: $e");
          },
        );
      });
    } catch (e) {
      debugPrint("端口绑定失败: $e");
    }
  }

  // 通过 Socket 发送文字
  void _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _messages.add(ChatMessage(text: text, isMe: true));
    });
    _controller.clear();
    _scrollToBottom();

    try {
      // 连接对方的 8080 端口
      final socket = await Socket.connect(widget.deviceIp, 8080, timeout: const Duration(seconds: 3));
      socket.write(text);
      await socket.flush();
      socket.destroy();
    } catch (e) {
      debugPrint("发送失败: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('发送失败，对方可能没有打开聊天界面或不在线')),
        );
      }
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.deviceName),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                return Align(
                  alignment: msg.isMe ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: msg.isMe ? Colors.green[400] : Colors.grey[200],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      msg.text,
                      style: TextStyle(
                        color: msg.isMe ? Colors.white : Colors.black87,
                        fontSize: 16,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              border: Border(top: BorderSide(color: Colors.grey.shade300)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      hintText: '输入消息...',
                      border: InputBorder.none,
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send, color: Colors.green),
                  onPressed: _sendMessage,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
