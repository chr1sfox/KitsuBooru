import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:kitsu/features/downloads/downloads.dart';

class _Connectivity extends Mock implements Connectivity {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.kitsubooru.kitsu/media_store');
  late _Connectivity connectivity;
  late ConnectivityDownloadNetworkPolicyChecker checker;
  var nativeWifi = false;
  var nativeCalls = 0;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    connectivity = _Connectivity();
    checker = ConnectivityDownloadNetworkPolicyChecker(connectivity);
    nativeCalls = 0;
    nativeWifi = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'isWifiConnection');
      nativeCalls++;
      return nativeWifi;
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  test('Wi-Fi plus VPN proceeds without native fallback', () async {
    when(() => connectivity.checkConnectivity()).thenAnswer(
        (_) async => [ConnectivityResult.wifi, ConnectivityResult.vpn]);
    expect(await checker.isWifi(), isTrue);
    expect(nativeCalls, 0);
  });
  test('VPN-only uses underlying Wi-Fi; cellular and unknown remain blocked',
      () async {
    when(() => connectivity.checkConnectivity())
        .thenAnswer((_) async => [ConnectivityResult.vpn]);
    nativeWifi = true;
    expect(await checker.isWifi(), isTrue);
    nativeWifi = false;
    expect(await checker.isWifi(), isFalse);
    when(() => connectivity.checkConnectivity())
        .thenAnswer((_) async => [ConnectivityResult.mobile]);
    expect(await checker.isWifi(), isFalse);
    expect(nativeCalls, 2);
  });
}
