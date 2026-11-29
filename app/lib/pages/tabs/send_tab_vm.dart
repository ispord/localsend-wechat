import 'package:flutter/material.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:refena_flutter/refena_flutter.dart';

final sendTabVmProvider = ViewProvider((ref) {
  final nearbyDevices = ref.watch(nearbyDevicesProvider.select((s) => s.devices));

  return SendTabVm(
    nearbyDevices: nearbyDevices,
    localIps: const [], // 暂时不需要
  );
});

class SendTabVm {
  final List<Device> nearbyDevices;
  final List<String> localIps;

  SendTabVm({
    required this.nearbyDevices,
    required this.localIps,
  });
}

/// 原版初始化动作，我们只需要启动扫描
class SendTabInitAction extends GlobalAction {
  final BuildContext context;
  SendTabInitAction(this.context);

  @override
  Future<void> reduce() async {
    // 这里可以触发原版的附近设备扫描
  }
}
