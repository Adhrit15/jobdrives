import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';

class SkillTag {
  const SkillTag(this.code, this.name, this.category, [this.source = 'MANUAL']);

  final String code;
  final String name;
  final String category;
  final String source;

  bool get fromCv => source == 'AUTO';

  factory SkillTag.fromJson(Map<String, dynamic> j) => SkillTag(
        j['code'] as String,
        j['name'] as String,
        j['category'] as String,
        (j['source'] as String?) ?? 'MANUAL',
      );
}

class CvInfo {
  const CvInfo({
    required this.fileName,
    required this.sizeBytes,
    required this.uploadedAt,
    required this.textExtracted,
    required this.tags,
  });

  final String fileName;
  final int sizeBytes;
  final DateTime uploadedAt;
  final bool textExtracted;
  final List<SkillTag> tags;

  factory CvInfo.fromJson(Map<String, dynamic> j) => CvInfo(
        fileName: j['fileName'] as String,
        sizeBytes: (j['sizeBytes'] as num).toInt(),
        uploadedAt: DateTime.parse(j['uploadedAt'] as String),
        textExtracted: j['textExtracted'] as bool,
        tags: (j['tags'] as List).map((e) => SkillTag.fromJson(e as Map<String, dynamic>)).toList(),
      );
}

/// A file the seeker chose.
class PickedFile {
  const PickedFile(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

abstract interface class CvApi {
  Future<CvInfo?> cv();
  Future<CvInfo> upload(PickedFile file, {required bool consent});
  Future<Uri> viewUrl();
  Future<void> delete();
  Future<List<SkillTag>> skills();
  Future<List<SkillTag>> setSkills(List<String> codes);
  Future<List<SkillTag>> taxonomy();
}

class DioCvApi implements CvApi {
  DioCvApi(this._dio);

  final Dio _dio;

  @override
  Future<CvInfo?> cv() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/api/v1/seeker/cv');
      return CvInfo.fromJson(res.data!);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<CvInfo> upload(PickedFile file, {required bool consent}) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(file.bytes, filename: file.name),
      'consent': consent.toString(),
    });
    final res = await _dio.post<Map<String, dynamic>>('/api/v1/seeker/cv', data: form);
    return CvInfo.fromJson(res.data!);
  }

  @override
  Future<Uri> viewUrl() async {
    final res = await _dio.get<Map<String, dynamic>>('/api/v1/seeker/cv/url');
    return Uri.parse(res.data!['url'] as String);
  }

  @override
  Future<void> delete() => _dio.delete<void>('/api/v1/seeker/cv');

  @override
  Future<List<SkillTag>> skills() async {
    final res = await _dio.get<List<dynamic>>('/api/v1/seeker/skills');
    return res.data!.map((e) => SkillTag.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<List<SkillTag>> setSkills(List<String> codes) async {
    final res = await _dio.put<List<dynamic>>('/api/v1/seeker/skills', data: {'codes': codes});
    return res.data!.map((e) => SkillTag.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<List<SkillTag>> taxonomy() async {
    final res = await _dio.get<List<dynamic>>('/api/v1/reference/skills');
    return res.data!.map((e) => SkillTag.fromJson(e as Map<String, dynamic>)).toList();
  }
}

/// Opens the system file chooser; swapped out in tests.
typedef CvPicker = Future<PickedFile?> Function();

Future<PickedFile?> _pickWithSystemDialog() async {
  final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf', 'docx']);
  if (f == null) return null;
  return PickedFile(f.name, await f.readAsBytes());
}

final cvPickerProvider = Provider<CvPicker>((ref) => _pickWithSystemDialog);
final cvApiProvider = Provider<CvApi>((ref) => DioCvApi(ref.watch(dioProvider)));
final myCvProvider = FutureProvider.autoDispose<CvInfo?>((ref) => ref.watch(cvApiProvider).cv());
final mySkillsProvider = FutureProvider.autoDispose<List<SkillTag>>((ref) => ref.watch(cvApiProvider).skills());
final skillTaxonomyProvider = FutureProvider<List<SkillTag>>((ref) => ref.watch(cvApiProvider).taxonomy());

/// 5 MB, the server's limit; checked on the device first to save a slow upload.
const maxCvBytes = 5 * 1024 * 1024;

String formatBytes(int bytes) =>
    bytes < 1024 * 1024 ? '${(bytes / 1024).ceil()} KB' : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
