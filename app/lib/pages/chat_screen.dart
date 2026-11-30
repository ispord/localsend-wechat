import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart' as plugin;
import 'package:flutter/material.dart';
import 'package:localsend_app/provider/chat_provider.dart';
import 'package:open_file/open_file.dart'; // 用于打开文件
import 'package:refena_flutter/refena_flutter.dart';
import 'package:video_player/video_player.dart'; // 用于播放视频

class ChatScreen extends StatefulWidget {
  final String deviceName;
  final String deviceIp;

  const ChatScreen({super.key, required String this.deviceName, required String this.deviceIp});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with Refena {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  void _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    _controller.clear();
    _scrollToBottom();

    try {
      await ref.notifier(chatProvider).sendMessage(widget.deviceIp, text);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('发送失败，对方可能不在线')),
        );
      }
    }
  }

  void _pickAndSendFile() async {
    try {
      final result = await plugin.FilePicker.platform.pickFiles(allowMultiple: false);
      if (result == null || result.files.isEmpty) return;
      
      final file = result.files.first;
      if (file.path == null || file.name.isEmpty) return;

      await ref.notifier(chatProvider).sendFile(widget.deviceIp, file.name, file.path!);
      
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('文件发送失败: $e')),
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

  // 判断文件类型
  bool _isImage(String fileName) {
    final ext = fileName.toLowerCase();
    return ext.endsWith('.png') || ext.endsWith('.jpg') || ext.endsWith('.jpeg') || ext.endsWith('.gif') || ext.endsWith('.webp');
  }

  bool _isVideo(String fileName) {
    final ext = fileName.toLowerCase();
    return ext.endsWith('.mp4') || ext.endsWith('.mov') || ext.endsWith('.avi') || ext.endsWith('.mkv');
  }

  @override
  Widget build(BuildContext context) {
    final allMessages = context.watch(chatProvider).messages;
    final currentMessages = allMessages.where((m) {
      return m.senderIp == widget.deviceIp || (m.isMe && m.senderIp == widget.deviceIp);
    }).toList();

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
              itemCount: currentMessages.length,
              itemBuilder: (context, index) {
                final msg = currentMessages[index];
                final isImg = _isImage(msg.text);
                final isVid = _isVideo(msg.text);

                return Align(
                  alignment: msg.isMe ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: msg.isMe ? Colors.green[400] : Colors.grey[200],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: msg.isFile && msg.filePath != null
                        ? (isImg
                            ? _buildImage(msg)
                            : isVid
                                ? _buildVideo(msg)
                                : _buildFile(msg)) // 如果是视频显示播放器，普通文件显示可点击的文件名
                        : _buildText(msg),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border(top: BorderSide(color: Colors.grey.shade300)),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, color: Colors.grey),
                    iconSize: 28,
                    onPressed: _pickAndSendFile,
                  ),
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
          ),
        ],
      ),
    );
  }

  // 渲染普通文字
  Widget _buildText(ChatMessage msg) {
    return Text(
      msg.text,
      style: TextStyle(
        color: msg.isMe ? Colors.white : Colors.black87,
        fontSize: 16,
      ),
    );
  }

  // 渲染图片
  Widget _buildImage(ChatMessage msg) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.file(
        File(msg.filePath!),
        width: 200,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return _buildFile(msg);
        },
      ),
    );
  }

  // 渲染视频（点击可以全屏播放）
  Widget _buildVideo(ChatMessage msg) {
    return GestureDetector(
      onTap: () {
        // 点击视频跳转到全屏播放页
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => VideoPlayerPage(videoPath: msg.filePath!),
          ),
        );
      },
      child: Container(
        width: 200,
        height: 120,
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Center(
          child: Icon(Icons.play_circle_fill, color: Colors.white, size: 50),
        ),
      ),
    );
  }

  // 渲染普通文件（点击可以调用系统应用打开）
  Widget _buildFile(ChatMessage msg) {
    return InkWell(
      onTap: () async {
        if (msg.filePath != null) {
          await OpenFile.open(msg.filePath!); // 调用系统默认应用打开文件
        }
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.insert_drive_file, color: msg.isMe ? Colors.white : Colors.grey[600], size: 20),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              msg.text,
              style: TextStyle(
                color: msg.isMe ? Colors.white : Colors.black87,
                fontSize: 16,
                decoration: TextDecoration.underline, // 给个下划线提示可点击
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// 简单的视频全屏播放页面
class VideoPlayerPage extends StatefulWidget {
  final String videoPath;
  const VideoPlayerPage({super.key, required this.videoPath});

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  late VideoPlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(File(widget.videoPath))
      ..initialize().then((_) {
        setState(() {});
        _controller.play(); // 自动播放
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: _controller.value.isInitialized
            ? AspectRatio(
                aspectRatio: _controller.value.aspectRatio,
                child: VideoPlayer(_controller),
              )
            : const CircularProgressIndicator(color: Colors.white),
      ),
    );
  }
}
