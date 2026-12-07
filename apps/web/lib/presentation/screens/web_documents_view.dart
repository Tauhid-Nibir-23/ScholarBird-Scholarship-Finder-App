import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:url_launcher/url_launcher.dart';

import 'web_file_picker.dart';

/// Private Supabase Document Vault for Web users backed by Cloud Functions
/// signed URLs via [UserDocumentRepository].
class WebDocumentsView extends StatefulWidget {
  const WebDocumentsView({
    super.key,
    this.filePicker,
  });

  final Future<WebPickedFile?> Function()? filePicker;

  @override
  State<WebDocumentsView> createState() => _WebDocumentsViewState();
}

class _WebDocumentsViewState extends State<WebDocumentsView> {
  String? _busySlotId;

  Future<void> _uploadForSlot(
    UserDocumentRepository repo,
    UserDocumentSlot slot,
  ) async {
    setState(() => _busySlotId = slot.id);
    try {
      final picker = widget.filePicker ?? pickWebDocumentFile;
      final picked = await picker();
      if (picked == null) return;
      await repo.uploadDocument(
        documentType: slot.id,
        fileName: picked.fileName,
        bytes: picked.bytes,
        contentType: picked.contentType,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${slot.label} uploaded securely.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Document upload failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _busySlotId = null);
    }
  }

  Future<void> _viewDocument(
    UserDocumentRepository repo,
    UserDocumentSlot slot,
  ) async {
    setState(() => _busySlotId = slot.id);
    try {
      final url = await repo.getSignedDownloadUrl(documentType: slot.id);
      final uri = Uri.tryParse(url);
      if (uri != null) {
        await launchUrl(uri);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to open signed document link: $e')),
      );
    } finally {
      if (mounted) setState(() => _busySlotId = null);
    }
  }

  Future<void> _deleteDocument(
    UserDocumentRepository repo,
    UserDocumentSlot slot,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Document'),
        content: Text('Remove "${slot.label}" from your private vault?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _busySlotId = slot.id);
    try {
      await repo.deleteDocument(documentType: slot.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${slot.label} deleted.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _busySlotId = null);
    }
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final repo = deps.documentRepository;
    final uid = deps.authRepository.currentUser?.uid;

    return Scaffold(
      backgroundColor: ScholarBirdColors.background,
      appBar: AppBar(title: const Text('Documents Vault')),
      body: uid == null || repo == null
          ? const ScholarBirdStateView.empty(
              icon: Icons.folder_outlined,
              title: 'Document Vault Unavailable',
              message:
                  'Sign in with an active backend session to manage private documents.',
            )
          : StreamBuilder<List<UserDocumentRecord>>(
              stream: repo.watchDocuments(uid),
              builder: (_, snap) {
                if (snap.hasError) {
                  return const ScholarBirdStateView.error(
                    message: 'Could not load documents vault.',
                  );
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const ScholarBirdStateView.loading(
                    message: 'Loading private documents…',
                  );
                }
                final byId = <String, UserDocumentRecord>{
                  for (final doc in snap.data ?? const <UserDocumentRecord>[])
                    doc.documentType: doc,
                };

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        const Card(
                          color: ScholarBirdColors.primarySoft,
                          child: Padding(
                            padding: EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.verified_user_outlined,
                                  color: ScholarBirdColors.primaryDark,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'All files are stored privately in encrypted Supabase storage and opened via expiring server-signed URLs (PDF, PNG, JPG up to 10 MB).',
                                    style: AppText.caption,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        ...UserDocumentSlot.values.map((slot) {
                          final record = byId[slot.id] ??
                              UserDocumentRecord(documentType: slot.id);
                          final busy = _busySlotId == slot.id;
                          final sizeText = _formatSize(record.fileSizeBytes);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: record.isUploaded
                                    ? AppColors.successSoft
                                    : ScholarBirdColors.primarySoft,
                                child: Icon(
                                  record.isUploaded
                                      ? Icons.check_circle_outline
                                      : Icons.upload_file_outlined,
                                  color: record.isUploaded
                                      ? AppColors.success
                                      : ScholarBirdColors.primary,
                                ),
                              ),
                              title: Text(slot.label, style: AppText.title),
                              subtitle: Text(
                                record.isUploaded
                                    ? '${record.fileName}${sizeText.isEmpty ? '' : ' · $sizeText'}'
                                    : 'Not uploaded yet',
                              ),
                              trailing: busy
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : Wrap(
                                      spacing: 4,
                                      children: [
                                        if (record.isUploaded) ...[
                                          IconButton(
                                            tooltip: 'View signed document',
                                            icon: const Icon(
                                                Icons.visibility_outlined),
                                            onPressed: () =>
                                                _viewDocument(repo, slot),
                                          ),
                                          IconButton(
                                            tooltip: 'Delete document',
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              color: AppColors.danger,
                                            ),
                                            onPressed: () =>
                                                _deleteDocument(repo, slot),
                                          ),
                                        ],
                                        TextButton(
                                          onPressed: () =>
                                              _uploadForSlot(repo, slot),
                                          child: Text(
                                            record.isUploaded
                                                ? 'Replace'
                                                : 'Upload',
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
