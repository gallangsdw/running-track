import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';

class SyncJobStatus {
  const SyncJobStatus({
    required this.id,
    required this.status,
    required this.totalItems,
    required this.processedItems,
    this.errorMessage,
  });

  final String id;
  final String status; // queued | running | done | failed
  final int totalItems;
  final int processedItems;
  final String? errorMessage;

  bool get isTerminal => status == 'done' || status == 'failed';

  factory SyncJobStatus.fromJson(Map<String, dynamic> json) {
    return SyncJobStatus(
      id: json['id'] as String,
      status: (json['status'] as String?) ?? 'queued',
      totalItems: (json['totalItems'] as num?)?.toInt() ?? 0,
      processedItems: (json['processedItems'] as num?)?.toInt() ?? 0,
      errorMessage: json['errorMessage'] as String?,
    );
  }
}

class IntervalsConnectResult {
  const IntervalsConnectResult({
    required this.athleteId,
    this.athleteName,
    required this.initialSyncJobId,
  });

  final String athleteId;
  final String? athleteName;
  final String initialSyncJobId;

  factory IntervalsConnectResult.fromJson(Map<String, dynamic> json) {
    return IntervalsConnectResult(
      athleteId: json['athleteId'] as String,
      athleteName: json['athleteName'] as String?,
      initialSyncJobId: json['initialSyncJobId'] as String,
    );
  }
}

class FileImportResult {
  const FileImportResult({
    required this.importedCount,
    required this.skippedDuplicates,
    required this.failedCount,
  });

  final int importedCount;
  final int skippedDuplicates;
  final int failedCount;

  factory FileImportResult.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] is Map<String, dynamic>
        ? json['summary'] as Map<String, dynamic>
        : json;
    return FileImportResult(
      importedCount: (summary['importedCount'] as num?)?.toInt() ??
          (summary['imported'] as num?)?.toInt() ??
          0,
      skippedDuplicates: (summary['skippedDuplicates'] as num?)?.toInt() ??
          (summary['duplicates'] as num?)?.toInt() ??
          0,
      failedCount: (summary['failedCount'] as num?)?.toInt() ??
          (summary['failed'] as num?)?.toInt() ??
          0,
    );
  }
}

class OnboardingRepository {
  OnboardingRepository(this._dio);

  final Dio _dio;

  Future<IntervalsConnectResult> connectIntervals({
    required String athleteId,
    required String apiKey,
    int importHistoryDays = 365,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/integrations/intervals/connect',
      data: {
        'athleteId': athleteId.trim(),
        'apiKey': apiKey.trim(),
        'importHistoryDays': importHistoryDays,
      },
    );
    return IntervalsConnectResult.fromJson(response.data!);
  }

  Future<SyncJobStatus> getSyncJob(String jobId) async {
    final response = await _dio.get<Map<String, dynamic>>('/sync/jobs/$jobId');
    return SyncJobStatus.fromJson(response.data!);
  }

  Future<FileImportResult> importActivityFiles(List<PlatformFile> files) async {
    final multipartFiles = <MultipartFile>[];
    for (final file in files) {
      if (file.path != null) {
        multipartFiles.add(
          await MultipartFile.fromFile(file.path!, filename: file.name),
        );
      } else if (file.bytes != null) {
        multipartFiles.add(
          MultipartFile.fromBytes(file.bytes!, filename: file.name),
        );
      }
    }

    final formData = FormData.fromMap({'files': multipartFiles});
    final response = await _dio.post<Map<String, dynamic>>(
      '/imports/activities',
      data: formData,
      options: Options(contentType: 'multipart/form-data'),
    );
    return FileImportResult.fromJson(response.data!);
  }

  Future<void> saveZoneSettings(Map<String, dynamic> body) async {
    await _dio.patch<Map<String, dynamic>>('/profile/settings', data: body);
  }
}

final onboardingRepositoryProvider = Provider<OnboardingRepository>((ref) {
  return OnboardingRepository(ref.watch(dioProvider));
});
