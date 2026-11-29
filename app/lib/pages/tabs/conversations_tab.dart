import 'package:flutter/material.dart';
import 'package:localsend_app/pages/chat_screen.dart';
import 'package:localsend_app/provider/chat_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

class ConversationsTab extends StatelessWidget {
  const ConversationsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final messages = context.watch(chatProvider).messages;

    // 按 IP 分组
    final Map<String, ChatMessage> latestMessages = {};
    for (var msg in messages) {
      latestMessages[msg.senderIp] = msg;
    }

    final conversationList = latestMessages.entries.toList();
    conversationList.sort((a, b) => b.value.timestamp.compareTo(a.value.timestamp));

    return Scaffold(
      appBar: AppBar(title: const Text('会话'), centerTitle: true),
      body: conversationList.isEmpty
          ? const Center(child: Text('暂无会话，快去联系人里找人聊天吧！'))
          : ListView.builder(
              itemCount: conversationList.length,
              itemBuilder: (context, index) {
                final entry = conversationList[index];
                final ip = entry.key;
                final lastMsg = entry.value;

                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.blue[100],
                    child: Icon(Icons.person, color: Colors.blue[800]),
                  ),
                  // 暂时直接显示对方的 IP 作为名字
                  title: Text(ip, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    lastMsg.isMe ? '[我] ${lastMsg.text}' : lastMsg.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ChatScreen(
                          deviceName: ip,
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
