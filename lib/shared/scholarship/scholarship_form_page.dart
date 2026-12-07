// Shared create+edit scholarship form used by both the admin panel
// (admin/add_scholarship_page.dart) and the moderator surface
// (moderator → scholarships → Edit / Add). The form is intentionally
// theme-agnostic: callers wrap it in `Theme(data: ...)` so it picks
// up the brand colors of the host (ScholarBird blue for admins,
// ModeratorPalette blue for moderators).
//
// Save semantics:
//   - create: writes a brand-new doc to `scholarships/{autoId}` and
//     returns its id via [onSaved].
//   - edit:   patches the existing doc and returns void.
//
// Permission semantics differ by role: see
// `lib/moderator/services/scholarship_moderation_service.dart` for
// the moderator-restricted update allowlist and the Cloud Function
// that elevates admin-only fields. The form writes ONLY the
// "content" fields (title / country / degree / field / deadline /
// funding / image / description / official link / minCgpa / ielts /
// research). Moderation metadata is touched separately by the
// moderator service and not via this form.

library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class ScholarshipFormPage extends StatefulWidget {
  const ScholarshipFormPage({
    super.key,
    this.scholarship,
    required this.onSaved,
  });

  /// Existing doc when editing. `null` means "create a new one".
  final DocumentSnapshot<Map<String, dynamic>>? scholarship;

  /// Called with the new doc id after a successful create.
  /// For edits the value is null.
  final ValueChanged<String?>? onSaved;

  @override
  State<ScholarshipFormPage> createState() => _ScholarshipFormPageState();
}

class _ScholarshipFormPageState extends State<ScholarshipFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _countryController = TextEditingController();
  final _degreeController = TextEditingController();
  final _fieldController = TextEditingController();
  final _deadlineController = TextEditingController();
  final _fundingController = TextEditingController();
  final _imageUrlController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _officialLinkController = TextEditingController();
  final _minimumCgpaController = TextEditingController();
  bool _ieltsRequired = false;
  bool _researchRequired = false;
  bool _isSaving = false;

  bool get _isEditing => widget.scholarship != null;

  @override
  void initState() {
    super.initState();
    final data = widget.scholarship?.data();
    if (data == null) return;
    _titleController.text = data['title']?.toString() ?? '';
    _countryController.text = data['country']?.toString() ?? '';
    _degreeController.text = data['degree']?.toString() ?? '';
    _fieldController.text = data['field']?.toString() ?? '';
    _deadlineController.text = _dateText(data['deadline']);
    _fundingController.text = data['funding']?.toString() ??
        data['fundingType']?.toString() ??
        data['amount']?.toString() ??
        '';
    _imageUrlController.text = data['image']?.toString() ?? '';
    _descriptionController.text = data['description']?.toString() ?? '';
    _officialLinkController.text =
        data['sourceUrl']?.toString() ?? data['link']?.toString() ?? '';
    _minimumCgpaController.text = data['minCgpa']?.toString() ?? '';
    _ieltsRequired = data['ieltsRequired'] == true;
    _researchRequired = data['researchRequired'] == true;
  }

  @override
  void dispose() {
    for (final c in [
      _titleController,
      _countryController,
      _degreeController,
      _fieldController,
      _deadlineController,
      _fundingController,
      _imageUrlController,
      _descriptionController,
      _officialLinkController,
      _minimumCgpaController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _selectDeadline() async {
    final selected = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (selected != null && mounted) {
      setState(() => _deadlineController.text =
          '${selected.day.toString().padLeft(2, '0')}/${selected.month.toString().padLeft(2, '0')}/${selected.year}');
    }
  }

  Map<String, dynamic> _contentData({bool includeTimestamps = false}) {
    final base = <String, dynamic>{
      'title': _titleController.text.trim(),
      'country': _countryController.text.trim(),
      'degree': _degreeController.text.trim(),
      'field': _fieldController.text.trim(),
      'deadline': _deadlineController.text.trim(),
      'funding': _fundingController.text.trim(),
      'fundingType': _fundingController.text.trim(),
      'amount': _fundingController.text.trim(),
      'image': _imageUrlController.text.trim(),
      'description': _descriptionController.text.trim(),
      'link': _officialLinkController.text.trim(),
      'sourceUrl': _officialLinkController.text.trim(),
      'minCgpa': _minimumCgpaController.text.trim(),
      'ieltsRequired': _ieltsRequired,
      'researchRequired': _researchRequired,
    };
    if (includeTimestamps) {
      base['isFeatured'] = false;
      base['isHidden'] = false;
      base['createdAt'] = FieldValue.serverTimestamp();
      base['updatedAt'] = FieldValue.serverTimestamp();
    } else {
      base['updatedAt'] = FieldValue.serverTimestamp();
    }
    return base;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSaving = true);
    try {
      String? newId;
      if (_isEditing) {
        await widget.scholarship!.reference.update(_contentData());
      } else {
        final docRef = await FirebaseFirestore.instance
            .collection('scholarships')
            .add(_contentData(includeTimestamps: true));
        newId = docRef.id;
      }
      widget.onSaved?.call(newId);
      if (mounted) Navigator.of(context).pop(newId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save scholarship: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  String _dateText(dynamic value) {
    final date = value is Timestamp
        ? value.toDate()
        : value is DateTime
            ? value
            : null;
    if (date == null) return value?.toString() ?? '';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Scholarship' : 'Add Scholarship'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isEditing
                          ? 'Update scholarship details'
                          : 'Create a new opportunity',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    const Text('Fields marked with an asterisk are required.'),
                    const SizedBox(height: 28),
                    _Section(
                      title: 'Core details',
                      children: [
                        _field(_titleController, 'Title', required: true),
                        _field(_countryController, 'Country', required: true),
                        _field(_degreeController, 'Degree', required: true),
                        _field(_fieldController, 'Field of study',
                            required: true),
                        TextFormField(
                          controller: _deadlineController,
                          readOnly: true,
                          onTap: _selectDeadline,
                          decoration: const InputDecoration(
                            labelText: 'Deadline *',
                            suffixIcon: Icon(Icons.calendar_today),
                            border: OutlineInputBorder(),
                          ),
                          validator: _required,
                        ),
                        _field(_fundingController, 'Funding', required: true),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _Section(
                      title: 'Eligibility & links',
                      children: [
                        _field(_minimumCgpaController, 'Minimum CGPA',
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true)),
                        _field(_imageUrlController, 'Image URL',
                            keyboardType: TextInputType.url),
                        _field(_officialLinkController, 'Official Link',
                            keyboardType: TextInputType.url),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _ieltsRequired,
                          onChanged: (v) =>
                              setState(() => _ieltsRequired = v),
                          title: const Text('IELTS Required'),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _researchRequired,
                          onChanged: (v) =>
                              setState(() => _researchRequired = v),
                          title: const Text('Research Required'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _Section(
                      title: 'Description',
                      children: [
                        TextFormField(
                          controller: _descriptionController,
                          minLines: 6,
                          maxLines: 10,
                          decoration: const InputDecoration(
                            labelText: 'Description *',
                            alignLabelWithHint: true,
                            border: OutlineInputBorder(),
                          ),
                          validator: _required,
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        onPressed: _isSaving ? null : _save,
                        icon: _isSaving
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2),
                              )
                            : const Icon(Icons.save),
                        label: Text(_isSaving ? 'Saving...' : 'Save scholarship'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
    TextInputType? keyboardType,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          decoration: InputDecoration(
            labelText: required ? '$label *' : label,
            border: const OutlineInputBorder(),
          ),
          validator: required ? _required : null,
        ),
      );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      );
}