import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Retrieves the Android device's unique `Settings.Secure.ANDROID_ID`
/// via native platform channel (compatible with Android 10+ where Wi-Fi MAC
/// address access is restricted) and provides a helper to launch the SMS app.
class DeviceIdService {
  static const _channel = MethodChannel('com.fruitpos/device_info');
  static const _kFallbackDeviceId = 'fallback_device_id';

  Future<String> getDeviceId() async {
    try {
      final raw = await _channel.invokeMethod<String>('getAndroidId');
      if (raw != null && raw.trim().isNotEmpty) {
        return raw.trim().toUpperCase();
      }
    } on MissingPluginException {
      // Non-Android environment or unit tests: fall back to persisted ID.
    } on PlatformException {
      // Fall back to persisted ID if platform query fails.
    }

    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_kFallbackDeviceId);
    if (existing != null && existing.trim().isNotEmpty) {
      return existing.trim().toUpperCase();
    }

    final generated =
        const Uuid().v4().replaceAll('-', '').substring(0, 16).toUpperCase();
    await prefs.setString(_kFallbackDeviceId, generated);
    return generated;
  }

  Future<bool> openSms({
    required String phone,
    required String body,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('openSms', {
        'phone': phone,
        'body': body,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Returns the installed APK's signing certificate SHA-1 fingerprint (e.g. `AA:BB:...`)
  /// so it can be registered directly in Firebase / Google Cloud Console.
  Future<String> getAppSignatureSha1() async {
    try {
      final raw = await _channel.invokeMethod<String>('getAppSignatureSha1');
      return raw?.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Displays a local Android notification (bill release or license expiry reminder).
  Future<bool> showNotification({
    required String title,
    required String body,
    int id = 2001,
    String channel = 'bills',
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('showNotification', {
        'title': title,
        'body': body,
        'id': id,
        'channel': channel,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}
