import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:get/get.dart';

class AnymeXBridgeService {
  AnymeXBridgeService._();

  static bool _initialized = false;
  static Future<void>? _initialization;

  static bool get isInitialized => _initialized;

  static ExtensionManager? get manager {
    if (!Get.isRegistered<ExtensionManager>()) return null;
    return Get.find<ExtensionManager>();
  }

  static int get registeredManagerCount =>
      manager?.managers.length ?? 0;

  /// Initializes the bridge and registers the ExtensionManager.
  ///
  /// This does not mean that all source managers have finished their
  /// asynchronous initialization.
  static Future<void> initialize() {
    if (_initialized) return Future<void>.value();

    return _initialization ??= _initialize();
  }

  static Future<void> _initialize() async {
    try {
      await AnymeXExtensionBridge.init(
        projectName: 'Anime Friends',
        getDirectory: AnymeXExtensionBridge.defaultGetDirectory(
          appFolderName: 'AnimeFriendsExtensionData',
        ),
      );

      if (!Get.isRegistered<ExtensionManager>()) {
        throw StateError(
          'AnymeX initialized but ExtensionManager was not registered.',
        );
      }

      _initialized = true;
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  /// Refreshes AnymeX source catalogue metadata only.
  ///
  /// The upstream NSFW flag is not reliable enough to verify safety:
  /// some managers treat missing or unknown values as false.
  /// This method does not install or execute extensions.
  static Future<void> refreshSourceMetadata() async {
    final current = manager;

    if (!_initialized || current == null) {
      throw StateError('AnymeX bridge is not initialized.');
    }

    await current.refreshExtensions(
      refreshAvailableSource: true,
    );
  }

  /// Checks whether a runtime host is already loaded.
  /// This never downloads or installs one.
  static Future<bool> isRuntimeHostLoaded() {
    return AnymeXRuntimeBridge.isLoaded();
  }
}
