import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../services/cloud_backup_service.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/motion.dart';

class CloudBackupScreen extends StatefulWidget {
  const CloudBackupScreen({super.key, required this.ctrl});
  final AppController ctrl;

  @override
  State<CloudBackupScreen> createState() => _CloudBackupScreenState();
}

class _CloudBackupScreenState extends State<CloudBackupScreen> {
  final CloudBackupService _service = CloudBackupService.instance;
  CloudBackupStatus _status = CloudBackupStatus.empty();
  bool _loading = true;
  bool _working = false;
  String? _workingLabel;

  @override
  void initState() {
    super.initState();
    _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    try {
      final st = await _service.getStatus();
      if (mounted) {
        setState(() {
          _status = st;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    final p = context.p;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? p.expense : null,
        duration: Duration(seconds: isError ? 5 : 4),
      ),
    );
  }

  Future<void> _chooseFolder() async {
    if (_working) return;
    widget.ctrl.suppressNextAutoLock = true;
    try {
      final updated = await _service.selectBackupFolder();
      if (updated != null && mounted) {
        setState(() => _status = updated);
        _snack('Backup folder saved: ${updated.folderName ?? 'Selected folder'}');
      }
    } on PlatformException catch (e) {
      _snack(e.message ?? 'Could not select backup folder.', isError: true);
    } catch (e) {
      _snack('Folder selection failed: $e', isError: true);
    }
  }

  String _intervalText(int days) => days == 1 ? '1 day' : '$days days';

  Future<void> _toggleAuto(bool next) async {
    if (_working) return;
    if (next && !_status.hasFolder) {
      await _chooseFolder();
      if (!_status.hasFolder) return;
    }
    try {
      final updated = await _service.setAutoBackupEnabled(next);
      if (mounted) {
        setState(() => _status = updated);
        _snack(
          next
              ? 'Automatic backups enabled (about every ${_intervalText(updated.intervalDays)} when online).'
              : 'Automatic backups paused.',
        );
      }
    } on PlatformException catch (e) {
      _snack(e.message ?? 'Could not update auto-backup setting.', isError: true);
    }
  }

  Future<void> _pickIntervalDays() async {
    if (_working) return;
    final p = context.p;
    final current = _status.intervalDays;
    final presets = [1, 2, 3, 7, 14, 30];
    final customCtrl = TextEditingController(text: current.toString());
    String? err;

    final chosen = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('BACKUP FREQUENCY', style: microLabel(p.textSecondary)),
              const SizedBox(height: 6),
              Text(
                'Choose how often automatic cloud backup should run (1–90 days).',
                style: TextStyle(color: p.textTertiary, fontSize: 12),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: presets.map((d) {
                  final active = d == current;
                  return ChoiceChip(
                    label: Text(d == 1 ? 'Daily (1d)' : '${d}d'),
                    selected: active,
                    selectedColor: p.accent,
                    labelStyle: TextStyle(
                      color: active ? Colors.white : p.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                    onSelected: (_) => Navigator.pop(ctx, d),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: customCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: 'Custom days (1–90)',
                        errorText: err,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    ),
                    onPressed: () {
                      final parsed = int.tryParse(customCtrl.text.trim());
                      if (parsed == null || parsed < 1 || parsed > 90) {
                        setSheet(() => err = 'Enter 1–90');
                        return;
                      }
                      Navigator.pop(ctx, parsed);
                    },
                    child: const Text(
                      'Save',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    customCtrl.dispose();
    if (chosen == null || chosen == current) return;

    try {
      final updated = await _service.setIntervalDays(chosen);
      if (mounted) {
        setState(() => _status = updated);
        _snack('Auto backup interval updated to every ${_intervalText(updated.intervalDays)}.');
      }
    } on PlatformException catch (e) {
      _snack(e.message ?? 'Could not update backup frequency.', isError: true);
    }
  }

  Future<void> _clearFolder() async {
    if (_working) return;
    final p = context.p;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove backup folder?', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800)),
        content: Text(
          'This disconnects the selected folder and pauses automatic backups. Existing ZIP files in your cloud storage will NOT be deleted.',
          style: TextStyle(color: p.textSecondary, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final updated = await _service.clearBackupFolder();
    if (mounted) setState(() => _status = updated);
  }

  Future<void> _toggleEncryption(bool next) async {
    if (_working) return;
    if (!next) {
      final updated = await _service.setEncryption(enabled: false);
      if (mounted) {
        setState(() => _status = updated);
        _snack('Backup encryption turned off. New backups will be plain ZIP files.');
      }
      return;
    }
    await _promptAndSavePassphrase();
  }

  Future<void> _promptAndSavePassphrase() async {
    final p = context.p;
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? err;
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('AES-256 Backup Passphrase', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800, fontSize: 17)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Encrypts backup contents with AES-256-GCM inside the ZIP. Remember this passphrase — without it, encrypted backups cannot be restored on a new device.',
                  style: TextStyle(color: p.textSecondary, fontSize: 12.2, height: 1.4),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Passphrase (min 4 characters)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: confirmCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirm passphrase',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(err!, style: TextStyle(color: p.expense, fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.accent),
              onPressed: () {
                final a = passCtrl.text;
                final b = confirmCtrl.text;
                if (a.length < 4) {
                  setDlg(() => err = 'Use at least 4 characters.');
                  return;
                }
                if (a != b) {
                  setDlg(() => err = 'Passphrases do not match.');
                  return;
                }
                Navigator.pop(ctx, a);
              },
              child: const Text('Enable Encryption', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
    passCtrl.dispose();
    confirmCtrl.dispose();
    if (saved == null) return;
    try {
      final updated = await _service.setEncryption(enabled: true, passphrase: saved);
      if (mounted) {
        setState(() => _status = updated);
        _snack('AES-256-GCM encryption enabled (passphrase protected by Android Keystore).');
      }
    } on PlatformException catch (e) {
      _snack(e.message ?? 'Could not enable encryption.', isError: true);
    }
  }

  Future<void> _runBackupNow() async {
    if (_working || _status.isBusy) return;
    if (!_status.hasFolder || _status.needsFolderReauth) {
      _snack('Please select a valid backup folder first.', isError: true);
      return;
    }
    setState(() {
      _working = true;
      _workingLabel = 'Creating snapshot & uploading ZIP...';
    });
    try {
      final res = await _service.runBackupNow();
      if (!mounted) return;
      setState(() {
        _status = res.status;
        _working = false;
        _workingLabel = null;
      });
      if (res.ok) {
        final pruned = res.prunedCount > 0 ? ' · Removed ${res.prunedCount} older' : '';
        final enc = res.encrypted ? ' · AES-256' : '';
        _snack('Saved ${res.fileName} (${CloudBackupService.formatBytes(res.sizeBytes)}$enc$pruned)');
      } else {
        _snack(res.errorMessage ?? 'Backup failed.', isError: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _workingLabel = null;
        });
      }
      _snack('Backup failed: $e', isError: true);
      await _refreshStatus();
    }
  }

  Future<void> _startRestoreFlow() async {
    if (_working || _status.isBusy) return;
    widget.ctrl.suppressNextAutoLock = true;
    setState(() {
      _working = true;
      _workingLabel = 'Opening picker & validating backup...';
    });

    CloudBackupPreview? preview;
    try {
      preview = await _service.pickBackupForRestore();
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _workingLabel = null;
        });
      }
      _snack(e.message ?? 'Invalid or unreadable backup file.', isError: true);
      return;
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _workingLabel = null;
        });
      }
      _snack('Could not read selected backup: $e', isError: true);
      return;
    }

    if (!mounted) return;
    setState(() {
      _working = false;
      _workingLabel = null;
    });
    if (preview == null) return;

    final p = context.p;
    final passCtrl = TextEditingController();
    String? inlineErr;
    final createdLabel = preview.createdAt != null
        ? DateFormat('MMM d, yyyy · h:mm a').format(preview.createdAt!.toLocal())
        : 'Unknown date';

    final decision = await showDialog<({bool confirmed, String? passphrase})>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(
            preview!.compatible ? 'Restore Cloud Backup?' : 'Incompatible Backup',
            style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800, fontSize: 17),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    children: [
                      _detailRow(p, 'File', preview.fileName),
                      _detailRow(p, 'Created', createdLabel),
                      _detailRow(p, 'App version', 'v${preview.appVersionName} (DB v${preview.dbSchemaVersion})'),
                      _detailRow(p, 'Archive size', CloudBackupService.formatBytes(preview.fileSizeBytes)),
                      _detailRow(p, 'Receipts', '${preview.receiptsCount} files'),
                      _detailRow(p, 'Encryption', preview.encrypted ? 'AES-256-GCM' : 'Standard ZIP'),
                    ],
                  ),
                ),
                if (preview.compatibilityNote != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (preview.compatible ? p.warning : p.expense).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: (preview.compatible ? p.warning : p.expense).withValues(alpha: 0.45)),
                    ),
                    child: Text(
                      preview.compatibilityNote!,
                      style: TextStyle(
                        color: preview.compatible ? p.warning : p.expense,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                if (preview.compatible) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Restoring replaces your current database, app preferences (except device lock & cloud backup settings), and receipt attachments.',
                    style: TextStyle(color: p.textSecondary, fontSize: 12, height: 1.4),
                  ),
                ],
                if (preview.compatible && preview.encrypted) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Backup passphrase',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                if (inlineErr != null) ...[
                  const SizedBox(height: 8),
                  Text(inlineErr!, style: TextStyle(color: p.expense, fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, (confirmed: false, passphrase: null)),
              child: const Text('Cancel'),
            ),
            if (preview.compatible)
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: p.accent),
                onPressed: () {
                  if (preview!.encrypted && passCtrl.text.isEmpty) {
                    setDlg(() => inlineErr = 'Enter the passphrase used when creating this backup.');
                    return;
                  }
                  Navigator.pop(ctx, (confirmed: true, passphrase: preview.encrypted ? passCtrl.text : null));
                },
                child: const Text('Restore Now', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
          ],
        ),
      ),
    );
    passCtrl.dispose();

    if (decision == null || !decision.confirmed) {
      await _service.discardStagedRestore(preview.tempZipPath);
      return;
    }

    setState(() {
      _working = true;
      _workingLabel = 'Validating & restoring backup safely...';
    });

    try {
      await widget.ctrl.closeDatabaseForRestore();
      final res = await _service.performRestore(
        tempZipPath: preview.tempZipPath,
        passphrase: decision.passphrase,
      );
      await widget.ctrl.reloadAfterCloudRestore();

      if (!mounted) return;
      setState(() {
        _status = res.status;
        _working = false;
        _workingLabel = null;
      });
      if (res.ok) {
        final mig = res.migratedFromOlderSchema ? ' (schema upgraded)' : '';
        _snack('Restored v${res.appVersionName} backup$mig · ${res.receiptsRestored} receipts, ${res.prefsRestored} prefs');
      } else {
        _snack(res.errorMessage ?? 'Restore failed safely.', isError: true);
      }
    } catch (e) {
      await widget.ctrl.reloadAfterCloudRestore();
      if (mounted) {
        setState(() {
          _working = false;
          _workingLabel = null;
        });
      }
      _snack('Restore failed: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final st = _status;
    final lastOk = st.lastSuccessAt != null
        ? DateFormat('MMM d, yyyy · h:mm a').format(st.lastSuccessAt!.toLocal())
        : 'Never';
    final statusColor = _statusAccentColor(p, st);
    final statusLabel = _statusLabel(st);
    final busy = _working || st.isBusy;

    return Scaffold(
      backgroundColor: p.scaffoldBg,
      appBar: AppBar(
        backgroundColor: p.scaffoldBg,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Cloud Backup & Restore',
          style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800, fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh status',
            onPressed: busy ? null : _refreshStatus,
            icon: Icon(Icons.refresh_rounded, color: p.textSecondary),
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: p.accent))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
              children: [
                // Status Hero Card
                LedgrCard(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [p.heroStart, p.heroEnd],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                            ),
                            child: Icon(
                              st.needsFolderReauth
                                  ? Icons.cloud_off_rounded
                                  : st.autoEnabled
                                      ? Icons.cloud_done_rounded
                                      : Icons.cloud_outlined,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Your Cloud, Your Control',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Google Drive, OneDrive, Dropbox & local folders via Android SAF · Zero OAuth',
                                  style: TextStyle(color: Colors.white.withValues(alpha: 0.68), fontSize: 11.4),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                busy ? (_workingLabel ?? 'Operation in progress...') : statusLabel,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.2,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (busy)
                              const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('LAST SUCCESSFUL BACKUP', style: microLabel(Colors.white.withValues(alpha: 0.55), size: 9)),
                                const SizedBox(height: 3),
                                Text(
                                  lastOk,
                                  style: const TextStyle(color: Colors.white, fontSize: 12.8, fontWeight: FontWeight.w700),
                                ),
                                if (st.lastSuccessSizeBytes > 0)
                                  Text(
                                    '${st.lastSuccessFile ?? ''} · ${CloudBackupService.formatBytes(st.lastSuccessSizeBytes)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.62), fontSize: 10.6),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                if (st.needsFolderReauth || (st.error != null && st.error!.isNotEmpty)) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: p.expense.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.expense.withValues(alpha: 0.42)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.error_outline_rounded, color: p.expense, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                st.needsFolderReauth ? 'Folder permission needs renewal' : 'Last backup issue',
                                style: TextStyle(color: p.expense, fontSize: 12.8, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                st.message ?? st.error ?? 'Unknown error occurred.',
                                style: TextStyle(color: p.textPrimary, fontSize: 12, height: 1.35),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (st.retentionNote != null && st.retentionNote!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.warning.withValues(alpha: 0.36)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline_rounded, color: p.warning, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            st.retentionNote!,
                            style: TextStyle(color: p.textSecondary, fontSize: 11.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 18),
                Text('AUTOMATIC BACKUP', style: microLabel(p.textSecondary)),
                const SizedBox(height: 8),
                LedgrCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: _iconBox(Icons.schedule_rounded, st.autoEnabled ? p.income : p.textSecondary),
                        title: Text(
                          'Automatic Cloud Backup',
                          style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          st.autoEnabled
                              ? 'Every ~${_intervalText(st.intervalDays)} when connected (Android controls exact timing)'
                              : 'Off · Tap to back up automatically every ${_intervalText(st.intervalDays)}',
                          style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                        ),
                        value: st.autoEnabled,
                        activeThumbColor: p.income,
                        onChanged: busy ? null : _toggleAuto,
                      ),
                      Divider(height: 1, indent: 66, endIndent: 16, color: p.border),
                      ListTile(
                        leading: _iconBox(Icons.calendar_today_rounded, p.accent),
                        title: Text(
                          'Backup Frequency',
                          style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Every ${_intervalText(st.intervalDays)} · Tap to customise (1–90 days)',
                          style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: p.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${st.intervalDays}d',
                                style: TextStyle(color: p.accent, fontSize: 11.5, fontWeight: FontWeight.w800),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right_rounded, color: p.textTertiary, size: 20),
                          ],
                        ),
                        onTap: busy ? null : _pickIntervalDays,
                      ),
                      Divider(height: 1, indent: 66, endIndent: 16, color: p.border),
                      ListTile(
                        leading: _iconBox(
                          Icons.folder_rounded,
                          st.needsFolderReauth ? p.expense : (st.hasFolder ? p.accent : p.textSecondary),
                        ),
                        title: Text(
                          st.hasFolder ? (st.folderName ?? 'Selected Folder') : 'Choose Backup Location',
                          style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          st.hasFolder
                              ? '${st.providerName ?? 'Storage provider'} · ${st.permissionValid ? 'Select once & reused automatically' : 'Permission expired — tap to re-select'}'
                              : 'Pick a folder in Google Drive, OneDrive, Dropbox, or device storage',
                          style: TextStyle(
                            color: st.needsFolderReauth ? p.expense : p.textTertiary,
                            fontSize: 11.5,
                          ),
                        ),
                        trailing: st.hasFolder
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Disconnect folder',
                                    icon: Icon(Icons.close_rounded, color: p.textTertiary, size: 19),
                                    onPressed: busy ? null : _clearFolder,
                                  ),
                                  Icon(Icons.chevron_right_rounded, color: p.textTertiary, size: 20),
                                ],
                              )
                            : Icon(Icons.chevron_right_rounded, color: p.textTertiary, size: 20),
                        onTap: busy ? null : _chooseFolder,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: BouncyTap(
                        onTap: busy ? () {} : _runBackupNow,
                        child: Container(
                          height: 50,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: busy
                                  ? [p.surfaceElevated, p.surfaceElevated]
                                  : [p.accent, Color.lerp(p.accent, p.income, 0.3)!],
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.backup_rounded,
                                color: busy ? p.textTertiary : Colors.white,
                                size: 19,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Backup Now',
                                style: TextStyle(
                                  color: busy ? p.textTertiary : Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: BouncyTap(
                        onTap: busy ? () {} : _startRestoreFlow,
                        child: Container(
                          height: 50,
                          decoration: BoxDecoration(
                            color: p.surfaceElevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: p.borderStrong),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.restore_rounded,
                                color: busy ? p.textTertiary : p.textPrimary,
                                size: 19,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Restore Backup',
                                style: TextStyle(
                                  color: busy ? p.textTertiary : p.textPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),
                Text('SECURITY & RETENTION', style: microLabel(p.textSecondary)),
                const SizedBox(height: 8),
                LedgrCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: _iconBox(Icons.enhanced_encryption_rounded, st.encryptionEnabled ? p.income : p.textSecondary),
                        title: Text(
                          'AES-256 Backup Encryption',
                          style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          st.encryptionEnabled
                              ? 'Protected with AES-256-GCM · Passphrase wrapped in Android Keystore'
                              : 'Optional · Default creates a standard openable ZIP archive',
                          style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                        ),
                        value: st.encryptionEnabled,
                        activeThumbColor: p.income,
                        onChanged: busy ? null : _toggleEncryption,
                      ),
                      if (st.encryptionEnabled) ...[
                        Divider(height: 1, indent: 66, endIndent: 16, color: p.border),
                        ListTile(
                          leading: _iconBox(Icons.password_rounded, p.warning),
                          title: Text('Change Encryption Passphrase', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                          subtitle: Text('Applies to future backups only', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
                          trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary, size: 20),
                          onTap: busy ? null : _promptAndSavePassphrase,
                        ),
                      ],
                      Divider(height: 1, indent: 66, endIndent: 16, color: p.border),
                      ListTile(
                        leading: _iconBox(Icons.auto_delete_rounded, p.accent),
                        title: Text('Retention Policy', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          'Keeps the latest ${st.keepCount} backups (backup_YYYY-MM-DD_HH-mm-ss.zip). Never deletes other files.',
                          style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                        ),
                      ),
                      Divider(height: 1, indent: 66, endIndent: 16, color: p.border),
                      ListTile(
                        leading: _iconBox(Icons.shield_outlined, p.income),
                        title: Text('What Is Included', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          'SQLite database, sanitized preferences & receipt attachments. Excludes cache, temp files, biometric lock & secrets.',
                          style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _iconBox(IconData icon, Color color) => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, color: color, size: 19),
      );

  Widget _detailRow(LedgrPalette p, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(
              width: 88,
              child: Text(label, style: TextStyle(color: p.textTertiary, fontSize: 11.6, fontWeight: FontWeight.w600)),
            ),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.textPrimary, fontSize: 11.8, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );

  Color _statusAccentColor(LedgrPalette p, CloudBackupStatus st) {
    switch (st.status) {
      case 'success':
      case 'restored':
        return p.income;
      case 'running':
        return p.accent;
      case 'permission_revoked':
      case 'upload_failed':
      case 'upload_incomplete':
      case 'insufficient_storage':
      case 'provider_unavailable':
      case 'backup_error':
      case 'encryption_error':
        return p.expense;
      default:
        return st.hasFolder ? p.warning : Colors.white54;
    }
  }

  String _statusLabel(CloudBackupStatus st) {
    switch (st.status) {
      case 'success':
        return 'Up to date · ${st.lastSuccessFile ?? 'Backup saved'}';
      case 'restored':
        return st.message ?? 'Backup restored successfully';
      case 'ready':
        return 'Folder ready · Tap Backup Now to run first backup';
      case 'running':
        return st.message ?? 'Backup in progress...';
      case 'permission_revoked':
        return 'Permission expired · Re-select folder';
      case 'no_folder':
        return 'Choose a backup folder to get started';
      case 'idle':
        return st.hasFolder ? 'Ready' : 'Not configured yet';
      default:
        return st.error ?? st.message ?? 'Needs attention';
    }
  }
}
