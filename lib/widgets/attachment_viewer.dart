import 'dart:io';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import '../theme/ledgr_theme.dart';

/// Opens a full-screen interactive viewer for a locally stored receipt image or PDF attachment.
Future<void> showAttachmentViewer(
  BuildContext context, {
  required String filePath,
  String? title,
}) async {
  final exists = File(filePath).existsSync();
  if (!exists) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Attachment file not found on this device.')),
    );
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _AttachmentViewerScreen(
        filePath: filePath,
        title: title ?? p.basename(filePath),
      ),
    ),
  );
}

class _AttachmentViewerScreen extends StatelessWidget {
  const _AttachmentViewerScreen({
    required this.filePath,
    required this.title,
  });

  final String filePath;
  final String title;

  bool get _isPdf => filePath.toLowerCase().endsWith('.pdf');

  @override
  Widget build(BuildContext context) {
    final pal = context.p;
    final file = File(filePath);
    final sizeKb = (file.existsSync() ? file.lengthSync() : 0) / 1024.0;
    final sizeText = sizeKb >= 1024
        ? '${(sizeKb / 1024.0).toStringAsFixed(2)} MB'
        : '${sizeKb.toStringAsFixed(0)} KB';

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.85),
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              sizeText,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 11),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Share / Open externally',
            icon: const Icon(Icons.share_rounded, color: Colors.white),
            onPressed: () async {
              HapticFeedback.selectionClick();
              try {
                await SharePlus.instance.share(
                  ShareParams(
                    files: [
                      XFile(
                        filePath,
                        mimeType: _isPdf ? 'application/pdf' : 'image/*',
                      ),
                    ],
                    subject: title,
                  ),
                );
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Could not share attachment: $e')),
                );
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: _isPdf
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          color: pal.expense.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: pal.expense.withValues(alpha: 0.4)),
                        ),
                        child: Icon(Icons.picture_as_pdf_rounded, color: pal.expense, size: 42),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        p.basename(filePath),
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'PDF document ($sizeText) · Tap below to open or share with another app.',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12.5),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: pal.accent,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        ),
                        onPressed: () async {
                          await SharePlus.instance.share(
                            ShareParams(
                              files: [XFile(filePath, mimeType: 'application/pdf')],
                              subject: title,
                            ),
                          );
                        },
                        icon: const Icon(Icons.open_in_new_rounded, color: Colors.white, size: 18),
                        label: const Text('Open / Share PDF', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
              )
            : InteractiveViewer(
                minScale: 0.8,
                maxScale: 5.0,
                child: Center(
                  child: Image.file(
                    file,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Text(
                      'Could not decode image file.',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
