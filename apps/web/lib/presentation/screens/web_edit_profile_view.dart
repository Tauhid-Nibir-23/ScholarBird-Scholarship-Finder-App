import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

import 'web_file_picker.dart';

/// Web Edit Profile, Academic Profile, and Scholarship Preferences editor.
/// Reuses [UserRepository.watchProfile] and [UserRepository.updateProfile].
class WebEditProfileView extends StatefulWidget {
  const WebEditProfileView({
    super.key,
    this.imagePicker,
  });

  final Future<WebPickedFile?> Function()? imagePicker;

  @override
  State<WebEditProfileView> createState() => _WebEditProfileViewState();
}

class _WebEditProfileViewState extends State<WebEditProfileView> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _countryCtrl = TextEditingController();
  final _nationalityCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _genderCtrl = TextEditingController();
  final _universityCtrl = TextEditingController();
  final _cgpaCtrl = TextEditingController();
  final _gradYearCtrl = TextEditingController();
  final _backgroundCtrl = TextEditingController();
  final _preferredCountriesCtrl = TextEditingController();
  final _skillsCtrl = TextEditingController();

  String _degree = '';
  bool _hydrated = false;
  bool _saving = false;
  bool _uploadingPhoto = false;

  static const _degreeOptions = <String>[
    '',
    'Undergraduate',
    'Bachelor',
    'Masters',
    'Postgraduate',
    'PhD',
  ];

  static const _quickCountries = <String>[
    'USA',
    'UK',
    'Germany',
    'Canada',
    'Australia',
    'Japan',
    'Netherlands',
    'Singapore',
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _countryCtrl.dispose();
    _nationalityCtrl.dispose();
    _dobCtrl.dispose();
    _genderCtrl.dispose();
    _universityCtrl.dispose();
    _cgpaCtrl.dispose();
    _gradYearCtrl.dispose();
    _backgroundCtrl.dispose();
    _preferredCountriesCtrl.dispose();
    _skillsCtrl.dispose();
    super.dispose();
  }

  void _hydrateFrom(UserProfile profile) {
    if (_hydrated) return;
    _hydrated = true;
    _nameCtrl.text = profile.name;
    _phoneCtrl.text = profile.phone;
    _countryCtrl.text = profile.country;
    _nationalityCtrl.text = profile.nationality;
    _dobCtrl.text = profile.dateOfBirth;
    _genderCtrl.text = profile.gender;
    _universityCtrl.text = profile.university;
    _cgpaCtrl.text = profile.cgpa > 0 ? profile.cgpa.toStringAsFixed(2) : '';
    _gradYearCtrl.text = profile.graduationYear;
    _backgroundCtrl.text = profile.academicBackground;
    _preferredCountriesCtrl.text = profile.preferredStudyCountries.join(', ');
    _skillsCtrl.text = profile.skills.join(', ');
    _degree = _degreeOptions.contains(profile.degree) ? profile.degree : '';
  }

  List<String> _parseList(String raw) => raw
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toSet()
      .toList();

  void _toggleQuickCountry(String country) {
    final current = _parseList(_preferredCountriesCtrl.text);
    if (current.any((c) => c.toLowerCase() == country.toLowerCase())) {
      current.removeWhere((c) => c.toLowerCase() == country.toLowerCase());
    } else {
      current.add(country);
    }
    setState(() => _preferredCountriesCtrl.text = current.join(', '));
  }

  Future<void> _changePhoto(String uid) async {
    final repo = ScholarBirdScope.of(context).userRepository;
    if (repo is! ProfilePhotoRepository) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile photo upload is not available here.'),
        ),
      );
      return;
    }
    setState(() => _uploadingPhoto = true);
    try {
      final picker = widget.imagePicker ?? pickWebDocumentFile;
      final picked = await picker();
      if (picked == null) return;
      await (repo as ProfilePhotoRepository).uploadProfilePhoto(
        uid: uid,
        bytes: picked.bytes,
        contentType: picked.contentType,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile photo updated.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Photo upload failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _removePhoto(String uid) async {
    final repo = ScholarBirdScope.of(context).userRepository;
    if (repo is! ProfilePhotoRepository) return;
    setState(() => _uploadingPhoto = true);
    try {
      await (repo as ProfilePhotoRepository).removeProfilePhoto(uid);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile photo removed.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not remove photo: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _save(String uid) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final rawCgpa = _cgpaCtrl.text.trim();
    final cgpa = rawCgpa.isEmpty ? 0.0 : (double.tryParse(rawCgpa) ?? 0.0);

    setState(() => _saving = true);
    try {
      await ScholarBirdScope.of(context).userRepository.updateProfile(
        uid,
        <String, dynamic>{
          'name': _nameCtrl.text.trim(),
          'phone': _phoneCtrl.text.trim(),
          'country': _countryCtrl.text.trim(),
          'nationality': _nationalityCtrl.text.trim(),
          'dateOfBirth': _dobCtrl.text.trim(),
          'gender': _genderCtrl.text.trim(),
          'degree': _degree.trim(),
          'education': _degree.trim(),
          'university': _universityCtrl.text.trim(),
          'cgpa': cgpa,
          'graduationYear': _gradYearCtrl.text.trim(),
          'academicBackground': _backgroundCtrl.text.trim(),
          'preferredStudyCountries': _parseList(_preferredCountriesCtrl.text),
          'skills': _parseList(_skillsCtrl.text),
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile & scholarship preferences saved.'),
        ),
      );
      Navigator.of(context).maybePop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update profile: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final uid = deps.authRepository.currentUser?.uid;

    return Scaffold(
      backgroundColor: ScholarBirdColors.background,
      appBar: AppBar(title: const Text('Edit Profile & Preferences')),
      body: uid == null
          ? const ScholarBirdStateView.empty(
              icon: Icons.lock_outline,
              title: 'Sign In Required',
              message: 'Please sign in to edit your profile.',
            )
          : StreamBuilder<UserProfile?>(
              stream: deps.userRepository.watchProfile(uid),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting &&
                    !_hydrated) {
                  return const ScholarBirdStateView.loading(
                    message: 'Loading your profile…',
                  );
                }
                if (snap.hasError && !_hydrated) {
                  return const ScholarBirdStateView.error(
                    message: 'Unable to load profile details right now.',
                  );
                }
                final profile = snap.data ?? UserProfile(uid: uid);
                _hydrateFrom(profile);
                final selectedQuick = _parseList(_preferredCountriesCtrl.text)
                    .map((e) => e.toLowerCase())
                    .toSet();

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 780),
                    child: Form(
                      key: _formKey,
                      child: ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  UserProfileAvatar(
                                    uid: uid,
                                    name: profile.name.isNotEmpty
                                        ? profile.name
                                        : (deps.authRepository.currentUser
                                                ?.displayName ??
                                            ''),
                                    photoUrl: profile.photoUrl.isNotEmpty
                                        ? profile.photoUrl
                                        : (deps.authRepository.currentUser
                                                ?.photoUrl ??
                                            ''),
                                    size: 56,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          profile.name.isNotEmpty
                                              ? profile.name
                                              : 'ScholarBird Student',
                                          style: AppText.title,
                                        ),
                                        Text(
                                          profile.email.isNotEmpty
                                              ? profile.email
                                              : (deps.authRepository.currentUser
                                                      ?.email ??
                                                  ''),
                                          style: AppText.caption,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (deps.userRepository
                                      is ProfilePhotoRepository)
                                    Wrap(
                                      spacing: 6,
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: _uploadingPhoto
                                              ? null
                                              : () => _changePhoto(uid),
                                          icon: const Icon(
                                            Icons.photo_camera_outlined,
                                            size: 16,
                                          ),
                                          label: Text(
                                            _uploadingPhoto
                                                ? 'Uploading…'
                                                : 'Change Photo',
                                          ),
                                        ),
                                        if (profile.photoUrl.isNotEmpty)
                                          IconButton(
                                            tooltip: 'Remove photo',
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              color: AppColors.danger,
                                            ),
                                            onPressed: _uploadingPhoto
                                                ? null
                                                : () => _removePhoto(uid),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Personal Information',
                                      style: AppText.title),
                                  const SizedBox(height: 14),
                                  TextFormField(
                                    controller: _nameCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Full Name *',
                                    ),
                                    validator: (v) =>
                                        (v == null || v.trim().isEmpty)
                                            ? 'Enter your full name.'
                                            : null,
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: _phoneCtrl,
                                          decoration: const InputDecoration(
                                            labelText: 'Phone Number',
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: TextFormField(
                                          controller: _countryCtrl,
                                          decoration: const InputDecoration(
                                            labelText: 'Current Country',
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: _nationalityCtrl,
                                          decoration: const InputDecoration(
                                            labelText: 'Nationality',
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: TextFormField(
                                          controller: _dobCtrl,
                                          decoration: const InputDecoration(
                                            labelText:
                                                'Date of Birth (YYYY-MM-DD)',
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _genderCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Gender',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Academic Profile',
                                      style: AppText.title),
                                  const SizedBox(height: 14),
                                  DropdownButtonFormField<String>(
                                    initialValue: _degree,
                                    decoration: const InputDecoration(
                                      labelText: 'Target / Current Degree',
                                    ),
                                    items: _degreeOptions
                                        .map((d) => DropdownMenuItem(
                                              value: d,
                                              child: Text(
                                                d.isEmpty ? 'Select degree' : d,
                                              ),
                                            ))
                                        .toList(),
                                    onChanged: (v) =>
                                        setState(() => _degree = v ?? ''),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _universityCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'University / Institution',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: _cgpaCtrl,
                                          keyboardType: const TextInputType
                                              .numberWithOptions(decimal: true),
                                          decoration: const InputDecoration(
                                            labelText: 'CGPA (e.g. 3.75)',
                                          ),
                                          validator: (v) {
                                            final t = (v ?? '').trim();
                                            if (t.isEmpty) return null;
                                            final n = double.tryParse(t);
                                            if (n == null || n < 0 || n > 5.0) {
                                              return 'Enter CGPA between 0 and 5.0';
                                            }
                                            return null;
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: TextFormField(
                                          controller: _gradYearCtrl,
                                          decoration: const InputDecoration(
                                            labelText: 'Graduation Year',
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _backgroundCtrl,
                                    maxLines: 3,
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Academic Background & Research Interests',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Scholarship Preferences & Skills',
                                      style: AppText.title),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Preferred study destinations unlock AI Scholarship Recommendations.',
                                    style: AppText.caption,
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: _quickCountries
                                        .map(
                                          (c) => FilterChip(
                                            label: Text(c),
                                            selected: selectedQuick
                                                .contains(c.toLowerCase()),
                                            onSelected: (_) =>
                                                _toggleQuickCountry(c),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _preferredCountriesCtrl,
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Preferred Study Countries (comma-separated)',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _skillsCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Skills (comma-separated)',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: _saving ? null : () => _save(uid),
                            icon: _saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.save_outlined),
                            label: Text(_saving
                                ? 'Saving Profile…'
                                : 'Save Profile & Preferences'),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
