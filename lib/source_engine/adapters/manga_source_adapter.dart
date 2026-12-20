import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    as bridge;
import 'package:shonenx/core/utils/app_logger.dart';
import 'package:shonenx/shared/models/unified_chapter.dart';
import 'package:shonenx/source_engine/models/chapter_page.dart';
import 'package:shonenx/source_engine/providers/manga_source.dart';
import 'package:shonenx/source_engine/utils/extension_sandbox.dart';
import 'base_source_adapter.dart';

class MangaSourceAdapter extends BaseSourceAdapter implements MangaSource {
  MangaSourceAdapter({required super.sourceInfo, required super.source});

  @override
  final log = AppLogger.scope(MangaSourceAdapter);

  @override
  Future<List<UnifiedChapter>> getChapters(String mangaId) async {
    final methodLog = log.child('getChapters');
    try {
      final detail = await getRawDetail(mangaId);

      methodLog.d('chapters=${detail.episodes?.length ?? 0}');

      final episodes = detail.episodes ?? [];
      // Non-numeric labels ("Prologue", "One-shot", "Extra 1") must not all
      // collapse to 0.0: downstream code dedupes/sorts by number, so give
      // them distinct numbers interpolated between their numeric neighbours
      // in source order. The raw label stays in the id and, when the
      // extension provides no name, is used as the display title.
      final numbers = _resolveChapterNumbers([
        for (final e in episodes) e.episodeNumber,
      ]);
      return [
        for (var i = 0; i < episodes.length; i++)
          UnifiedChapter(
            id: '${episodes[i].url ?? ''}|${episodes[i].episodeNumber}',
            title: (episodes[i].name?.isNotEmpty ?? false)
                ? episodes[i].name
                : episodes[i].episodeNumber,
            number: numbers[i],
            scanlator: episodes[i].scanlator,
            uploadDate: episodes[i].dateUpload,
          ),
      ];
    } catch (e, st) {
      methodLog.e('getChapters failed', e, st);
      final err = e.toString().toLowerCase();
      if (err.contains('cloudflare') ||
          err.contains('403') ||
          err.contains('503') ||
          err.contains('turnstile')) {
        rethrow;
      }
      return [];
    }
  }

  /// Resolves episode labels to sortable numbers without collapsing specials.
  ///
  /// Numeric labels parse as-is. A run of non-numeric labels gets distinct
  /// values interpolated between the surrounding numeric chapters (or just
  /// outside them at the ends), preserving source ordering. With no numeric
  /// neighbours at all, source position is used.
  static List<double> _resolveChapterNumbers(List<String> labels) {
    final parsed = labels.map(double.tryParse).toList();
    final result = List<double>.filled(labels.length, 0);
    var i = 0;
    while (i < labels.length) {
      final direct = parsed[i];
      if (direct != null) {
        result[i] = direct;
        i++;
        continue;
      }
      var j = i;
      while (j < labels.length && parsed[j] == null) {
        j++;
      }
      final prev = i > 0 ? parsed[i - 1] : null;
      final next = j < labels.length ? parsed[j] : null;
      final runLength = j - i;
      for (var k = 0; k < runLength; k++) {
        result[i + k] = _syntheticNumber(
          prev: prev,
          next: next,
          positionInRun: k,
          runLength: runLength,
          index: i + k,
        );
      }
      i = j;
    }
    return result;
  }

  static double _syntheticNumber({
    required double? prev,
    required double? next,
    required int positionInRun,
    required int runLength,
    required int index,
  }) {
    const step = 0.001;
    if (prev != null && next != null) {
      if (next > prev) {
        return prev + (next - prev) * (positionInRun + 1) / (runLength + 1);
      }
      return prev + (positionInRun + 1) * step;
    }
    if (next != null) {
      return next - (runLength - positionInRun) * step;
    }
    if (prev != null) {
      return prev + (positionInRun + 1) * step;
    }
    return index + 1.0;
  }

  @override
  Future<List<ChapterPage>> getPages(String chapterId) async {
    final methodLog = log.child('getPages');
    try {
      methodLog.i('chapterId=$chapterId');
      final lastPipe = chapterId.lastIndexOf('|');
      final url = lastPipe != -1 ? chapterId.substring(0, lastPipe) : chapterId;
      final epNum = lastPipe != -1 ? chapterId.substring(lastPipe + 1) : '1';

      final pages = await ExtensionSandbox.run(
        sourceId: sourceInfo.id,
        actionName: 'getPageList',
        action: () => source.methods.getPageList(
          bridge.DEpisode(url: url, episodeNumber: epNum),
        ),
      );

      methodLog.d('pages=${pages.length}');
      return pages.map((e) {
        final headers = {
          ...(e.headers ?? {}),
          if (sourceInfo.baseUrl != null && sourceInfo.baseUrl!.isNotEmpty)
            'referer': '${sourceInfo.baseUrl}/',
          'user-agent':
              'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/151.0.0.0 Safari/537.36',
        };
        return ChapterPage(url: e.url, headers: headers);
      }).toList();
    } catch (e, st) {
      methodLog.e('getPages failed', e, st);
      final err = e.toString().toLowerCase();
      if (err.contains('cloudflare') ||
          err.contains('403') ||
          err.contains('503') ||
          err.contains('turnstile')) {
        rethrow;
      }
      return [];
    }
  }

  @override
  Future<List<String>> getFilterGenres() async {
    return [];
  }

  @override
  Future<List<String>> getFilterTags() async {
    return [];
  }
}
