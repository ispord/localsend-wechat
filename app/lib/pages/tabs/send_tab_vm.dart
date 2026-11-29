import 'package:flutter/material.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/util/native/file_picker.dart';
import 'package:localsend_app/util/native/cross_file_converters.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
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
  Future<void> reduce() async {
    // 原版扫描逻辑，保留
  }
}

// 恢复原版的文件选择 Action
class PickFileAction extends GlobalAction {
  final FilePickerOption option;
  final BuildContext context;

  PickFileAction({
    required this.option,
    required this.context,
  });

  @override
  Future<void> reduce() async {
    final files = await pickFiles(option: option, context: context);
    if (files.isEmpty) return;

    final crossFiles = await Future.wait(files.map((file) => CrossFileConverters.convertXFile(file)));
    
    ref.redux(selectedSendingFilesProvider).dispatch(
      AddFilesAction(
        files: crossFiles,
        converter: CrossFileConverters.convertXFile,
      ),
    );
  }
}
