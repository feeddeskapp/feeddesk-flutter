import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

class DeviceSnapshot {
  const DeviceSnapshot({
    this.device,
    this.deviceModel,
    this.os,
    this.osVersion,
    this.appVersion,
    this.buildNumber,
  });

  final String? device;
  final String? deviceModel;
  final String? os;
  final String? osVersion;
  final String? appVersion;
  final String? buildNumber;
}

abstract interface class DeviceContextProvider {
  Future<DeviceSnapshot> snapshot();
}

class PluginDeviceContextProvider implements DeviceContextProvider {
  Future<DeviceSnapshot>? _cached;

  @override
  Future<DeviceSnapshot> snapshot() => _cached ??= _load();

  Future<DeviceSnapshot> _load() async {
    String? appVersion;
    String? buildNumber;
    try {
      final info = await PackageInfo.fromPlatform();
      appVersion = info.version;
      buildNumber = info.buildNumber;
    } catch (_) {}

    try {
      final plugin = DeviceInfoPlugin();
      if (kIsWeb) {
        final web = await plugin.webBrowserInfo;
        return DeviceSnapshot(
          device: web.browserName.name,
          deviceModel: web.userAgent,
          os: 'Web',
          osVersion: web.appVersion,
          appVersion: appVersion,
          buildNumber: buildNumber,
        );
      }
      switch (defaultTargetPlatform) {
        case TargetPlatform.iOS:
          final ios = await plugin.iosInfo;
          return DeviceSnapshot(
            device: ios.utsname.machine,
            deviceModel: ios.modelName,
            os: 'iOS',
            osVersion: ios.systemVersion,
            appVersion: appVersion,
            buildNumber: buildNumber,
          );
        case TargetPlatform.android:
          final android = await plugin.androidInfo;
          return DeviceSnapshot(
            device: android.device,
            deviceModel: '${android.manufacturer} ${android.model}'.trim(),
            os: 'Android',
            osVersion: android.version.release,
            appVersion: appVersion,
            buildNumber: buildNumber,
          );
        case TargetPlatform.macOS:
          final mac = await plugin.macOsInfo;
          return DeviceSnapshot(
            device: mac.model,
            deviceModel: mac.modelName,
            os: 'macOS',
            osVersion:
                '${mac.majorVersion}.${mac.minorVersion}.${mac.patchVersion}',
            appVersion: appVersion,
            buildNumber: buildNumber,
          );
        default:
          return DeviceSnapshot(
            os: defaultTargetPlatform.name,
            appVersion: appVersion,
            buildNumber: buildNumber,
          );
      }
    } catch (_) {
      return DeviceSnapshot(appVersion: appVersion, buildNumber: buildNumber);
    }
  }
}

String platformWireName() {
  if (kIsWeb) return 'web';
  switch (defaultTargetPlatform) {
    case TargetPlatform.iOS:
    case TargetPlatform.macOS:
      return 'ios';
    default:
      return 'android';
  }
}

String ianaLikeTimezone(DateTime now) {
  final name = now.timeZoneName;
  if (name.contains('/')) return name;
  final offset = now.timeZoneOffset;
  if (offset == Duration.zero) return 'UTC';
  if (offset.inMinutes % 60 == 0) {
    final hours = offset.inHours;
    return 'Etc/GMT${hours > 0 ? '-' : '+'}${hours.abs()}';
  }
  final sign = offset.isNegative ? '-' : '+';
  final abs = offset.abs();
  final h = abs.inHours.toString().padLeft(2, '0');
  final m = (abs.inMinutes % 60).toString().padLeft(2, '0');
  return 'UTC$sign$h:$m';
}

String? deviceCountryCode() {
  final code = PlatformDispatcher.instance.locale.countryCode?.toUpperCase();
  if (code == null || !RegExp(r'^[A-Z]{2}$').hasMatch(code)) return null;
  return code;
}
