import 'package:flutter/material.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

Future<PickedScholarshipMedia?> captureWebScholarshipFromCamera(
  BuildContext context,
) =>
    ScholarshipMediaCaptureScope.pickImageFileFallback();

Future<PickedScholarshipMedia?> pickWebScholarshipImage(
  BuildContext context,
) =>
    ScholarshipMediaCaptureScope.pickImageFileFallback();
