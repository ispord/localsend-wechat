import 'package:flutter/material.dart';
import 'package:localsend_app/pages/chat_screen.dart';
import 'package:localsend_app/provider/chat_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

class ConversationsTab extends StatelessWidget {
  const ConversationsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final messages = context.watch(chatProvider).messages;
    // 获取当前在线的设备列表
    final devicesMap = context.watch(nearbyDevicesProvider.select((s) => s.devices));
    final devices = devicesMap.values.toList();

    // 按 IP 分组，保留最后一条消息
    final Map<String, ChatMessage> latestMessages = {};
    for (var msg in messages) {
      latestMessages[msg.senderIp] = msg;
    }

    final conversationList = latestMessages.entries.toList();
    conversationList.sort((a, b) => b.value.timestamp.compareTo(a.value.timestamp));

    return Scaffold(
      appBar: AppBar(
        title: const Text('会话'),
        centerTitle: true,
        backgroundColor: Theme.of(context).cardColorWithElevation,
        elevation: 0.5,
      ),
      body: conversationList.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.chat_bubble_outline, size: 64, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  Text('暂无会话', style: TextStyle(color: Colors.grey.shade500, fontSize: 16)),
                ],
              ),
            )
          : ListView.separated(
              itemCount: conversationList.length,
              separatorBuilder: (context, index) => const Divider(height: 1, indent: 70),
              itemBuilder: (context, index) {
                final entry = conversationList[index];
                final ip = entry.key;
                final lastMsg = entry.value;

                // 尝试找设备名
                String deviceName = ip;
                final onlineDevice = devices.where((d) => d.ip == ip).firstOrNull;
                if (onlineDevice != null && onlineDevice.alias != null) {
                  deviceName = onlineDevice.alias!;
                }

                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  leading: CircleAvatar(
                    radius: 24,
                    backgroundColor: Colors.blue[100],
                    child: Icon(Icons.person, color: Colors.blue[800], size: 28),
                  ),
                  title: Text(
                    deviceName,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      lastMsg.isMe ? '[我] ${lastMsg.text}' : lastMsg.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.grey.shade500, fontSize: 14),
                    ),
                  ),
                  trailing: Text(
                    '${lastMsg.timestamp.hour.toString().padLeft(2, '0')}:${lastMsg.timestamp.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ChatScreen(
                          deviceName: deviceName,
                          deviceIp: ip,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
