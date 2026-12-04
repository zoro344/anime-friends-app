import '../domain/manga_source_registry.dart';
import '../extensions/data/manga_extension_runtime.dart';
import '../extensions/data/adapters/comix_http_transport.dart';
import '../extensions/data/adapters/comix_source_adapter.dart';
import '../extensions/data/adapters/mangafire_http_transport.dart';
import '../extensions/data/adapters/mangafire_source_adapter.dart';
import 'preferences/manga_content_preferences.dart';
import 'mangadex/mangadex_source.dart';

class MangaSourceService {
  MangaSourceService._() {
    final preferences = MangaContentPreferences();

    registry.register(
      MangaDexSource(
        includeSuggestive: preferences.isSuggestiveEnabled,
      ),
    );

    extensionRuntime = MangaExtensionRuntime(registry: registry);
  }

  static final MangaSourceService instance = MangaSourceService._();

  final MangaSourceRegistry registry = MangaSourceRegistry();
  late final MangaExtensionRuntime extensionRuntime;

  Future<void>? _initialization;

  static const _mangaFireApiUrl = String.fromEnvironment(
    'MANGAFIRE_API_URL',
  );

  static const _comixApiUrl = String.fromEnvironment(
    'COMIX_API_URL',
  );

  Uri? _configuredApiUri(String value) {
    final uri = Uri.tryParse(value.trim());

    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        (uri.hasPort && uri.port != 443)) {
      return null;
    }

    return uri;
  }

  Future<void> initialize() async {
    final existing = _initialization;
    if (existing != null) return existing;

    final pending = _initialize();
    _initialization = pending;

    try {
      await pending;
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<void> _initialize() async {
    await extensionRuntime.initialize();

    final mangaFireUri = _configuredApiUri(_mangaFireApiUrl);
    final comixUri = _configuredApiUri(_comixApiUrl);

    await extensionRuntime.registerAdapter(
      MangaFireSourceAdapter(
        transport: mangaFireUri == null
            ? null
            : MangaFireHttpTransport(baseUri: mangaFireUri),
      ),
    );

    await extensionRuntime.registerAdapter(
      ComixSourceAdapter(
        transport: comixUri == null
            ? null
            : ComixHttpTransport(baseUri: comixUri),
      ),
    );
  }
}
