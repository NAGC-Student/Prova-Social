import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await _preparePdfiumNativeAssetIndex();
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  if (binding is AutomatedTestWidgetsFlutterBinding) {
    binding.defaultTestTimeout = const Timeout(Duration(minutes: 2));
  }
  await testMain();
}

Future<void> _preparePdfiumNativeAssetIndex() async {
  final platform = switch (Platform.operatingSystem) {
    'linux' => 'linux',
    'macos' => 'macos',
    'windows' => 'windows',
    _ => null,
  };
  if (platform == null) return;

  final flutterAssetIndex = File(
    'build/native_assets/$platform/native_assets.json',
  );
  if (!flutterAssetIndex.existsSync()) return;

  // pdfium_dart's Flutter-test fallback reads this index from .dart_tool.
  final dartAssetIndex = File('.dart_tool/native_assets.yaml');
  await dartAssetIndex.parent.create(recursive: true);
  await dartAssetIndex.writeAsString(await flutterAssetIndex.readAsString());
}
