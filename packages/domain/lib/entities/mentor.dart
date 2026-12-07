import 'package:meta/meta.dart';

/// Canonical faculty departments for Reference Point contacts.
enum MentorDepartment {
  all('All'),
  computerScience('Computer Science'),
  electricalEngineering('Electrical Engineering'),
  business('Business'),
  mechanical('Mechanical'),
  civil('Civil'),
  others('Others');

  const MentorDepartment(this.label);

  final String label;

  static MentorDepartment fromString(String? raw) {
    if (raw == null) return MentorDepartment.others;
    final normalized = raw.trim().toLowerCase();
    return MentorDepartment.values.firstWhere(
      (d) => d != MentorDepartment.all && d.label.toLowerCase() == normalized,
      orElse: () => MentorDepartment.others,
    );
  }
}

/// Faculty reference contact entry.
@immutable
class Mentor {
  const Mentor({
    required this.id,
    required this.name,
    required this.designation,
    required this.department,
    required this.university,
    required this.researchInterests,
    required this.bio,
    required this.email,
    this.photoUrl,
    this.phone,
    this.officeRoom,
    this.availableDays = const <String>[],
    this.availableTime,
  });

  final String id;
  final String name;
  final String designation;
  final MentorDepartment department;
  final String university;
  final List<String> researchInterests;
  final String bio;
  final String email;
  final String? photoUrl;
  final String? phone;
  final String? officeRoom;
  final List<String> availableDays;
  final String? availableTime;
}

@immutable
class MentorTestimonial {
  const MentorTestimonial({
    required this.authorName,
    required this.comment,
    this.rating = 5,
    this.dateLabel = '',
  });

  final String authorName;
  final String comment;
  final double rating;
  final String dateLabel;
}

@immutable
class MentorProfile {
  const MentorProfile({
    required this.id,
    required this.name,
    this.profilePhoto,
    this.designation = '',
    this.university = '',
    this.country = '',
    this.education = const <String>[],
    this.expertise = const <String>[],
    this.yearsExperience = 0,
    this.languages = const <String>[],
    this.bio = '',
    this.whatsapp = '',
    this.email = '',
    this.hourlyPrice = 0,
    this.packagePrice = 0,
    this.currency = 'USD',
    this.rating = 0,
    this.totalReviews = 0,
    this.successRate = 0,
    this.studentsHelped = 0,
    this.responseTime = '',
    this.availability = '',
    this.featured = false,
    this.verified = false,
    this.premiumOnly = false,
    this.testimonials = const <MentorTestimonial>[],
    this.disabled = false,
  });

  final String id;
  final String name;
  final String? profilePhoto;
  final String designation;
  final String university;
  final String country;
  final List<String> education;
  final List<String> expertise;
  final int yearsExperience;
  final List<String> languages;
  final String bio;
  final String whatsapp;
  final String email;
  final double hourlyPrice;
  final double packagePrice;
  final String currency;
  final double rating;
  final int totalReviews;
  final int successRate;
  final int studentsHelped;
  final String responseTime;
  final String availability;
  final bool featured;
  final bool verified;
  final bool premiumOnly;
  final List<MentorTestimonial> testimonials;
  final bool disabled;
}

@immutable
class MentorPackage {
  const MentorPackage({
    required this.id,
    required this.mentorId,
    required this.name,
    required this.description,
    required this.price,
    required this.durationMinutes,
    this.currency = 'USD',
    this.highlight = false,
  });

  final String id;
  final String mentorId;
  final String name;
  final String description;
  final double price;
  final int durationMinutes;
  final String currency;
  final bool highlight;

  String get durationLabel {
    if (durationMinutes <= 0) return 'Self-paced';
    if (durationMinutes < 60) return '$durationMinutes min';
    final hours = durationMinutes ~/ 60;
    final rem = durationMinutes % 60;
    if (rem == 0) return '$hours hr';
    return '$hours hr $rem min';
  }
}

enum MentorBookingStatus {
  pendingPayment('pending_payment', 'Awaiting payment'),
  confirmed('confirmed', 'Confirmed'),
  completed('completed', 'Completed'),
  cancelled('cancelled', 'Cancelled'),
  refunded('refunded', 'Refunded');

  const MentorBookingStatus(this.value, this.label);

  final String value;
  final String label;

  static MentorBookingStatus fromString(String? raw) {
    for (final v in MentorBookingStatus.values) {
      if (v.value == raw) return v;
    }
    return MentorBookingStatus.pendingPayment;
  }
}

@immutable
class MentorBooking {
  const MentorBooking({
    required this.id,
    required this.mentorId,
    required this.userId,
    required this.packageId,
    required this.packageName,
    required this.price,
    required this.currency,
    required this.status,
    required this.createdAt,
    this.scheduledFor,
    this.notes = '',
    this.mentorName = '',
    this.userName = '',
    this.durationMinutes = 0,
    this.commissionRate = 0.15,
    this.platformFee = 0,
    this.mentorPayout = 0,
  });

  final String id;
  final String mentorId;
  final String userId;
  final String packageId;
  final String packageName;
  final double price;
  final String currency;
  final MentorBookingStatus status;
  final DateTime createdAt;
  final DateTime? scheduledFor;
  final String notes;
  final String mentorName;
  final String userName;
  final int durationMinutes;
  final double commissionRate;
  final double platformFee;
  final double mentorPayout;
}

@immutable
class MentorReview {
  const MentorReview({
    required this.id,
    required this.mentorId,
    required this.userId,
    required this.userName,
    required this.rating,
    required this.review,
    required this.date,
    this.bookingId = '',
    this.country = '',
  });

  final String id;
  final String mentorId;
  final String userId;
  final String userName;
  final double rating;
  final String review;
  final DateTime date;
  final String bookingId;
  final String country;
}
