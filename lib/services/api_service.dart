import 'package:dio/dio.dart';
import 'package:html/parser.dart' as html;
import '../models/api_response.dart';
import '../models/archive_day.dart';
import '../models/scheduled_show.dart';

class ApiService {
  final Dio _dio;
  static const String baseUrl = 'https://bd.maido.io/v2/api.json';
  static const String _nowPlayingUrl =
      'https://www.bassdrive.com/now-playing.php';

  ApiService({Dio? dio}) : _dio = dio ?? Dio() {
    _dio.options.connectTimeout = const Duration(seconds: 30);
    _dio.options.receiveTimeout = const Duration(seconds: 30);
  }

  Future<String?> fetchNowPlaying() async {
    try {
      final response = await _dio.get<String>(
        _nowPlayingUrl,
        options: Options(responseType: ResponseType.plain),
      );
      final title = html
          .parseFragment(response.data ?? '')
          .text
          ?.replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      return title == null || title.isEmpty ? null : title;
    } on DioException {
      return null;
    }
  }

  Future<ApiManifest> fetchManifest() async {
    try {
      final response = await _dio.get(baseUrl);

      if (response.statusCode == 200) {
        return ApiManifest.fromJson(
          response.data as Map<String, dynamic>,
          baseUri: Uri.parse(baseUrl),
        );
      } else {
        throw Exception('Failed to load API manifest: ${response.statusCode}');
      }
    } on DioException catch (e) {
      throw Exception('Network error: ${e.message}');
    } catch (e) {
      throw Exception('Failed to load API manifest: $e');
    }
  }

  Future<List<ScheduledShow>> fetchSchedule(String url) async {
    try {
      final response = await _dio.get(url);

      if (response.statusCode == 200) {
        return ApiResponse.parseSchedule(response.data);
      } else {
        throw Exception('Failed to load schedule: ${response.statusCode}');
      }
    } on DioException catch (e) {
      throw Exception('Network error: ${e.message}');
    } catch (e) {
      throw Exception('Failed to load schedule: $e');
    }
  }

  Future<ArchiveDay> fetchArchiveDay(String day, String url) async {
    try {
      final response = await _dio.get(url);

      if (response.statusCode == 200) {
        return ArchiveDay.fromJson(
          day,
          response.data as Map<String, dynamic>,
          normalize: true,
        );
      } else {
        throw Exception('Failed to load $day archive: ${response.statusCode}');
      }
    } on DioException catch (e) {
      throw Exception('Network error: ${e.message}');
    } catch (e) {
      throw Exception('Failed to load $day archive: $e');
    }
  }

  /// Fetches the lightweight v2 manifest and schedule so the Radio screen can
  /// render immediately without downloading the full weekly archive.
  Future<ApiResponse> fetchArchive() async {
    final manifest = await fetchManifest();
    var schedule = const <ScheduledShow>[];
    final scheduleUrl = manifest.scheduleUrl;
    if (scheduleUrl != null) {
      try {
        schedule = await fetchSchedule(scheduleUrl);
      } catch (_) {
        // Live playback and archive browsing still work if schedule fails.
      }
    }

    return ApiResponse(
      live: manifest.live,
      archive: const {},
      archiveDayUrls: manifest.archiveDayUrls,
      updated: manifest.updated,
      schedule: schedule,
    );
  }
}
