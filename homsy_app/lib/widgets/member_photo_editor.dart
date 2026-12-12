import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../models/member.dart';
import '../services/cloud_sync_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import 'universal_image.dart';

/// Shared self-service and admin helpers for editing a member's avatar photo
/// (camera, gallery, circular cropper, reset) and changing their 4-digit PIN.
class MemberPhotoEditor {
  MemberPhotoEditor._();

  static Future<void> openCropDialog(
    BuildContext context,
    String imagePath,
    void Function(String) onCropped,
  ) async {
    final isDark = AppTheme.isDark(context);
    final GlobalKey cropKey = GlobalKey();
    final TransformationController transformController = TransformationController();
    double currentZoom = 1.0;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dCtx) {
        return StatefulBuilder(
          builder: (context, setCropState) {
            return AlertDialog(
              backgroundColor: AppTheme.surfaceColor(context),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: Row(
                children: [
                  const Icon(Icons.crop_rotate_rounded, color: AppTheme.brightCyan),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Crop & Frame Avatar',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Pinch or use slider to zoom. Drag to center face inside the circular frame.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: AppTheme.mutedSlate),
                    ),
                    const SizedBox(height: 16),

                    // Circular Crop Viewport
                    Center(
                      child: Container(
                        width: 220,
                        height: 220,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppTheme.brightCyan, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.brightCyan.withOpacity(0.3),
                              blurRadius: 16,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: RepaintBoundary(
                            key: cropKey,
                            child: Container(
                              width: 220,
                              height: 220,
                              color: isDark ? const Color(0xFF14131B) : Colors.black,
                              child: InteractiveViewer(
                                transformationController: transformController,
                                minScale: 0.8,
                                maxScale: 4.0,
                                boundaryMargin: const EdgeInsets.all(120),
                                onInteractionUpdate: (_) {
                                  final scale = transformController.value.getMaxScaleOnAxis();
                                  setCropState(() {
                                    currentZoom = scale.clamp(1.0, 4.0);
                                  });
                                },
                                child: UniversalImage(
                                  imagePath: imagePath,
                                  fit: BoxFit.cover,
                                  width: 220,
                                  height: 220,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Zoom Slider
                    Row(
                      children: [
                        const Icon(Icons.zoom_out_rounded, size: 18, color: AppTheme.mutedSlate),
                        Expanded(
                          child: Slider(
                            value: currentZoom.clamp(1.0, 3.5),
                            min: 1.0,
                            max: 3.5,
                            activeColor: AppTheme.brightCyan,
                            inactiveColor: isDark ? Colors.white24 : Colors.black12,
                            onChanged: (val) {
                              setCropState(() {
                                currentZoom = val;
                                final matrix = Matrix4.identity()..scale(val, val);
                                transformController.value = matrix;
                              });
                            },
                          ),
                        ),
                        const Icon(Icons.zoom_in_rounded, size: 18, color: AppTheme.brightCyan),
                      ],
                    ),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            setCropState(() {
                              currentZoom = 1.0;
                              transformController.value = Matrix4.identity();
                            });
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Reset Frame', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dCtx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.brightCyan,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () async {
                    try {
                      final boundary = cropKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
                      if (boundary != null) {
                        final image = await boundary.toImage(pixelRatio: 2.0);
                        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
                        if (byteData != null) {
                          final bytes = byteData.buffer.asUint8List();
                          final b64 = 'data:image/png;base64,${base64Encode(bytes)}';
                          onCropped(b64);
                          if (dCtx.mounted) Navigator.pop(dCtx);
                          return;
                        }
                      }
                    } catch (e) {
                      debugPrint('Crop render error: $e');
                    }
                    onCropped(imagePath);
                    if (dCtx.mounted) Navigator.pop(dCtx);
                  },
                  child: const Text('Apply Crop', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static Future<void> showPhotoOptions({
    required BuildContext context,
    required String? currentPath,
    required FutureOr<void> Function(String?) onUpdated,
  }) async {
    final isDark = AppTheme.isDark(context);
    final picker = ImagePicker();

    await showModalBottomSheet(
      context: context,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (bCtx) => SafeArea(
        minimum: const EdgeInsets.only(bottom: 24),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Profile Picture Options',
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded, color: AppTheme.brightGreen),
                title: const Text('Take Photo with Camera'),
                onTap: () async {
                  final photo = await picker.pickImage(
                    source: ImageSource.camera,
                    maxWidth: 800,
                    maxHeight: 800,
                    imageQuality: 85,
                  );
                  if (photo != null) {
                    if (bCtx.mounted) Navigator.pop(bCtx);
                    try {
                      final bytes = await photo.readAsBytes();
                      final b64 = 'data:image/png;base64,${base64Encode(bytes)}';
                      if (!context.mounted) return;
                      await openCropDialog(context, b64, (cropped) async {
                        await onUpdated(cropped);
                      });
                    } catch (_) {
                      await onUpdated(photo.path);
                    }
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: AppTheme.brightBlue),
                title: const Text('Choose from Gallery'),
                onTap: () async {
                  final photo = await picker.pickImage(
                    source: ImageSource.gallery,
                    maxWidth: 800,
                    maxHeight: 800,
                    imageQuality: 85,
                  );
                  if (photo != null) {
                    if (bCtx.mounted) Navigator.pop(bCtx);
                    try {
                      final bytes = await photo.readAsBytes();
                      final b64 = 'data:image/png;base64,${base64Encode(bytes)}';
                      if (!context.mounted) return;
                      await openCropDialog(context, b64, (cropped) async {
                        await onUpdated(cropped);
                      });
                    } catch (_) {
                      await onUpdated(photo.path);
                    }
                  }
                },
              ),
              if (currentPath != null && currentPath.isNotEmpty) ...[
                ListTile(
                  leading: const Icon(Icons.crop_rounded, color: AppTheme.brightOrange),
                  title: const Text('Crop & Adjust Avatar Framing'),
                  subtitle: const Text(
                    'Zoom and center face in circular frame',
                    style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                  ),
                  onTap: () async {
                    Navigator.pop(bCtx);
                    if (!context.mounted) return;
                    await openCropDialog(context, currentPath, (cropped) async {
                      await onUpdated(cropped);
                    });
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_forever_rounded, color: AppTheme.brightRed),
                  title: const Text(
                    'Delete Photo (Reset to Initials)',
                    style: TextStyle(color: AppTheme.brightRed, fontWeight: FontWeight.bold),
                  ),
                  onTap: () async {
                    Navigator.pop(bCtx);
                    await onUpdated(null);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the avatar picker/cropper for [target] and saves + syncs immediately.
  static Future<void> editAndSaveMemberPhoto({
    required BuildContext context,
    required StorageService storage,
    required Member target,
    VoidCallback? onSaved,
  }) async {
    await showPhotoOptions(
      context: context,
      currentPath: target.photoPath,
      onUpdated: (newPath) async {
        final members = storage.getMembers();
        final updated = newPath == null
            ? target.copyWith(clearPhoto: true)
            : target.copyWith(photoPath: newPath);
        final list = members.map((item) => item.id == target.id ? updated : item).toList();
        await storage.saveMembers(list);
        CloudSyncService().syncNow(storage, pushFirst: true);
        onSaved?.call();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                newPath == null
                    ? 'Profile photo removed for ${target.name}'
                    : 'Profile photo updated & synced for ${target.name}!',
              ),
              backgroundColor: AppTheme.brightGreen,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      },
    );
  }

  /// Allows a logged-in member (or Admin) to change their 4-digit login PIN.
  /// Persists into [StorageService.saveMembers] and triggers cloud sync so the
  /// updated PIN immediately reflects in Manage Accommodation Members.
  static Future<void> showChangePinDialog({
    required BuildContext context,
    required StorageService storage,
    required Member target,
    Member? currentMember,
    VoidCallback? onSaved,
  }) async {
    final isDark = AppTheme.isDark(context);
    final bool requireCurrentPin = !(currentMember?.isAdmin ?? false);
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? errorMsg;
    bool obscureCurrent = true;
    bool obscureNew = true;

    await showDialog(
      context: context,
      builder: (dCtx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AlertDialog(
              backgroundColor: AppTheme.surfaceColor(context),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              title: Row(
                children: [
                  const Icon(Icons.pin_rounded, color: AppTheme.brightCyan),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Change PIN (${target.name})',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Your updated 4-digit PIN will sync to Admin\'s Manage Accommodation Members list automatically.',
                      style: TextStyle(fontSize: 11.5, color: AppTheme.mutedSlate),
                    ),
                    const SizedBox(height: 14),
                    if (requireCurrentPin) ...[
                      TextField(
                        controller: currentCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        obscureText: obscureCurrent,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        style: TextStyle(color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                        decoration: InputDecoration(
                          labelText: 'Current 4-Digit PIN',
                          counterText: '',
                          prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscureCurrent ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                              size: 18,
                            ),
                            onPressed: () => setModalState(() => obscureCurrent = !obscureCurrent),
                          ),
                          filled: true,
                          fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: newCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      obscureText: obscureNew,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: TextStyle(color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                      decoration: InputDecoration(
                        labelText: 'New 4-Digit PIN',
                        counterText: '',
                        prefixIcon: const Icon(Icons.password_rounded, size: 18, color: AppTheme.brightCyan),
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscureNew ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                            size: 18,
                          ),
                          onPressed: () => setModalState(() => obscureNew = !obscureNew),
                        ),
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: confirmCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      obscureText: obscureNew,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: TextStyle(color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                      decoration: InputDecoration(
                        labelText: 'Confirm New 4-Digit PIN',
                        counterText: '',
                        prefixIcon: const Icon(Icons.check_circle_outline_rounded, size: 18, color: AppTheme.brightGreen),
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.brightRed.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.brightRed.withOpacity(0.35)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline_rounded, color: AppTheme.brightRed, size: 16),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                errorMsg!,
                                style: const TextStyle(fontSize: 11.5, color: AppTheme.brightRed, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dCtx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.brightCyan,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.save_rounded, size: 16),
                  label: const Text('Save PIN', style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () async {
                    final curPin = currentCtrl.text.trim();
                    final newPin = newCtrl.text.trim();
                    final confirmPin = confirmCtrl.text.trim();

                    if (requireCurrentPin && curPin != target.pin) {
                      setModalState(() => errorMsg = 'Current PIN does not match.');
                      return;
                    }
                    if (!RegExp(r'^\d{4}$').hasMatch(newPin)) {
                      setModalState(() => errorMsg = 'Please enter a valid 4-digit number.');
                      return;
                    }
                    if (newPin != confirmPin) {
                      setModalState(() => errorMsg = 'New PIN and confirmation do not match.');
                      return;
                    }

                    final list = storage.getMembers();
                    final updated = list
                        .map((item) => item.id == target.id ? item.copyWith(pin: newPin) : item)
                        .toList();
                    await storage.saveMembers(updated);
                    CloudSyncService().syncNow(storage, pushFirst: true);
                    onSaved?.call();
                    if (dCtx.mounted) Navigator.pop(dCtx);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('✅ PIN updated for ${target.name} & synced to cloud!'),
                          backgroundColor: AppTheme.brightGreen,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );

    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  }
}
