import 'package:flutter/material.dart';
import 'package:localsend_app/pages/chat_screen.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/widget/responsive_list_view.dart';
import 'package:localsend_app/widget/list_tile/device_list_tile.dart';
import 'package:localsend_app/widget/list_tile/device_placeholder_list_tile.dart';
import 'package:refena_flutter/refena_flutter.dart';

class SendTab extends StatelessWidget {
  const SendTab({super.key});

  @override
  Widget build(BuildContext context) {
    // 直接监听原版的设备发现 Provider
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
              onTap: () async {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => ChatScreen(
                      // 加了 ?? '未知设备' 兜底，彻底解决 String? 报错
                      deviceName: device.alias ?? '未知设备',
                      deviceIp: device.ip ?? '',
                    ),
                  ),
                );
              },
            ),
          );
        }),
      ],
    );
  }
}
