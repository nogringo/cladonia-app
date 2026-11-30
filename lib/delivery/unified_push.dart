import 'package:flutter/foundation.dart';
import 'package:unifiedpush_platform_interface/unifiedpush_platform_interface.dart';

/// The UnifiedPush distributor the user installed, such as ntfy, on Android.
abstract interface class Distributor {
  /// [onLost] follows an unregistration or a failed registration: the
  /// distributor will not deliver anything more.
  Future<void> listen({
    required void Function(String endpoint) onEndpoint,
    required void Function(Uint8List message) onMessage,
    required void Function() onLost,
  });

  /// The distributors installed, by package name.
  Future<List<String>> installed();

  /// The package of the distributor in use, if any.
  Future<String?> current();

  /// Keeps the distributor in use, or else takes the user's default one,
  /// which can show the system's chooser. False when there is none.
  Future<bool> choose();

  /// Asks for an endpoint, which comes through `onEndpoint`. Needed at every
  /// start of the app.
  Future<void> register();

  Future<void> unregister();
}

class UnifiedPushDistributor implements Distributor {
  UnifiedPushPlatform get _platform => UnifiedPushPlatform.instance;

  static const _instance = 'default';

  @override
  Future<void> listen({
    required void Function(String endpoint) onEndpoint,
    required void Function(Uint8List message) onMessage,
    required void Function() onLost,
  }) async {
    await _platform.initializeCallback(
      onNewEndpoint: (endpoint, _) => onEndpoint(endpoint.url),
      onRegistrationFailed: (_, _) => onLost(),
      onUnregistered: (_) => onLost(),
      // The connector tries keys of its own, which the server never uses: the
      // message comes still encrypted for the device's keys.
      onMessage: (message, _) {
        if (!message.decrypted) onMessage(message.content);
      },
    );
  }

  @override
  Future<List<String>> installed() => _platform.getDistributors(const []);

  @override
  Future<String?> current() => _platform.getDistributor();

  @override
  Future<bool> choose() async {
    if (await _platform.getDistributor() != null) return true;
    if ((await installed()).isEmpty) return false;
    // Needs the app's window: false without one.
    return _platform.tryUseCurrentOrDefaultDistributor();
  }

  @override
  Future<void> register() =>
      _platform.register(_instance, const [], null, null);

  @override
  Future<void> unregister() => _platform.unregister(_instance);
}
