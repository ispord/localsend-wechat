import 'package:flutter/material.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:refena_flutter/refena_flutter.dart';

final sendTabVmProvider = ViewProvider((ref) {
  final nearbyDevices = ref.watch(nearbyDevicesProvider.select((s) => s.devices));
  return SendTabVm(
    nearbyDevices: nearbyDevices,
    localIps: const [], 
  );
});

class SendTabVm {
  final Map<String, Device> nearbyDevices;
  final List<String> localIps;

  SendTabVm({
    required this.nearbyDevices,
    required this.localIps,
  });
}

class SendTabInitAction extends GlobalAction {
  final BuildContext context;
  SendTabInitAction(this.context);
  @override
  Future<void> reduce() async {}
}
