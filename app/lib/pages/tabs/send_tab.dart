import 'package:flutter/material.dart';
import 'package:localsend_app/pages/chat_screen.dart';
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/widget/responsive_list_view.dart';
import 'package:localsend_app/widget/list_tile/device_list_tile.dart';
import 'package:localsend_app/widget/list_tile/device_placeholder_list_tile.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

class SendTab extends StatelessWidget {
  const SendTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ViewModelBuilder(
      provider: (ref) => sendTabVmProvider,
      init: (context) async => context.global.dispatchAsync(SendTabInitAction(context)), // ignore: discarded_futures
      builder: (context, vm) {
        return ResponsiveListView(
          padding: const EdgeInsets.all(15),
          children: [
            const SizedBox(height: 10),
            Text(
              '局域网设备',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            if (vm.nearbyDevices.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 20),
                child: Opacity(
                  opacity: 0.3,
                  child: DevicePlaceholderListTile(),
                ),
              ),
            ...vm.nearbyDevices.map((device) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DeviceListTile(
                  device: device,
                  isFavorite: false,
                  // 这里就是我们要跳转的地方
                  onTap: () async {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ChatScreen(
                          deviceName: device.alias ?? '未知设备', 
                          deviceIp: device.ip,
                        ),
                      ),
                    );
                  },
                ),
              );
            }),
          ],
        );
      },
    );
  }
}
