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
    Future.delayed(const Duration(milliseconds: 50), () {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
    Future.delayed(const Duration(milliseconds: 300), () {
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
    return ext.endsWith('.mp4') || ext.endsWith('.mov') || ext.endsWith('.avi') || ext.endsWith('.mkv') || ext.endsWith('.ts');
  }

  @override
  Widget build(BuildContext context) {
    final allMessages = context.watch(chatProvider).messages;
    final currentMessages = allMessages.where((m) {
      return m.senderIp == widget.deviceIp || (m.isMe && m.senderIp == widget.deviceIp);
    }).toList();

    if (currentMessages.length > _lastMessageCount) {
      _lastMessageCount = currentMessages.length;
      _scrollToBottom();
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

                  return Align(
                    alignment: msg.isMe ? Alignment.centerRight : Alignment.centerLeft,
                    child: GestureDetector(
                      onLongPress: () => _showContextMenu(context, msg),
                      onSecondaryTap: () => _showContextMenu(context, msg),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        // 优化：文件气泡采用类似于微信的白底卡片，文字无背景
                        padding: msg.isFile ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: msg.isFile ? Colors.transparent : (msg.isMe ? Colors.green[400] : Colors.grey[200]),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: msg.isFile && msg.filePath != null
                            ? (isImg 
                                ? _buildImage(msg) 
                                : isVid 
                                    ? _buildVideo(msg) 
                                    : _buildFileCard(msg)) // 换成漂亮的卡片
                            : _buildText(msg),
                      ),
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
                        decoration: const InputDecoration(hintText: '输入消息...', border: InputBorder.none),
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

  void _showContextMenu(BuildContext context, ChatMessage msg) {
    if (!msg.isFile || msg.filePath == null) return;
    
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: const Text('打开所在文件夹'),
              onTap: () async {
                Navigator.pop(context);
                final dir = File(msg.filePath!).parent.path;
                if (Platform.isWindows) {
                  await Process.run('explorer.exe', [dir]);
                } else if (Platform.isMacOS) {
                  await Process.run('open', [dir]);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('复制文件路径'),
              onTap: () {
                Clipboard.setData(ClipboardData(text: msg.filePath!));
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildText(ChatMessage msg) {
    return Text(
      msg.text,
      style: TextStyle(color: msg.isMe ? Colors.white : Colors.black87, fontSize: 16),
    );
  }

  Widget _buildImage(ChatMessage msg) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 200,
        constraints: const BoxConstraints(minHeight: 100),
        child: Stack(
          children: [
            FutureBuilder(
              future: Future.delayed(const Duration(milliseconds: 200), () => File(msg.filePath!).existsSync()),
              builder: (context, snapshot) {
                if (snapshot.hasData && snapshot.data == true) {
                  return Image.file(
                    File(msg.filePath!),
                    width: 200,
                    fit: BoxFit.cover,
                    cacheWidth: 400,
                    errorBuilder: (_, __, ___) => const Center(child: CircularProgressIndicator()),
                  );
                }
                return const Center(child: CircularProgressIndicator());
              },
            ),
            // 如果进度没完成，显示进度遮罩
            if (msg.progress < 1.0)
              Positioned.fill(
                child: Container(
                  color: Colors.black45,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(value: msg.progress, color: Colors.white),
                        const SizedBox(height: 8),
                        Text('${(msg.progress * 100).toInt()}%', style: const TextStyle(color: Colors.white, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideo(ChatMessage msg) {
    return GestureDetector(
      onTap: () async {
        if (msg.progress < 1.0) return; // 没传完不让点
        if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
          try {
            await OpenFile.open(msg.filePath!);
          } catch (e) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('无法打开视频: $e')));
          }
        } else {
          Navigator.push(context, MaterialPageRoute(builder: (_) => VideoPlayerPage(videoPath: msg.filePath!)));
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 200,
          height: 120,
          child: Stack(
            alignment: Alignment.center,
            children: [
              VideoThumbnail(videoPath: msg.filePath!),
              Container(color: Colors.black26),
              if (msg.progress < 1.0)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(value: msg.progress, color: Colors.white),
                    const SizedBox(height: 8),
                    Text('${(msg.progress * 100).toInt()}%', style: const TextStyle(color: Colors.white, fontSize: 12)),
                  ],
                )
              else
                const Icon(Icons.play_circle_fill, color: Colors.white, size: 50),
            ],
          ),
        ),
      ),
    );
  }

  // 新增：微信风格的优雅文件卡片
  Widget _buildFileCard(ChatMessage msg) {
    final fileName = msg.text.replaceFirst('[文件] ', '');
    final isComplete = msg.progress >= 1.0;

    return InkWell(
      onTap: () async {
        if (!isComplete) return;
        if (msg.filePath != null) {
          try {
            await OpenFile.open(msg.filePath!);
          } catch (e) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('无法打开文件: $e')));
          }
        }
      },
      child: Container(
        width: 240,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: msg.isMe ? Colors.green[400] : Colors.white, // 别人发的文件用白底卡片，像微信
          borderRadius: BorderRadius.circular(8),
          boxShadow: [
            if (!msg.isMe) BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.insert_drive_file, color: msg.isMe ? Colors.white : Colors.blue, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fileName,
                        style: TextStyle(
                          color: msg.isMe ? Colors.white : Colors.black87,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isComplete ? '已发送' : '正在发送...',
                        style: TextStyle(
                          color: msg.isMe ? Colors.white70 : Colors.grey[500],
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // 进度条（没传完的时候显示）
            if (!isComplete) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: msg.progress,
                  minHeight: 6,
                  backgroundColor: msg.isMe ? Colors.white30 : Colors.grey[200],
                  valueColor: AlwaysStoppedAnimation<Color>(msg.isMe ? Colors.white : Colors.blue),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${(msg.progress * 100).toInt()}%', style: TextStyle(color: msg.isMe ? Colors.white : Colors.blue, fontSize: 12)),
                  Text(msg.speed.isNotEmpty ? msg.speed : '', style: TextStyle(color: msg.isMe ? Colors.white70 : Colors.grey[500], fontSize: 12)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class VideoThumbnail extends StatefulWidget {
  final String videoPath;
  const VideoThumbnail({super.key, required this.videoPath});

  @override
  State<VideoThumbnail> createState() => _VideoThumbnailState();
}

class _VideoThumbnailState extends State<VideoThumbnail> {
  VideoPlayerController? _controller;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      _hasError = true;
      return;
    }

    final file = File(widget.videoPath);
    if (file.existsSync()) {
      _controller = VideoPlayerController.file(file)
        ..initialize().then((_) {
          setState(() {});
          _controller?.pause();
        }).catchError((e) {
          setState(() => _hasError = true);
          debugPrint("缩略图加载失败: $e");
        });
    } else {
      _hasError = true;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Container(
        color: Colors.black87,
        child: const Center(child: Icon(Icons.video_library, color: Colors.white54, size: 40)),
      );
    }
    if (_controller != null && _controller!.value.isInitialized) {
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: _controller!.value.size.width,
          height: _controller!.value.size.height,
          child: VideoPlayer(_controller!),
        ),
      );
    }
    return const Center(child: CircularProgressIndicator(color: Colors.white));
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
