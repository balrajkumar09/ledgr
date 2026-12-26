import 'dart:io';
import 'package:flutter/services.dart';

/// Persisted status & settings snapshot returned by native Android SAF Cloud Backup.
class CloudBackupStatus {
  const CloudBackupStatus({
    required this.autoEnabled,
    required this.hasFolder,
    this.folderUri,
    this.folderName,
    this.providerName,
    required this.permissionValid,
    required this.lastSuccessMs,
    this.lastSuccessFile,
    required this.lastSuccessSizeBytes,
    required this.lastAttemptMs,
    required this.status,
    this.message,
    this.error,
    this.retentionNote,
    required this.encryptionEnabled,
    required this.isBusy,
    this.currentOperation,
    this.keepCount = 5,
    this.intervalDays = 1,
  });

  final bool autoEnabled;
  final bool hasFolder;
  final String? folderUri;
  final String? folderName;
  final String? providerName;
  final bool permissionValid;
  final int lastSuccessMs;
  final String? lastSuccessFile;
  final int lastSuccessSizeBytes;
  final int lastAttemptMs;
  final String status;
  final String? message;
  final String? error;
  final String? retentionNote;
  final bool encryptionEnabled;
  final bool isBusy;
  final String? currentOperation;
  final int keepCount;
  final int intervalDays;

  DateTime? get lastSuccessAt =>
      lastSuccessMs > 0 ? DateTime.fromMillisecondsSinceEpoch(lastSuccessMs) : null;

  DateTime? get lastAttemptAt =>
      lastAttemptMs > 0 ? DateTime.fromMillisecondsSinceEpoch(lastAttemptMs) : null;

  bool get needsFolderReauth => hasFolder && !permissionValid;

  factory CloudBackupStatus.empty() => const CloudBackupStatus(
        autoEnabled: false,
        hasFolder: false,
        permissionValid: false,
        lastSuccessMs: 0,
        lastSuccessSizeBytes: 0,
        lastAttemptMs: 0,
        status: 'idle',
        encryptionEnabled: false,
        isBusy: false,
      );

  factory CloudBackupStatus.fromMap(Map<dynamic, dynamic> map) {
    return CloudBackupStatus(
      autoEnabled: map['autoEnabled'] as bool? ?? false,
      hasFolder: map['hasFolder'] as bool? ?? false,
      folderUri: map['folderUri'] as String?,
      folderName: map['folderName'] as String?,
      providerName: map['providerName'] as String?,
      permissionValid: map['permissionValid'] as bool? ?? false,
      lastSuccessMs: (map['lastSuccessMs'] as num?)?.toInt() ?? 0,
      lastSuccessFile: map['lastSuccessFile'] as String?,
      lastSuccessSizeBytes: (map['lastSuccessSizeBytes'] as num?)?.toInt() ?? 0,
      lastAttemptMs: (map['lastAttemptMs'] as num?)?.toInt() ?? 0,
      status: map['status'] as String? ?? 'idle',
      message: map['message'] as String?,
      error: map['error'] as String?,
      retentionNote: map['retentionNote'] as String?,
      encryptionEnabled: map['encryptionEnabled'] as bool? ?? false,
      isBusy: map['isBusy'] as bool? ?? false,
      currentOperation: map['currentOperation'] as String?,
      keepCount: (map['keepCount'] as num?)?.toInt() ?? 5,
      intervalDays: (map['intervalDays'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Preview metadata returned after validating a user-selected backup ZIP before confirmation.
class CloudBackupPreview {
  const CloudBackupPreview({
    required this.tempZipPath,
    required this.fileName,
    required this.fileSizeBytes,
    required this.createdAtMs,
    required this.appVersionName,
    required this.appVersionCode,
    required this.dbSchemaVersion,
    required this.currentDbSchemaVersion,
    required this.encrypted,
    required this.databaseSizeBytes,
    required this.receiptsCount,
    required this.compatible,
    this.compatibilityNote,
  });

  final String tempZipPath;
  final String fileName;
  final int fileSizeBytes;
  final int createdAtMs;
  final String appVersionName;
  final int appVersionCode;
  final int dbSchemaVersion;
  final int currentDbSchemaVersion;
  final bool encrypted;
  final int databaseSizeBytes;
  final int receiptsCount;
  final bool compatible;
  final String? compatibilityNote;

  DateTime? get createdAt =>
      createdAtMs > 0 ? DateTime.fromMillisecondsSinceEpoch(createdAtMs) : null;

  factory CloudBackupPreview.fromMap(Map<dynamic, dynamic> map) {
    return CloudBackupPreview(
      tempZipPath: map['tempZipPath'] as String? ?? '',
      fileName: map['fileName'] as String? ?? 'backup.zip',
      fileSizeBytes: (map['fileSizeBytes'] as num?)?.toInt() ?? 0,
      createdAtMs: (map['createdAtMs'] as num?)?.toInt() ?? 0,
      appVersionName: map['appVersionName'] as String? ?? 'unknown',
      appVersionCode: (map['appVersionCode'] as num?)?.toInt() ?? 0,
      dbSchemaVersion: (map['dbSchemaVersion'] as num?)?.toInt() ?? 0,
      currentDbSchemaVersion: (map['currentDbSchemaVersion'] as num?)?.toInt() ?? 0,
      encrypted: map['encrypted'] as bool? ?? false,
      databaseSizeBytes: (map['databaseSizeBytes'] as num?)?.toInt() ?? 0,
      receiptsCount: (map['receiptsCount'] as num?)?.toInt() ?? 0,
      compatible: map['compatible'] as bool? ?? false,
      compatibilityNote: map['compatibilityNote'] as String?,
    );
  }
}

class CloudBackupRunResult {
  const CloudBackupRunResult({
    required this.ok,
    this.fileName,
    this.sizeBytes = 0,
    this.prunedCount = 0,
    this.retentionNote,
    this.encrypted = false,
    this.errorCode,
    this.errorMessage,
    required this.status,
  });

  final bool ok;
  final String? fileName;
  final int sizeBytes;
  final int prunedCount;
  final String? retentionNote;
  final bool encrypted;
  final String? errorCode;
  final String? errorMessage;
  final CloudBackupStatus status;

  factory CloudBackupRunResult.fromMap(Map<dynamic, dynamic> map) {
    final statusMap = map['status'];
    return CloudBackupRunResult(
      ok: map['ok'] as bool? ?? false,
      fileName: map['fileName'] as String?,
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      prunedCount: (map['prunedCount'] as num?)?.toInt() ?? 0,
      retentionNote: map['retentionNote'] as String?,
      encrypted: map['encrypted'] as bool? ?? false,
      errorCode: map['code'] as String?,
      errorMessage: map['message'] as String?,
      status: statusMap is Map
          ? CloudBackupStatus.fromMap(statusMap)
          : CloudBackupStatus.empty(),
    );
  }
}

class CloudRestoreRunResult {
  const CloudRestoreRunResult({
    required this.ok,
    this.appVersionName,
    this.receiptsRestored = 0,
    this.prefsRestored = 0,
    this.migratedFromOlderSchema = false,
    this.errorCode,
    this.errorMessage,
    required this.status,
  });

  final bool ok;
  final String? appVersionName;
  final int receiptsRestored;
  final int prefsRestored;
  final bool migratedFromOlderSchema;
  final String? errorCode;
  final String? errorMessage;
  final CloudBackupStatus status;

  factory CloudRestoreRunResult.fromMap(Map<dynamic, dynamic> map) {
    final statusMap = map['status'];
    return CloudRestoreRunResult(
      ok: map['ok'] as bool? ?? false,
      appVersionName: map['appVersionName'] as String?,
      receiptsRestored: (map['receiptsRestored'] as num?)?.toInt() ?? 0,
      prefsRestored: (map['prefsRestored'] as num?)?.toInt() ?? 0,
      migratedFromOlderSchema: map['migratedFromOlderSchema'] as bool? ?? false,
      errorCode: map['code'] as String?,
      errorMessage: map['message'] as String?,
      status: statusMap is Map
          ? CloudBackupStatus.fromMap(statusMap)
          : CloudBackupStatus.empty(),
    );
  }
}

/// Dart bridge to Android Storage Access Framework + WorkManager cloud backup engine.
class CloudBackupService {
  CloudBackupService._();
  static final CloudBackupService instance = CloudBackupService._();

  static const _channel = MethodChannel('app.ledgr/cloud_backup');

  bool get isSupported => Platform.isAndroid;

  Future<CloudBackupStatus> getStatus() async {
    if (!isSupported) return CloudBackupStatus.empty();
    final res = await _channel.invokeMapMethod<dynamic, dynamic>('getStatus');
    return res != null ? CloudBackupStatus.fromMap(res) : CloudBackupStatus.empty();
  }

  /// Launches Android `ACTION_OPEN_DOCUMENT_TREE` and persists read/write URI permission.
  /// Returns `null` if the user cancels.
  Future<CloudBackupStatus?> selectBackupFolder() async {
    if (!isSupported) return null;
    final res = await _channel.invokeMapMethod<dynamic, dynamic>('selectBackupFolder');
    return res != null ? CloudBackupStatus.fromMap(res) : null;
  }

  Future<CloudBackupStatus> clearBackupFolder() async {
    if (!isSupported) return CloudBackupStatus.empty();
    final res = await _channel.invokeMapMethod<dynamic, dynamic>('clearBackupFolder');
    return res != null ? CloudBackupStatus.fromMap(res) : CloudBackupStatus.empty();
  }

  Future<CloudBackupStatus> setAutoBackupEnabled(bool enabled) async {
    if (!isSupported) return CloudBackupStatus.empty();
    final res = await _channel.invokeMapMethod<dynamic, dynamic>(
      'setAutoBackupEnabled',
      {'enabled': enabled},
    );
    return res != null ? CloudBackupStatus.fromMap(res) : CloudBackupStatus.empty();
  }

  Future<CloudBackupStatus> setIntervalDays(int days) async {
    if (!isSupported) return CloudBackupStatus.empty();
    final safe = days.clamp(1, 90);
    final res = await _channel.invokeMapMethod<dynamic, dynamic>(
      'setIntervalDays',
      {'intervalDays': safe},
    );
    return res != null ? CloudBackupStatus.fromMap(res) : CloudBackupStatus.empty();
  }

  Future<CloudBackupStatus> setEncryption({
    required bool enabled,
    String? passphrase,
  }) async {
    if (!isSupported) return CloudBackupStatus.empty();
    final res = await _channel.invokeMapMethod<dynamic, dynamic>(
      'setEncryption',
      {'enabled': enabled, 'passphrase': passphrase},
    );
    return res != null ? CloudBackupStatus.fromMap(res) : CloudBackupStatus.empty();
  }

  Future<CloudBackupRunResult> runBackupNow() async {
    final res = await _channel.invokeMapMethod<dynamic, dynamic>('runBackupNow');
    if (res == null) {
      throw PlatformException(code: 'null_result', message: 'No response from backup engine.');
    }
    return CloudBackupRunResult.fromMap(res);
  }

  /// Launches Android `ACTION_OPEN_DOCUMENT`, stages the ZIP privately, and validates structure & metadata.
  /// Returns `null` if the user cancels.
  Future<CloudBackupPreview?> pickBackupForRestore() async {
    if (!isSupported) return null;
    final res = await _channel.invokeMapMethod<dynamic, dynamic>('pickBackupForRestore');
    return res != null ? CloudBackupPreview.fromMap(res) : null;
  }

  Future<void> discardStagedRestore(String tempZipPath) async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('discardStagedRestore', {'tempZipPath': tempZipPath});
  }

  Future<CloudRestoreRunResult> performRestore({
    required String tempZipPath,
    String? passphrase,
  }) async {
    final res = await _channel.invokeMapMethod<dynamic, dynamic>(
      'performRestore',
      {'tempZipPath': tempZipPath, 'passphrase': passphrase},
    );
    if (res == null) {
      throw PlatformException(code: 'null_result', message: 'No response from restore engine.');
    }
    return CloudRestoreRunResult.fromMap(res);
  }

  /// Formats a byte count cleanly (`420 KB`, `3.2 MB`, etc.).
  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}
