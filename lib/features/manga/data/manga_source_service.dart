import '../domain/manga_source_registry.dart';
import 'mangadex/mangadex_source.dart';

class MangaSourceService {
  MangaSourceService._() {
    registry.register(MangaDexSource());
  }

  static final MangaSourceService instance =
      MangaSourceService._();

  final MangaSourceRegistry registry = MangaSourceRegistry();
}
