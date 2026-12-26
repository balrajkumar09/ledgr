import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/services/cloud_backup_service.dart';

void main() {
  group('v1.15.0 CloudBackupService models', () {
    test('CloudBackupStatus maps persisted fields and flags revoked permissions', () {
      final revoked = CloudBackupStatus.fromMap({
        'autoEnabled': true,
        'hasFolder': true,
        'folderUri': 'content://com.google.android.apps.docs.storage/tree/abc',
        'folderName': 'LedgrBackups',
        'providerName': 'Google Drive',
        'permissionValid': false,
        'lastSuccessMs': 1766750000000,
        'lastSuccessFile': 'backup_2026-12-26_12-00-00.zip',
        'lastSuccessSizeBytes': 245760,
        'lastAttemptMs': 1766751000000,
        'status': 'permission_revoked',
        'message': 'Folder permission revoked',
        'error': 'Folder permission revoked',
        'encryptionEnabled': true,
        'isBusy': false,
        'keepCount': 5,
        'intervalDays': 3,
      });

      expect(revoked.autoEnabled, isTrue);
      expect(revoked.needsFolderReauth, isTrue);
      expect(revoked.folderName, 'LedgrBackups');
      expect(revoked.providerName, 'Google Drive');
      expect(revoked.lastSuccessAt, isNotNull);
      expect(revoked.encryptionEnabled, isTrue);
      expect(revoked.keepCount, 5);
      expect(revoked.intervalDays, 3);
    });

    test('CloudBackupPreview and RunResults deserialize cleanly', () {
      final preview = CloudBackupPreview.fromMap({
        'tempZipPath': '/data/user/0/app.ledgr.ledgr/cache/cloud_restore_tmp/1/picked_backup.zip',
        'fileName': 'backup_2026-12-26_12-00-00.zip',
        'fileSizeBytes': 512000,
        'createdAtMs': 1766750000000,
        'appVersionName': '1.15.0',
        'appVersionCode': 17,
        'dbSchemaVersion': 9,
        'currentDbSchemaVersion': 9,
        'encrypted': false,
        'databaseSizeBytes': 400000,
        'receiptsCount': 3,
        'compatible': true,
      });
      expect(preview.compatible, isTrue);
      expect(preview.receiptsCount, 3);
      expect(preview.createdAt, isNotNull);

      final backupRes = CloudBackupRunResult.fromMap({
        'ok': true,
        'fileName': 'backup_2026-12-26_12-00-00.zip',
        'sizeBytes': 512000,
        'prunedCount': 2,
        'encrypted': false,
        'status': {'status': 'success', 'hasFolder': true, 'permissionValid': true},
      });
      expect(backupRes.ok, isTrue);
      expect(backupRes.prunedCount, 2);
      expect(backupRes.status.status, 'success');

      final restoreRes = CloudRestoreRunResult.fromMap({
        'ok': false,
        'code': 'bad_passphrase',
        'message': 'Incorrect passphrase',
        'status': {'status': 'idle'},
      });
      expect(restoreRes.ok, isFalse);
      expect(restoreRes.errorCode, 'bad_passphrase');
    });

    test('formatBytes formats sizes human-readably', () {
      expect(CloudBackupService.formatBytes(0), '0 B');
      expect(CloudBackupService.formatBytes(512), '512 B');
      expect(CloudBackupService.formatBytes(2048), '2.0 KB');
      expect(CloudBackupService.formatBytes(3 * 1024 * 1024), '3.00 MB');
    });
  });

  group('v1.15.0 Native Android SAF & WorkManager invariants', () {
    final backupDir = Directory('android/app/src/main/kotlin/app/ledgr/ledgr/backup');

    test('uses SAF pickers and WorkManager 3-day periodic unique work with zero OAuth', () {
      final mainActivity = File('android/app/src/main/kotlin/app/ledgr/ledgr/MainActivity.kt').readAsStringSync();
      final worker = File('${backupDir.path}/BackupWorker.kt').readAsStringSync();
      final manager = File('${backupDir.path}/BackupManager.kt').readAsStringSync();
      final metadata = File('${backupDir.path}/BackupMetadata.kt').readAsStringSync();
      final crypto = File('${backupDir.path}/BackupCrypto.kt').readAsStringSync();
      final restore = File('${backupDir.path}/BackupRestoreManager.kt').readAsStringSync();

      expect(mainActivity, contains('ACTION_OPEN_DOCUMENT_TREE'));
      expect(mainActivity, contains('ACTION_OPEN_DOCUMENT'));
      expect(mainActivity, contains('takePersistableUriPermission'));
      expect(mainActivity, isNot(contains('GoogleSignIn')));
      expect(mainActivity, isNot(contains('googleapis.com/drive')));

      final repo = File('${backupDir.path}/BackupRepository.kt').readAsStringSync();
      expect(repo, contains('DEFAULT_INTERVAL_DAYS = 1'));
      expect(repo, contains('KEY_INTERVAL_DAYS'));
      expect(worker, contains('PeriodicWorkRequestBuilder<BackupWorker>'));
      expect(worker, contains('intervalDays'));
      expect(worker, contains('NetworkType.CONNECTED'));
      expect(worker, contains('ExistingPeriodicWorkPolicy.KEEP'));
      expect(worker, contains('ExistingPeriodicWorkPolicy.UPDATE'));
      expect(worker, contains('Result.retry()'));
      expect(mainActivity, contains('setIntervalDays'));

      expect(metadata, contains('RETENTION_KEEP_COUNT = 5'));
      expect(metadata, contains('biometric_enabled'));
      expect(metadata, contains('cloud_backup'));
      expect(metadata, contains('password'));

      expect(crypto, contains('AES/GCM/NoPadding'));
      expect(crypto, contains('PBKDF2WithHmacSHA256'));
      expect(crypto, contains('AndroidKeyStore'));

      expect(manager, contains('PRAGMA wal_checkpoint(FULL)'));
      expect(manager, contains('VACUUM INTO'));
      expect(manager, contains('PRAGMA integrity_check'));
      expect(manager, contains('DocumentFile.fromTreeUri'));
      expect(manager, contains('BackupMutex.tryAcquire'));

      expect(restore, contains('Zip path traversal detected'));
      expect(restore, contains('PRAGMA integrity_check'));
      expect(restore, contains('rollback'));
      expect(restore, contains('BackupMutex.tryAcquire'));

      final proguard = File('android/app/proguard-rules.pro').readAsStringSync();
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(proguard, contains('androidx.room.RoomDatabase'));
      expect(proguard, contains('void <init>()'));
      expect(proguard, contains('androidx.work.impl.WorkDatabase_Impl'));
      expect(gradle, contains('proguard-rules.pro'));

      final widgetsKt = File('android/app/src/main/kotlin/app/ledgr/ledgr/LedgrWidgets.kt').readAsStringSync();
      expect(widgetsKt, contains('showBillCountdown'));
      expect(widgetsKt, contains('#FF5BC0FF'));
      expect(widgetsKt, contains('#FF00F0A8'));
      expect(widgetsKt, contains('#FFFFB547'));
    });

    test('default CloudBackupStatus interval is 1 day', () {
      expect(CloudBackupStatus.empty().intervalDays, 1);
      expect(CloudBackupStatus.fromMap({}).intervalDays, 1);
      expect(CloudBackupStatus.fromMap({'intervalDays': 7}).intervalDays, 7);
    });
  });
}
