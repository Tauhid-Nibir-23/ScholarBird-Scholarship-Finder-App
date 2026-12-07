import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';
import 'package:web/web.dart' as web;

Future<PickedScholarshipMedia?> pickWebScholarshipImage(
  BuildContext context, {
  bool preferCameraCapture = false,
}) {
  final completer = Completer<PickedScholarshipMedia?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.png,.jpg,.jpeg,.webp,image/*';
  if (preferCameraCapture) {
    input.setAttribute('capture', 'environment');
  }

  void complete(PickedScholarshipMedia? result) {
    if (!completer.isCompleted) {
      completer.complete(result);
    }
    input.remove();
  }

  input.onChange.listen((_) async {
    final files = input.files;
    if (files == null || files.length == 0) {
      complete(null);
      return;
    }
    final file = files.item(0);
    if (file == null) {
      complete(null);
      return;
    }
    try {
      final buffer = await file.arrayBuffer().toDart;
      final rawBytes = buffer.toDart.asUint8List();
      final rawMime = _normalizeImageMime(file.name, file.type);
      final prepared = await _normalizePickedImage(
        fileName: file.name,
        bytes: rawBytes,
        mimeType: rawMime,
      );
      complete(prepared);
    } catch (e) {
      if (!completer.isCompleted) {
        completer.completeError(e);
      }
      input.remove();
    }
  });

  input.addEventListener(
    'cancel',
    ((web.Event _) => complete(null)).toJS,
  );

  input.style.display = 'none';
  web.document.body?.append(input);
  input.click();
  return completer.future;
}

Future<PickedScholarshipMedia?> captureWebScholarshipFromCamera(
  BuildContext context,
) {
  return showDialog<PickedScholarshipMedia?>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _WebCameraCaptureDialog(),
  );
}

String _normalizeImageMime(String fileName, String rawType) {
  final lowerType = rawType.trim().toLowerCase();
  if (lowerType == 'image/png' ||
      lowerType == 'image/jpeg' ||
      lowerType == 'image/webp') {
    return lowerType;
  }
  final lowerName = fileName.trim().toLowerCase();
  if (lowerName.endsWith('.png')) {
    return 'image/png';
  }
  if (lowerName.endsWith('.webp')) {
    return 'image/webp';
  }
  return 'image/jpeg';
}

Future<PickedScholarshipMedia> _normalizePickedImage({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
}) async {
  const maxDirectBytes = 1200 * 1024;
  if (bytes.length <= maxDirectBytes) {
    return PickedScholarshipMedia(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
    );
  }

  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final objectUrl = web.URL.createObjectURL(blob);
  final img = web.HTMLImageElement();
  final loaded = Completer<void>();
  img.onLoad.listen((_) {
    if (!loaded.isCompleted) {
      loaded.complete();
    }
  });
  img.onError.listen((_) {
    if (!loaded.isCompleted) {
      loaded.completeError(StateError('Failed to decode selected image.'));
    }
  });
  img.src = objectUrl;

  try {
    await loaded.future;
    final srcW = img.naturalWidth;
    final srcH = img.naturalHeight;
    if (srcW <= 0 || srcH <= 0) {
      return PickedScholarshipMedia(
        fileName: fileName,
        bytes: bytes,
        mimeType: mimeType,
      );
    }
    const maxEdge = 1400;
    final scale = (srcW > maxEdge || srcH > maxEdge)
        ? (maxEdge / (srcW > srcH ? srcW : srcH))
        : 1.0;
    final targetW = (srcW * scale).round().clamp(1, maxEdge);
    final targetH = (srcH * scale).round().clamp(1, maxEdge);

    final canvas = web.HTMLCanvasElement()
      ..width = targetW
      ..height = targetH;
    final ctx = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
    ctx.drawImage(img, 0, 0, targetW, targetH);
    final dataUrl = canvas.toDataURL('image/jpeg', 0.86.toJS);
    final base64Part = dataUrl.split(',').last;
    final resized = base64Decode(base64Part);
    final baseName = fileName.replaceAll(RegExp(r'\.[^.]+$'), '');
    return PickedScholarshipMedia(
      fileName: '$baseName.jpg',
      bytes: resized,
      mimeType: 'image/jpeg',
    );
  } catch (_) {
    return PickedScholarshipMedia(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
    );
  } finally {
    web.URL.revokeObjectURL(objectUrl);
  }
}

class _WebCameraCaptureDialog extends StatefulWidget {
  const _WebCameraCaptureDialog();

  @override
  State<_WebCameraCaptureDialog> createState() =>
      _WebCameraCaptureDialogState();
}

class _WebCameraCaptureDialogState extends State<_WebCameraCaptureDialog> {
  web.MediaStream? _stream;
  web.HTMLVideoElement? _video;
  bool _initializing = true;
  bool _capturing = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    unawaited(_startCamera());
  }

  @override
  void dispose() {
    _stopStream();
    super.dispose();
  }

  void _stopStream() {
    final stream = _stream;
    _stream = null;
    if (stream == null) {
      return;
    }
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
  }

  Future<void> _startCamera() async {
    try {
      final mediaDevices = web.window.navigator.mediaDevices;
      web.MediaStream stream;
      try {
        stream = await mediaDevices
            .getUserMedia(
              web.MediaStreamConstraints(
                video: <String, Object>{
                  'facingMode': 'environment',
                  'width': <String, Object>{'ideal': 1280},
                  'height': <String, Object>{'ideal': 720},
                }.jsify()!,
                audio: false.toJS,
              ),
            )
            .toDart;
      } catch (_) {
        stream = await mediaDevices
            .getUserMedia(
              web.MediaStreamConstraints(
                video: true.toJS,
                audio: false.toJS,
              ),
            )
            .toDart;
      }
      if (!mounted) {
        for (final track in stream.getTracks().toDart) {
          track.stop();
        }
        return;
      }
      setState(() {
        _stream = stream;
        _initializing = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _initializing = false;
        _errorMessage =
            'Camera access is unavailable or blocked in this browser. You can upload a flyer photo directly instead.';
      });
    }
  }

  Future<void> _captureSnapshot() async {
    final video = _video;
    if (video == null || _capturing) {
      return;
    }
    final width = video.videoWidth;
    final height = video.videoHeight;
    if (width <= 0 || height <= 0) {
      setState(() {
        _errorMessage = 'Camera feed is still starting. Wait a moment and retry.';
      });
      return;
    }
    setState(() => _capturing = true);
    try {
      const maxEdge = 1400;
      final scale = (width > maxEdge || height > maxEdge)
          ? (maxEdge / (width > height ? width : height))
          : 1.0;
      final targetW = (width * scale).round().clamp(1, maxEdge);
      final targetH = (height * scale).round().clamp(1, maxEdge);

      final canvas = web.HTMLCanvasElement()
        ..width = targetW
        ..height = targetH;
      final ctx = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
      ctx.drawImage(video, 0, 0, targetW, targetH);
      final dataUrl = canvas.toDataURL('image/jpeg', 0.88.toJS);
      final bytes = base64Decode(dataUrl.split(',').last);
      _stopStream();
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(
        PickedScholarshipMedia(
          fileName:
              'camera_flyer_${DateTime.now().millisecondsSinceEpoch}.jpg',
          bytes: bytes,
          mimeType: 'image/jpeg',
        ),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _capturing = false;
        _errorMessage = 'Failed to capture camera frame: $e';
      });
    }
  }

  Future<void> _pickFileFallback() async {
    final picked = await pickWebScholarshipImage(context);
    if (picked != null && mounted) {
      _stopStream();
      Navigator.of(context).pop(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: ScholarBirdColors.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.photo_camera_rounded,
                      color: ScholarBirdColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI Scholarship Camera Scanner',
                          style: AppText.title,
                        ),
                        Text(
                          'Hold the university flyer or screen notice steady and capture.',
                          style: AppText.caption,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close camera',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                height: 340,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: ScholarBirdColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: _initializing
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(color: Colors.white),
                            SizedBox(height: 12),
                            Text(
                              'Starting camera…',
                              style: TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      )
                    : _errorMessage != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.videocam_off_rounded,
                                    color: Colors.white70,
                                    size: 42,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    _errorMessage!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                  const SizedBox(height: 14),
                                  ElevatedButton.icon(
                                    onPressed: _pickFileFallback,
                                    icon: const Icon(Icons.upload_file_rounded),
                                    label: const Text('Upload Flyer Photo Instead'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              HtmlElementView.fromTagName(
                                tagName: 'video',
                                onElementCreated: (Object element) {
                                  final v = element as web.HTMLVideoElement;
                                  v.autoplay = true;
                                  v.muted = true;
                                  v.playsInline = true;
                                  v.style.width = '100%';
                                  v.style.height = '100%';
                                  v.style.objectFit = 'cover';
                                  v.srcObject = _stream;
                                  _video = v;
                                },
                              ),
                              IgnorePointer(
                                child: Container(
                                  margin: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.6),
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickFileFallback,
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Choose File Instead'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: (_stream == null || _capturing)
                        ? null
                        : _captureSnapshot,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ScholarBirdColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(
                      _capturing ? 'Capturing…' : 'Capture & Scan with AI',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
