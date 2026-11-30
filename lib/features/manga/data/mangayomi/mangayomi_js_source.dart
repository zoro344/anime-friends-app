import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_qjs/flutter_qjs.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../../domain/manga_source.dart';
import '../../domain/models/manga_source_models.dart';

class MangaYomiSearchItem {
  const MangaYomiSearchItem({
    required this.name,
    required this.url,
    this.imageUrl = '',
  });

  final String name;
  final String url;
  final String imageUrl;
}

class MangaYomiJsSource implements MangaSource {
  MangaYomiJsSource({
    required this.id,
    required this.name,
    required this.version,
    required this.baseUrl,
    required this.sourceCode,
  }) {
    _baseUri = _httpsUri(baseUrl);
    _runtime = QuickJsRuntime2(timeout: 5000, memoryLimit: 64 * 1024 * 1024);
    _runtime.enableHandlePromises();
    _installHttpBridge();
    _installDomBridge();
    _installProvider();
  }

  @override
  final String id;

  @override
  final String name;

  @override
  final String version;

  final String baseUrl;
  final String sourceCode;

  late final Uri _baseUri;
  late final JavascriptRuntime _runtime;
  final http.Client _http = http.Client();
  final Map<int, dynamic> _elements = {};
  int _elementId = 0;
  bool _disposed = false;

  Uri _httpsUri(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        InternetAddress.tryParse(uri.host) != null ||
        uri.host == 'localhost' ||
        uri.host.endsWith('.localhost') ||
        uri.host.endsWith('.local')) {
      throw ArgumentError('Manga source URLs must use a public HTTPS host.');
    }
    return uri;
  }

  Uri _resolveUrl(String value) {
    final uri = _baseUri.resolve(value.trim());
    return _httpsUri(uri.toString());
  }

  void _installHttpBridge() {
    Future<String> request(List<dynamic> args, String method) {
      return (() async {
      final url = _resolveUrl(args[0].toString());
      final headers = <String, String>{};
      if (args.length > 1 && args[1] is Map) {
        (args[1] as Map).forEach((key, value) {
          headers[key.toString()] = value.toString();
        });
      }

      final request = http.Request(method, url)..headers.addAll(headers);
      if (args.length > 2 && args[2] != null) {
        final body = args[2];
        if (body is String) {
          request.body = body;
        } else {
          request.body = jsonEncode(body);
          request.headers.putIfAbsent(
            'content-type',
            () => 'application/json',
          );
        }
      }

      final response = await _http.send(request);
      final finalUrl = response.request?.url;
      if (finalUrl == null) throw const FormatException('Missing final request URL.');
      _httpsUri(finalUrl.toString());

      final bodyBytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream) {
        if (bodyBytes.length + chunk.length > 8 * 1024 * 1024) {
          throw const FormatException('Manga source response exceeds the 8 MB limit.');
        }
        bodyBytes.add(chunk);
      }
      final body = utf8.decode(bodyBytes.takeBytes(), allowMalformed: true);
      return jsonEncode({
        'statusCode': response.statusCode,
        'body': body,
        'headers': response.headers,
        'request': {'url': finalUrl.toString()},
      });
      })().timeout(const Duration(seconds: 20));
    }

    for (final method in ['GET', 'POST']) {
      _runtime.onMessage('manga_http_${method.toLowerCase()}', (args) {
        return request(List<dynamic>.from(args), method);
      });
    }

    _runtime.evaluate(r'''
class Client {
  async get(url, headers) {
    return JSON.parse(await sendMessage(
      "manga_http_get", JSON.stringify([url, headers || {}])
    ));
  }
  async post(url, headers, body) {
    return JSON.parse(await sendMessage(
      "manga_http_post", JSON.stringify([url, headers || {}, body])
    ));
  }
}
''');
  }

  void _installDomBridge() {
    _runtime.onMessage('manga_dom_select', (args) {
      final document = html_parser.parse(args[0].toString());
      final selector = args[1].toString();
      final elements = document.querySelectorAll(selector);
      final ids = <int>[];
      for (final element in elements) {
        final id = ++_elementId;
        _elements[id] = element;
        ids.add(id);
      }
      return jsonEncode(ids);
    });

    _runtime.onMessage('manga_dom_select_first', (args) {
      final document = html_parser.parse(args[0].toString());
      final element = document.querySelector(args[1].toString());
      if (element == null) return 0;
      final id = ++_elementId;
      _elements[id] = element;
      return id;
    });

    _runtime.onMessage('manga_dom_element', (args) {
      final element = _elements[int.parse(args[0].toString())];
      final property = args[1].toString();
      if (element == null) return '';
      switch (property) {
        case 'text':
          return element.text;
        case 'html':
          return element.innerHtml;
        case 'outerHtml':
          return element.outerHtml;
        case 'className':
          return element.className;
        default:
          return element.attributes[property]?.toString() ?? '';
      }
    });

    _runtime.evaluate(r'''
class Element {
  constructor(id) { this.id = id; }
  get text() { return sendMessage("manga_dom_element", JSON.stringify([this.id, "text"])); }
  get innerHtml() { return sendMessage("manga_dom_element", JSON.stringify([this.id, "html"])); }
  get outerHtml() { return sendMessage("manga_dom_element", JSON.stringify([this.id, "outerHtml"])); }
  get className() { return sendMessage("manga_dom_element", JSON.stringify([this.id, "className"])); }
  attr(name) { return sendMessage("manga_dom_element", JSON.stringify([this.id, name])); }
}
class Document {
  constructor(source) { this.source = source; }
  select(selector) {
    return JSON.parse(sendMessage("manga_dom_select", JSON.stringify([this.source, selector])))
      .map(id => new Element(id));
  }
  selectFirst(selector) {
    const id = sendMessage("manga_dom_select_first", JSON.stringify([this.source, selector]));
    return id ? new Element(id) : null;
  }
  get text() { return new Element(this.selectFirst("body")?.id || 0).text; }
}
''');
  }

  void _installProvider() {
    _check(_runtime.evaluate(r'''
class MProvider {
  get source() { return {}; }
  get supportsLatest() { return false; }
  getHeaders(url) { return {}; }
  async getPopular(page) { return {list: [], hasNextPage: false}; }
  async getLatestUpdates(page) { return {list: [], hasNextPage: false}; }
  async search(query, page, filters) { return {list: [], hasNextPage: false}; }
  async getDetail(url) { throw new Error("getDetail not implemented"); }
  async getPageList(url) { throw new Error("getPageList not implemented"); }
  async getVideoList(url) { return []; }
  async getHtmlContent(name, url) { return ""; }
  async cleanHtmlContent(value) { return value; }
  getFilterList() { return []; }
  getSourcePreferences() { return []; }
}
async function mangaJsonStringify(fn) {
  return JSON.stringify(await fn());
}
'''), 'installing the MangaYomi provider');

    _check(
      _runtime.evaluate('$sourceCode\nvar extention = new DefaultExtension();'),
      'loading the extension script',
    );
  }

  void _check(JsEvalResult result, String action) {
    if (result.isError) {
      throw MangaSourceException(
        sourceId: id,
        message: 'Error $action: ${result.stringResult}',
      );
    }
  }

  Future<dynamic> _call(String expression) async {
    if (_disposed) {
      throw StateError('This manga source has been disposed.');
    }
    final evaluated = await _runtime.evaluateAsync(
      'mangaJsonStringify(() => extention.$expression)',
    );
    _check(evaluated, expression);
    final result = await _runtime.handlePromise(
      evaluated,
      timeout: const Duration(seconds: 30),
    );
    _check(result, expression);
    return jsonDecode(result.stringResult);
  }

  Future<List<MangaYomiSearchItem>> searchManga(
    String query, {
    int page = 1,
  }) async {
    final result = await _call(
      'search(${jsonEncode(query)},$page,[])',
    );
    final list = result is Map ? result['list'] : null;
    if (list is! List) return [];

    return list.whereType<Map>().map((item) {
      final url = _resolveUrl('${item['link'] ?? ''}').toString();
      return MangaYomiSearchItem(
        name: '${item['name'] ?? 'Untitled'}',
        url: url,
        imageUrl: '${item['imageUrl'] ?? ''}',
      );
    }).toList();
  }

  @override
  Future<List<MangaChapter>> getChapters(String mangaSourceId) async {
    final detail = await _call('getDetail(${jsonEncode(_resolveUrl(mangaSourceId).toString())})');
    if (detail is! Map || detail['chapters'] is! List) return [];

    final chapters = <MangaChapter>[];
    for (final item in detail['chapters'] as List) {
      if (item is! Map || item['url'] == null) continue;
      final url = _resolveUrl(item['url'].toString()).toString();
      final title = '${item['name'] ?? 'Chapter'}';
      final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(title);
      chapters.add(MangaChapter(
        id: url,
        mangaSourceId: mangaSourceId,
        title: title,
        chapterNumber: double.tryParse(match?.group(1) ?? '') ?? 0,
      ));
    }
    return chapters;
  }

  @override
  Future<List<MangaPage>> getPages(MangaChapter chapter) async {
    final result = await _call(
      'getPageList(${jsonEncode(_resolveUrl(chapter.id).toString())})',
    );
    if (result is! List) return [];

    final pages = <MangaPage>[];
    for (final item in result) {
      final map = item is Map ? item : null;
      final rawUrl = map == null ? item.toString() : '${map['url'] ?? ''}';
      if (rawUrl.trim().isEmpty) continue;

      final headers = <String, String>{};
      final rawHeaders = map?['headers'];
      if (rawHeaders is Map) {
        rawHeaders.forEach((key, value) {
          headers[key.toString()] = value.toString();
        });
      }

      pages.add(MangaPage(
        pageNumber: pages.length + 1,
        imageUrl: _resolveUrl(rawUrl).toString(),
        headers: headers,
      ));
    }
    return pages;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _http.close();
    _elements.clear();
    _runtime.dispose();
  }
}
