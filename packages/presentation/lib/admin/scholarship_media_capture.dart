import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

/// Image bytes and metadata captured from camera or uploaded from device for
/// scholarship flyers and university/scholarship banners.
class PickedScholarshipMedia {
  const PickedScholarshipMedia({
    required this.fileName,
    required this.bytes,
    this.mimeType = 'image/jpeg',
  });

  final String fileName;
  final Uint8List bytes;
  final String mimeType;
}

typedef ScholarshipMediaPickerCallback = Future<PickedScholarshipMedia?>
    Function(BuildContext context);

/// Optional Web camera and gallery media picker scope injected by `apps/web`
/// so admin/moderator scholarship dialogs use native browser WebRTC camera and
/// file picking without affecting mobile builds or requiring `package:web` in
/// shared packages.
class ScholarshipMediaCaptureScope extends InheritedWidget {
  const ScholarshipMediaCaptureScope({
    required this.captureFromCamera,
    required this.pickFromGallery,
    required super.child,
    super.key,
  });

  final ScholarshipMediaPickerCallback captureFromCamera;
  final ScholarshipMediaPickerCallback pickFromGallery;

  static ScholarshipMediaCaptureScope? maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ScholarshipMediaCaptureScope>();

  @override
  bool updateShouldNotify(covariant ScholarshipMediaCaptureScope oldWidget) =>
      captureFromCamera != oldWidget.captureFromCamera ||
      pickFromGallery != oldWidget.pickFromGallery;

  /// Captures an image from camera (via injected Web camera bridge when on
  /// Web, falling back to `FilePicker` on non-web platforms).
  static Future<PickedScholarshipMedia?> captureCameraOrPick(
    BuildContext context,
  ) async {
    final scope = maybeOf(context);
    if (scope != null) {
      return scope.captureFromCamera(context);
    }
    return pickImageFileFallback();
  }

  /// Picks a notice/banner image file from disk.
  static Future<PickedScholarshipMedia?> pickImageFile(
    BuildContext context,
  ) async {
    final scope = maybeOf(context);
    if (scope != null) {
      return scope.pickFromGallery(context);
    }
    return pickImageFileFallback();
  }

  /// Cross-platform `FilePicker` image selector used when no host-specific
  /// picker scope is mounted.
  static Future<PickedScholarshipMedia?> pickImageFileFallback() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) {
      return null;
    }
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      return null;
    }
    final name = file.name.trim().isEmpty ? 'scholarship_flyer.jpg' : file.name;
    final lower = name.toLowerCase();
    final mime = lower.endsWith('.png')
        ? 'image/png'
        : lower.endsWith('.webp')
            ? 'image/webp'
            : 'image/jpeg';
    return PickedScholarshipMedia(
      fileName: name,
      bytes: bytes,
      mimeType: mime,
    );
  }
}
