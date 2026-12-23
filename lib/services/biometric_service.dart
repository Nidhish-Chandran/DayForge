import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Capability snapshot returned by [BiometricService].
class BiometricAvailability {
  const BiometricAvailability({
    required this.isDeviceSupported,
    required this.canCheckBiometrics,
    required this.enrolledBiometrics,
  });

  final bool isDeviceSupported;
  final bool canCheckBiometrics;
  final List<BiometricType> enrolledBiometrics;

  bool get isAvailable =>
      isDeviceSupported && canCheckBiometrics && enrolledBiometrics.isNotEmpty;

  String get enrollmentSignature {
    final names = enrolledBiometrics.map((e) => e.name).toList()..sort();
    return names.join(',');
  }
}

/// Mockable abstraction for Android biometric authentication (`local_auth`).
abstract interface class BiometricAuthenticator {
  Future<BiometricAvailability> checkAvailability();
  Future<bool> authenticate({required String localizedReason});
}

/// Real Android implementation backed by `local_auth` v3.
///
/// Never treats [checkAvailability] as authentication.
class BiometricService implements BiometricAuthenticator {
  BiometricService([LocalAuthentication? localAuth])
    : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  @override
  Future<BiometricAvailability> checkAvailability() async {
    try {
      final isSupported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      final enrolled = canCheck
          ? await _localAuth.getAvailableBiometrics()
          : const <BiometricType>[];
      return BiometricAvailability(
        isDeviceSupported: isSupported,
        canCheckBiometrics: canCheck,
        enrolledBiometrics: enrolled,
      );
    } on MissingPluginException {
      return const BiometricAvailability(
        isDeviceSupported: false,
        canCheckBiometrics: false,
        enrolledBiometrics: [],
      );
    } on PlatformException {
      return const BiometricAvailability(
        isDeviceSupported: false,
        canCheckBiometrics: false,
        enrolledBiometrics: [],
      );
    }
  }

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: localizedReason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } on LocalAuthException {
      return false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
