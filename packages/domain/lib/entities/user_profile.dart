import 'user_role.dart';

/// Pure Dart representation of a ScholarBird user profile.
class UserProfile {
  const UserProfile({
    required this.uid,
    this.name = '',
    this.email = '',
    this.phone = '',
    this.country = '',
    this.nationality = '',
    this.dateOfBirth = '',
    this.gender = '',
    this.degree = '',
    this.cgpa = 0,
    this.university = '',
    this.graduationYear = '',
    this.skills = const <String>[],
    this.preferredStudyCountries = const <String>[],
    this.academicBackground = '',
    this.role = UserRole.student,
    this.photoUrl = '',
    this.subscriptionStatus = 'free',
    this.subscriptionExpiry,
    this.freeApplicationsLeft = 3,
    this.isBanned = false,
    this.suspended = false,
  });

  final String uid;
  final String name;
  final String email;
  final String phone;
  final String country;
  final String nationality;
  final String dateOfBirth;
  final String gender;
  final String degree;
  final double cgpa;
  final String university;
  final String graduationYear;
  final List<String> skills;
  final List<String> preferredStudyCountries;
  final String academicBackground;
  final UserRole role;
  final String photoUrl;
  final String subscriptionStatus;
  final DateTime? subscriptionExpiry;
  final int freeApplicationsLeft;
  final bool isBanned;
  final bool suspended;

  bool get hasEnoughInformation =>
      degree.trim().isNotEmpty &&
      (country.trim().isNotEmpty ||
          preferredStudyCountries.isNotEmpty ||
          academicBackground.trim().isNotEmpty);

  double get completenessScore {
    var filled = 0;
    const total = 10;
    if (name.trim().isNotEmpty) filled++;
    if (email.trim().isNotEmpty) filled++;
    if (phone.trim().isNotEmpty) filled++;
    if (country.trim().isNotEmpty) filled++;
    if (nationality.trim().isNotEmpty) filled++;
    if (degree.trim().isNotEmpty) filled++;
    if (cgpa > 0) filled++;
    if (university.trim().isNotEmpty) filled++;
    if (graduationYear.trim().isNotEmpty) filled++;
    if (skills.isNotEmpty || academicBackground.trim().isNotEmpty) filled++;
    return filled / total;
  }
}
