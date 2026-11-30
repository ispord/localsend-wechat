import 'dart:async';
import 'dart:io';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart' as plugin;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/provider/chat_provider.dart';
import 'package:open_file/open_file.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:video_player/video_player.dart';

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
  int _lastMessageCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  void _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    try {
      await ref.notifier(chatProvider).sendMessage(widget.deviceIp, text);
    } catch (e) {}
    _scrollToBottom();
  }

  void _sendFiles(List<File> files) async {
    if (files.isEmpty) return;
    for (var file in files) {
      final fileName = file.uri.pathSegments.last;
      try {
        await ref.notifier(chatProvider).sendFile(widget.deviceIp, fileName, file.path);
      } catch (e) {
        debugPrint("发送失败: $e");
      }
    }
    _scrollToBottom();
  }

  void _pickAndSendFile() async {
    try {
      final result = await plugin.FilePicker.pickFiles(allowMultiple: true);
      if (result == null || result.files.isEmpty) return;
      final files = result.files.map((f) => File(f.path!)).toList();
      _sendFiles(files);
    } catch (e) {
      debugPrint("选择失败: $e");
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

// ... 前面代码保持不变

  bool _isImage(String fileName) {
    final ext = fileName.toLowerCase();
    return ext.endsWith('.png') || ext.endsWith('.jpg') || ext.endsWith('.jpeg') || ext.endsWith('.gif') || ext.endsWith('.webp');
  }

  // 新增：判断是不是 TS 等不支持的格式
  bool _isUnsupportedVideo(String fileName) {
    final ext = fileName.toLowerCase();
    return ext.endsWith('.ts') || ext.endsWith('.m2ts') || ext.endsWith('.flv');
  }

  bool _isVideo(String fileName) {
    final ext = fileName.toLowerCase();
    return ext.endsWith('.mp4') || ext.endsWith('.mov') || ext.endsWith('.avi') || ext.endsWith('.mkv');
  }

  // ... build 方法里修改判断逻辑

  @override
  Widget build(BuildContext context) {
    final allMessages = context.watch(chatProvider).messages;
    final currentMessages = allMessages.where((m) {
      return m.senderIp == widget.deviceIp || (m.isMe && m.senderIp == widget.deviceIp);
    }).toList();

    if (currentMessages.length > _lastMessageCount) {
      _lastMessageCount = currentMessages.length;
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }

    return DropTarget(
      onDragDone: (detail) async {
        if (detail.files.isNotEmpty) {
          final files = detail.files.map((xfile) => File(xfile.path)).toList();
          _sendFiles(files);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.deviceName), centerTitle: true),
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
                  // 新增：特殊格式判断
                  final isUnsupportedVid = _isUnsupportedVideo(msg.text);

                  return Align(
                    alignment: msg.isMe ? Alignment.centerRight : Alignment.centerLeft,
                    child: GestureDetector(
                      onLongPress: () => _showContextMenu(context, msg),
                      onSecondaryTap: () => _showContextMenu(context, msg),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: msg.isFile ? const EdgeInsets.all(2) : const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(
                          color: msg.isFile ? (msg.isMe ? Colors.green[400] : Colors.grey[200]) : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: msg.isFile && msg.filePath != null
                            ? (isImg 
                                ? _buildImage(msg) 
                                : isVid 
                                    ? _buildVideo(msg) 
                                    : isUnsupportedVid 
                                        ? _buildUnsupportedVideo(msg) // 特殊处理不支持格式
                                        : _buildFile(msg))
                            : _buildText(msg),
                      ),
                    ),
                  );
                },
              ),
            ),
            // ... 输入框等代码保持不变
          ],
        ),
      ),
    );
  }

  // 专门渲染不支持的视频格式（带播放图标的提示）
  Widget _buildUnsupportedVideo(ChatMessage msg) {
    return InkWell(
      onTap: () async {
        // 用手机系统自带的播放器打开，兼容性无限大
        try {
          await OpenFile.open(msg.filePath!);
        } catch (e) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('无法打开该视频: $e')));
        }
      },
      child: Container(
        width: 200,
        height: 120,
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Icon(Icons.movie, color: Colors.white54, size: 40),
            const Positioned(
              bottom: 8,
              child: Text(
                '点击外部播放器打开',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
            const Icon(Icons.play_circle_fill, color: Colors.white, size: 50),
          ],
        ),
      ),
    );
  }
