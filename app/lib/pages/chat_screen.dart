import 'dart:async';
import 'package:flutter/material.dart';
import 'package:localsend_app/pages/tabs/send_tab_vm.dart'; 
import 'package:localsend_app/provider/chat_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:localsend_app/util/native/file_picker.dart';
import 'package:refena_flutter/refena_flutter.dart';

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
    final options = FilePickerOption.getOptionsForPlatform();
    if (options.isEmpty) return;

    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: options.map((option) {
              return ListTile(
                leading: Icon(option.icon),
                title: Text(option.label),
                onTap: () async {
                  Navigator.pop(context); // 关弹窗
                  
                  // 1. 清空之前的选中记录
                  ref.redux(selectedSendingFilesProvider).dispatch(ClearSelectionAction());

                  // 2. 调起原版文件选择
                  await ref.global.dispatchAsync(
                    PickFileAction(option: option, context: context),
                  );

                  // 3. 检查是否选中
                  final selectedFiles = ref.read(selectedSendingFilesProvider);
                  if (selectedFiles.isEmpty) return;

                  // 4. 找到目标设备
                  final devices = ref.read(nearbyDevicesProvider.select((s) => s.devices)).values.toList();
                  final targetDevice = devices.where((d) => d.ip == widget.deviceIp).firstOrNull;
                  if (targetDevice == null) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('设备已离线，无法发送')),
                      );
                    }
                    return;
                  }

                  // 5. 发送
                  await ref.notifier(sendProvider).startSession(
                    target: targetDevice,
                    files: selectedFiles,
                    background: false,
                  );
                },
              );
            }).toList(),
          ),
        );
      },
    );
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
}
