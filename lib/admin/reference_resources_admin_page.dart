/// Admin Reference Resources management page.
///
/// Lets admins upload a file to Supabase Storage, browse the existing
/// library, and edit / delete documents in the `reference_resources`
/// Firestore collection.
library;

import 'package:flutter/material.dart';

import '../models/reference_resource_model.dart';
import '../services/reference_resource_file_service.dart';
import '../services/reference_resources_service.dart';
import 'admin_ui.dart';
import 'widgets/admin_dialogs.dart';
import 'widgets/admin_section.dart';

/// Generates a placeholder id used for the storage path while the
/// editor sheet is open. Supabase mints the canonical id on insert,
/// but the file upload needs a stable prefix before that happens.
String _newPlaceholderId() {
  final now = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final rand =
      (DateTime.now().millisecondsSinceEpoch ^ now.hashCode).toRadixString(36);
  return 'tmp_$now$rand';
}

/// Admin upload page for reference resources.
class ReferenceResourcesAdminPage extends StatefulWidget {
  const ReferenceResourcesAdminPage({super.key});

  @override
  State<ReferenceResourcesAdminPage> createState() =>
      _ReferenceResourcesAdminPageState();
}

class _ReferenceResourcesAdminPageState
    extends State<ReferenceResourcesAdminPage> {
  bool _uploading = false;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AdminPageHeader(
              title: 'Reference Resources',
              subtitle:
                  'Upload sample CVs, SOPs, recommendation letters and other documents students can download.',
            ),
            const SizedBox(height: 16),
            AdminSection(
              title: 'Upload from device',
              subtitle:
                  'Pick a PDF / DOCX / image from your computer or phone. It will be uploaded to Supabase Storage and pre-fill the new-resource form below.',
              icon: Icons.cloud_upload_outlined,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stacked = constraints.maxWidth < 520;
                  final button = FilledButton.icon(
                    onPressed: _uploading ? null : _uploadAndOpenEditor,
                    icon: _uploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.upload_file_rounded, size: 18),
                    label: Text(_uploading ? 'Uploading…' : 'Upload PDF'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AdminPalette.primary,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  );
                  final hint = Text(
                    'Files are saved to the '
                    '"${ReferenceResourceFileService.bucketName}" bucket and made '
                    'publicly downloadable from the Reference Resources page.',
                    style:
                        const TextStyle(fontSize: 12, color: AdminPalette.body),
                  );
                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        button,
                        const SizedBox(height: 10),
                        hint,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      button,
                      const SizedBox(width: 14),
                      Expanded(child: hint),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            AdminSection(
              title: 'Library',
              subtitle:
                  'Edit, publish, or delete existing resources. Drafts are visible only to admins.',
              icon: Icons.collections_bookmark_outlined,
              child: _buildLibrary(context),
            ),
          ],
        ),
      );

  /// Streams every resource (drafts + published) and renders a list with
  /// per-row edit / publish-toggle / delete actions.
  Widget _buildLibrary(BuildContext context) {
    return StreamBuilder<List<ReferenceResourceModel>>(
      stream: ReferenceResourcesService.instance
          .streamResources(publishedOnly: false),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return _libraryError(context, snapshot.error.toString());
        }
        final items = snapshot.data ?? const <ReferenceResourceModel>[];
        if (items.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No resources yet. Upload a PDF above to seed the library.',
              style: TextStyle(color: AdminPalette.body, fontSize: 13),
            ),
          );
        }
        return Column(
          children: [
            for (final r in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _LibraryRow(
                  resource: r,
                  onEdit: () => _openEditor(context, r),
                  onTogglePublished: () => _togglePublished(r),
                  onDelete: () => _confirmAndDelete(context, r),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _libraryError(BuildContext context, String message) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFFCA5A5)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Color(0xFFB91C1C)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Library load failed: $message',
                style: const TextStyle(color: Color(0xFF7F1D1D)),
              ),
            ),
            TextButton(
              onPressed: () => setState(() {}),
              child: const Text('Retry'),
            ),
          ],
        ),
      );

  Future<void> _togglePublished(ReferenceResourceModel r) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ReferenceResourcesService.instance
          .setPublished(r.id, !r.isPublished);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(r.isPublished
              ? 'Unpublished: ${r.title}'
              : 'Published: ${r.title}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AdminDialogs.error(context, 'Update failed: $e');
    }
  }

  Future<void> _confirmAndDelete(
      BuildContext context, ReferenceResourceModel r) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Delete resource?'),
        content: Text(
          '“${r.title}” will be removed from the Reference Resources page. '
          'The file itself stays in Supabase Storage and can be cleaned up '
          'separately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ReferenceResourcesService.instance.deleteResource(r.id);
      messenger.showSnackBar(SnackBar(content: Text('Deleted: ${r.title}')));
    } catch (e) {
      if (!mounted) return;
      AdminDialogs.error(context, 'Delete failed: $e');
    }
  }

  /// Opens the editor sheet pre-filled with [seed] and saves the
  /// resulting model via [ReferenceResourcesService.saveResource] —
  /// the rule for `match /reference_resources/{resourceId}` permits
  /// admins to create / update / delete directly, so no privileged
  /// backend is required. Returns silently if the admin cancels.
  Future<void> _openEditor(
      BuildContext context, ReferenceResourceModel seed) async {
    final created = await showModalBottomSheet<ReferenceResourceModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ResourceEditorSheet(
        initial: seed,
        isEdit: seed.downloadCount > 0 || seed.publishedAt != null,
      ),
    );
    if (created == null) return;
    try {
      await ReferenceResourcesService.instance.saveResource(created);
      if (!mounted) return;
      AdminDialogs.success(context, 'Resource saved');
    } catch (e) {
      if (!mounted) return;
      AdminDialogs.error(context, 'Save failed: $e');
    }
  }

  /// Picks a file from the device, uploads it to Supabase Storage, and
  /// opens the editor sheet pre-filled with the resulting public URL.
  /// If the user cancels the file picker, nothing changes.
  Future<void> _uploadAndOpenEditor() async {
    if (_uploading) return;
    setState(() => _uploading = true);
    try {
      final picked = await ReferenceResourceFileService.instance.pickFile();
      if (picked == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Upload cancelled.')),
        );
        return;
      }
      // Use a temporary id for the storage path; Supabase mints the
      // canonical id on insert via the `default gen_random_uuid()` clause.
      final placeholderId = _newPlaceholderId();
      final uploaded = await ReferenceResourceFileService.instance.uploadPicked(
        picked: picked,
        resourceId: placeholderId,
      );
      if (!mounted) return;
      final seeded = ReferenceResourceModel(
        // The temporary value is only a Storage folder name. Do not pass it
        // to Postgres: reference_resources.id is a UUID and Supabase must
        // generate the real id when this new resource is saved.
        id: '',
        title: _titleFromFileName(picked.name),
        description: 'Uploaded from admin.',
        category: ReferenceResourceCategory.sample,
        fileUrl: uploaded.publicUrl,
        fileType: _extensionFromFileName(picked.name),
        thumbnailUrl: null,
        authorName: null,
        tags: const <String>[],
        isPublished: true,
        downloadCount: 0,
        publishedAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await _openEditor(context, seeded);
    } catch (e) {
      if (!mounted) return;
      AdminDialogs.error(context, 'Upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// Strips the extension and replaces separators with spaces so the
  /// filename becomes a presentable default title (e.g. `mit-sop.pdf`
  /// → `Mit sop`). The admin can edit it before saving.
  String _titleFromFileName(String fileName) {
    final noExt = fileName.replaceAll(RegExp(r'\.[^.]+$'), '');
    final withSpaces = noExt.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
    if (withSpaces.isEmpty) return fileName;
    return withSpaces
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
        .join(' ');
  }

  String _extensionFromFileName(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) return 'pdf';
    return fileName.substring(dot + 1).toLowerCase();
  }
}

/// Bottom-sheet editor for creating or editing a reference resource.
class _ResourceEditorSheet extends StatefulWidget {
  const _ResourceEditorSheet({required this.initial, required this.isEdit});

  final ReferenceResourceModel initial;

  /// Whether the editor is opening an existing resource (Edit) vs a
  /// freshly-uploaded one (New). Drives the header copy.
  final bool isEdit;

  @override
  State<_ResourceEditorSheet> createState() => _ResourceEditorSheetState();
}

class _ResourceEditorSheetState extends State<_ResourceEditorSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _urlCtrl;
  late final TextEditingController _fileTypeCtrl;
  late final TextEditingController _thumbnailCtrl;
  late final TextEditingController _authorCtrl;
  late final TextEditingController _tagsCtrl;
  late ReferenceResourceCategory _category;
  late bool _isPublished;

  @override
  void initState() {
    super.initState();
    final r = widget.initial;
    _titleCtrl = TextEditingController(text: r.title);
    _descCtrl = TextEditingController(text: r.description);
    _urlCtrl = TextEditingController(text: r.fileUrl);
    _fileTypeCtrl = TextEditingController(text: r.fileType);
    _thumbnailCtrl = TextEditingController(text: r.thumbnailUrl ?? '');
    _authorCtrl = TextEditingController(text: r.authorName ?? '');
    _tagsCtrl = TextEditingController(text: r.tags.join(', '));
    _category = r.category;
    _isPublished = r.isPublished;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _urlCtrl.dispose();
    _fileTypeCtrl.dispose();
    _thumbnailCtrl.dispose();
    _authorCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(
              20, 16, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5E7EB),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  widget.isEdit
                      ? 'Edit reference resource'
                      : 'New reference resource',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: AdminPalette.heading,
                  ),
                ),
                const SizedBox(height: 12),
                _field(_titleCtrl, 'Title'),
                const SizedBox(height: 10),
                _field(_descCtrl, 'Description', maxLines: 3),
                const SizedBox(height: 10),
                _field(_urlCtrl, 'File URL (Firebase Storage / any URL)'),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                        child:
                            _field(_fileTypeCtrl, 'File type (pdf, docx, …)')),
                    const SizedBox(width: 10),
                    Expanded(child: _field(_thumbnailCtrl, 'Thumbnail URL')),
                  ],
                ),
                const SizedBox(height: 10),
                _field(_authorCtrl, 'Author / publisher'),
                const SizedBox(height: 10),
                _field(
                    _tagsCtrl, 'Tags (comma separated, e.g. cv, sop, masters)'),
                const SizedBox(height: 12),
                DropdownButtonFormField<ReferenceResourceCategory>(
                  initialValue: _category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    for (final cat in ReferenceResourceCategory.values)
                      DropdownMenuItem(value: cat, child: Text(cat.label)),
                  ],
                  onChanged: (v) => setState(() => _category = v ?? _category),
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  value: _isPublished,
                  onChanged: (v) => setState(() => _isPublished = v),
                  title: const Text('Published'),
                  subtitle: const Text(
                      'When off, the resource is hidden from students.'),
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: _save,
                        style: FilledButton.styleFrom(
                          backgroundColor: AdminPalette.primary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

  Widget _field(TextEditingController ctrl, String label, {int maxLines = 1}) =>
      TextField(
        controller: ctrl,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label),
      );

  void _save() {
    final tags = _tagsCtrl.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final initial = widget.initial;
    final model = ReferenceResourceModel(
      id: initial.id,
      title: _titleCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      category: _category,
      fileUrl: _urlCtrl.text.trim(),
      fileType: _fileTypeCtrl.text.trim().isEmpty
          ? 'pdf'
          : _fileTypeCtrl.text.trim().toLowerCase(),
      thumbnailUrl: _thumbnailCtrl.text.trim().isEmpty
          ? null
          : _thumbnailCtrl.text.trim(),
      authorName:
          _authorCtrl.text.trim().isEmpty ? null : _authorCtrl.text.trim(),
      tags: tags,
      isPublished: _isPublished,
      downloadCount: initial.downloadCount,
      publishedAt: initial.publishedAt,
      updatedAt: initial.updatedAt,
    );
    if (model.title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Title is required.')),
      );
      return;
    }
    if (model.fileUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('File URL is required.')),
      );
      return;
    }
    Navigator.of(context).pop(model);
  }
}

/// One row inside the admin Library list. Shows title + category + draft
/// badge, plus Edit / Publish toggle / Delete actions.
class _LibraryRow extends StatelessWidget {
  const _LibraryRow({
    required this.resource,
    required this.onEdit,
    required this.onTogglePublished,
    required this.onDelete,
  });

  final ReferenceResourceModel resource;
  final VoidCallback onEdit;
  final VoidCallback onTogglePublished;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    resource.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AdminPalette.heading,
                    ),
                  ),
                ),
                _badge(
                  resource.isPublished ? 'Published' : 'Draft',
                  resource.isPublished
                      ? const Color(0xFF065F46)
                      : const Color(0xFF92400E),
                  resource.isPublished
                      ? const Color(0xFFD1FAE5)
                      : const Color(0xFFFEF3C7),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${resource.category.label} · ${resource.fileType.toUpperCase()} '
              '· ${resource.downloadCount} downloads',
              style: const TextStyle(
                fontSize: 12,
                color: AdminPalette.body,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: onTogglePublished,
                  icon: Icon(
                    resource.isPublished
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 16,
                  ),
                  label: Text(resource.isPublished ? 'Unpublish' : 'Publish'),
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('Delete'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFB91C1C),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

  Widget _badge(String text, Color fg, Color bg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: fg,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}
