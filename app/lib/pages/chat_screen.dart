import 'dart:async';
import 'dart:io';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart' as plugin;
import 'package:flutter/material.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/provider/chat_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/util/native/cross_file_converters.dart';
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

  // 统一的发文件逻辑（支持点选和拖拽）
  void _sendFiles(List<File> files) async {
    if (files.isEmpty) return;

    final devices = ref.read(nearbyDevicesProvider.select((s) => s.devices)).values.toList();
    final targetDevice = devices.where((d) => d.ip == widget.deviceIp).firstOrNull;
    if (targetDevice == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('设备已离线')));
      return;
    }

    final List<CrossFile> crossFiles = [];
    for (var file in files) {
      final cross = await CrossFileConverters.convertXFile(XFile(file.path));
      crossFiles.add(cross);
      
      // 本地聊天界面先显示气泡
      ref.notifier(chatProvider).addMessage(
        ChatMessage(
          text: '[文件] ${file.uri.pathSegments.last}',
          isMe: true,
          senderIp: widget.deviceIp,
          isFile: true,
          filePath: file.path, // 本地直接显示原路径
        )
      );
    }
    _scrollToBottom();

    try {
      // 借用原版底层极速传输！
      await ref.notifier(sendProvider).startSession(
        target: targetDevice,
        files: crossFiles,
        background: true, // true 表示静默后台传输，不弹原版弹窗
      );
    } catch (e) {
      debugPrint("底层发送失败: $e");
    }
  }

  void _pickAndSendFile() async {
    try {
      final result = await plugin.FilePicker.pickFiles(allowMultiple: true);
      if (result == null || result.files.isEmpty) return;
      
      final files = result.files.map((f) => File(f.path!)).toList();
      _sendFiles(files);
    } catch (e) {
      debugPrint("选择文件失败: $e");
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

    return DropTarget(
      onDragDone: (detail) async {
        // 拖拽进入窗口
        if (detail.files.isNotEmpty) {
          final files = detail.files.map((xfile) => File(xfile.path)).toList();
          _sendFiles(files);
        }
      },
      child: Scaffold(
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
                      // 去掉文字的背景色，只留图片/视频的圆角
                      padding: msg.isFile ? const EdgeInsets.all(2) : const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      decoration: BoxDecoration(
                        color: msg.isFile ? (msg.isMe ? Colors.green[400] : Colors.grey[200]) : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: msg.isFile && msg.filePath != null
                          ? (isImg
                              ? _buildImage(msg)
                              : isVid
                                  ? _buildVideo(msg)
                                  : _buildFile(msg))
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
      ),
    );
  }

  Widget _buildText(ChatMessage msg) {
    return Text(
      msg.text,
      style: TextStyle(
        color: msg.isMe ? Colors.green[700] : Colors.black87,
        fontSize: 16,
      ),
    );
  }

  Widget _buildImage(ChatMessage msg) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.file(
        File(msg.filePath!),
        width: 200,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildFile(msg),
      ),
    );
  }

  Widget _buildVideo(ChatMessage msg) {
    return GestureDetector(
      onTap: () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => VideoPlayerPage(videoPath: msg.filePath!)));
      },
      child: Container(
        width: 200,
        height: 120,
        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
        child: const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 50)),
      ),
    );
  }

  Widget _buildFile(ChatMessage msg) {
    return InkWell(
      onTap: () async {
        if (msg.filePath != null) await OpenFile.open(msg.filePath!);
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
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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
    _controller = VideoPlayerController.file(File(widget.videoPath))..initialize().then((_) {
      setState(() {});
      _controller.play();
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
      appBar: AppBar(backgroundColor: Colors.transparent, iconTheme: const IconThemeData(color: Colors.white)),
      body: Center(
        child: _controller.value.isInitialized
            ? AspectRatio(aspectRatio: _controller.value.aspectRatio, child: VideoPlayer(_controller))
            : const CircularProgressIndicator(color: Colors.white),
      ),
    );
  }
}
