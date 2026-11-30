import 'package:flutter/material.dart';
import 'package:localsend_app/pages/chat_screen.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/widget/responsive_list_view.dart';
import 'package:localsend_app/widget/list_tile/device_list_tile.dart';
import 'package:localsend_app/widget/list_tile/device_placeholder_list_tile.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:localsend_isolates/model/device.dart';

class SendTab extends StatelessWidget {
  const SendTab({super.key});

  @override
  Widget build(BuildContext context) {
    final devicesMap = context.watch(nearbyDevicesProvider.select((s) => s.devices));
    final devices = devicesMap.values.toList();

    return ResponsiveListView(
      padding: const EdgeInsets.all(15),
      children: [
        const SizedBox(height: 10),
        Text('局域网设备', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        if (devices.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 20),
            child: Opacity(
              opacity: 0.3,
              child: DevicePlaceholderListTile(),
            ),
          ),
        ...devices.map((device) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DeviceListTile(
              device: device,
              isFavorite: false,
              onTap: () {
                _showActionSheet(context, device);
              },
            ),
          );
        }),
      ],
    );
  }

  void _showActionSheet(BuildContext context, Device device) {
    showModalBottomSheet(
      context: context,
      builder: (BuildContext bc) {
        return SafeArea(
          child: Wrap(
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.chat),
                title: const Text('发送文字消息'),
                onTap: () {
                  Navigator.pop(bc); // 关闭弹窗
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ChatScreen(
                        deviceName: device.alias ?? '未知设备',
                        deviceIp: device.ip ?? '',
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.file_copy),
                title: const Text('发送文件/图片'),
                onTap: () {
                  Navigator.pop(bc); // 关闭弹窗
                  // 跳转到聊天界面
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ChatScreen(
                        deviceName: device.alias ?? '未知设备',
                        deviceIp: device.ip ?? '',
                      ),
                    ),
                  ).then((_) {
                    // 提示用户去点“+”号发文件
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('已进入聊天界面，请点击下方“+”号选择文件')),
                    );
                  });
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
