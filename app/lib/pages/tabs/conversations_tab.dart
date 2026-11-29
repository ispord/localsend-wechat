import 'package:flutter/material.dart';
import 'package:localsend_app/pages/chat_screen.dart';
import 'package:localsend_app/provider/chat_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

class ConversationsTab extends StatelessWidget {
  const ConversationsTab({super.key});

  @override
  Widget build(BuildContext context) {
    // 1. 读取全局聊天记录
    final messages = context.watch(chatProvider).messages;
    
    // 2. 读取局域网设备列表（用来把 IP 映射成设备名）
    final devicesMap = context.watch(nearbyDevicesProvider.select((s) => s.devices));
    final devices = devicesMap.values.toList();

    // 3. 按对方 IP 分组，提取出会话列表（每个 IP 只显示最后一条消息）
    final Map<String, ChatMessage> latestMessages = {};
    for (var msg in messages) {
      // 如果是我发的，IP 是目标的 IP；如果是对方发的，IP 是对方的 IP
      final targetIp = msg.senderIp;
      latestMessages[targetIp] = msg; // 后面的消息会覆盖前面的，最终保留最后一条
    }

    final conversationList = latestMessages.entries.toList();
    // 按时间倒序排列
    conversationList.sort((a, b) => b.value.timestamp.compareTo(a.value.timestamp));

    return Scaffold(
      appBar: AppBar(
        title: const Text('会话'),
        centerTitle: true,
        elevation: 0,
      ),
      body: conversationList.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.chat_bubble_outline, size: 64, color: Colors.grey.shade400),
                  const SizedBox(height: 16),
                  Text(
                    '暂无会话',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '去“联系人”中寻找设备开始聊天',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 14),
                  ),
                ],
              ),
            )
          : ListView.builder(
              itemCount: conversationList.length,
              itemBuilder: (context, index) {
                final entry = conversationList[index];
                final ip = entry.key;
                final lastMsg = entry.value;

                // 尝试在设备列表里找到这个 IP 对应的设备名
                final device = devices.firstWhere(
                  (d) => d.ip == ip,
                  orElse: () => devices.isNotEmpty ? devices.first : _dummyDevice,
                );
                
                // 如果找不到设备，就用 IP 替代
                final deviceName = device.alias ?? ip;

                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.blue[100],
                    child: Icon(Icons.person, color: Colors.blue[800]),
                  ),
                  title: Text(
                    deviceName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    lastMsg.isMe ? '[我] ${lastMsg.text}' : lastMsg.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Text(
                    // 简单的时间格式化
                    '${lastMsg.timestamp.hour.toString().padLeft(2, '0')}:${lastMsg.timestamp.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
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

// 这是一个占位设备，防止出现空指针报错
final _dummyDevice = DeviceFactory.createDummy();
