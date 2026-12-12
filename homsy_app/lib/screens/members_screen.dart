import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/member.dart';
import '../services/storage_service.dart';
import '../services/cloud_sync_service.dart';
import '../theme/app_theme.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/member_avatar.dart';
import '../widgets/universal_image.dart';

class MembersScreen extends StatefulWidget {
  final StorageService storage;

  const MembersScreen({super.key, required this.storage});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  late List<Member> _members;
  Member? _currentMember;

  final List<int> _availableColors = [
    0xFF9333EA, // Electric Purple
    0xFF22C55E, // Emerald
    0xFF3B82F6, // Royal Blue
    0xFFF59E0B, // Amber
    0xFF06B6D4, // Cyan
    0xFFEC4899, // Pink
    0xFFF43F5E, // Rose
    0xFF6366F1, // Indigo
    0xFF10B981, // Mint
    0xFF8B5CF6, // Purple
    0xFF14B8A6, // Teal
    0xFFE11D48, // Crimson
  ];

  @override
  void initState() {
    super.initState();
    _load();
    widget.storage.addListener(_load);
  }

  @override
  void dispose() {
    widget.storage.removeListener(_load);
    super.dispose();
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _members = widget.storage.getMembers();
      _currentMember = widget.storage.getLoggedInMember();
    });
  }

  bool get _isAdmin => _currentMember?.isAdmin ?? false;

  Future<void> _makePhoneCall(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$clean');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Cannot launch phone call to $phone')),
        );
      }
    }
  }

  Future<void> _openWhatsApp(String phone, String name) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final message = Uri.encodeComponent('Hi $name, greeting from MAXWIN 104 Accommodation!');
    final uri = Uri.parse('whatsapp://send?phone=$clean&text=$message');
    final fallbackUri = Uri.parse('https://wa.me/$clean?text=$message');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else if (await canLaunchUrl(fallbackUri)) {
        await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
      } else {
        throw 'Cannot launch';
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open WhatsApp for $clean')),
        );
      }
    }
  }

  Future<void> _openCropDialog(String imagePath, ValueChanged<String> onCropped) async {
    final cropKey = GlobalKey();
    final isDark = AppTheme.isDark(context);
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
                  Text(
                    'Crop & Frame Avatar',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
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

  Future<void> _showPhotoOptionsDialog(StateSetter setModalState, String? currentPath, Function(String?) onUpdated) async {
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
                  final photo = await picker.pickImage(source: ImageSource.camera, maxWidth: 800, maxHeight: 800, imageQuality: 85);
                  if (photo != null) {
                    Navigator.pop(bCtx);
                    try {
                      final bytes = await photo.readAsBytes();
                      final b64 = 'data:image/png;base64,${base64Encode(bytes)}';
                      await _openCropDialog(b64, (cropped) {
                        setModalState(() => onUpdated(cropped));
                      });
                    } catch (_) {
                      setModalState(() => onUpdated(photo.path));
                    }
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: AppTheme.brightBlue),
                title: const Text('Choose from Gallery'),
                onTap: () async {
                  final photo = await picker.pickImage(source: ImageSource.gallery, maxWidth: 800, maxHeight: 800, imageQuality: 85);
                  if (photo != null) {
                    Navigator.pop(bCtx);
                    try {
                      final bytes = await photo.readAsBytes();
                      final b64 = 'data:image/png;base64,${base64Encode(bytes)}';
                      await _openCropDialog(b64, (cropped) {
                        setModalState(() => onUpdated(cropped));
                      });
                    } catch (_) {
                      setModalState(() => onUpdated(photo.path));
                    }
                  }
                },
              ),
              if (currentPath != null && currentPath.isNotEmpty) ...[
                ListTile(
                  leading: const Icon(Icons.crop_rounded, color: AppTheme.brightOrange),
                  title: const Text('Crop & Adjust Avatar Framing'),
                  subtitle: const Text('Zoom and center face in circular frame', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                  onTap: () async {
                    Navigator.pop(bCtx);
                    await _openCropDialog(currentPath, (cropped) {
                      setModalState(() => onUpdated(cropped));
                    });
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_forever_rounded, color: AppTheme.brightRed),
                  title: const Text('Delete Photo (Reset to Initials)', style: TextStyle(color: AppTheme.brightRed, fontWeight: FontWeight.bold)),
                  onTap: () {
                    Navigator.pop(bCtx);
                    setModalState(() => onUpdated(null));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('🗑️ Photo removed. Initials restored.')),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showQuickPhotoOptions(Member m) async {
    if (!_isAdmin && _currentMember?.id != m.id) return;
    await _showPhotoOptionsDialog(
      setState,
      m.photoPath,
      (newPath) async {
        final updated = newPath == null ? m.copyWith(clearPhoto: true) : m.copyWith(photoPath: newPath);
        final list = _members.map((item) => item.id == m.id ? updated : item).toList();
        await widget.storage.saveMembers(list);
        CloudSyncService().syncNow(widget.storage, pushFirst: true);
        _load();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(newPath == null ? 'Profile photo removed for ${m.name}' : 'Profile photo updated for ${m.name}!'),
              backgroundColor: AppTheme.brightGreen,
            ),
          );
        }
      },
    );
  }

  void _openMemberDialog([Member? existing]) {
    if (!_isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can add or edit accommodation members!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final nameController = TextEditingController(text: existing?.name ?? '');
    final pinController = TextEditingController(text: existing?.pin ?? '1234');
    final phoneController = TextEditingController(text: existing?.phoneNumber ?? existing?.aaniMobile ?? '');
    final ibanController = TextEditingController(text: existing?.iban ?? '');
    final aaniController = TextEditingController(text: existing?.aaniMobile ?? '');
    final double initialBal = existing?.outstandingBalance ?? 0.0;
    bool isPositiveDebt = initialBal >= 0;
    final balanceController = TextEditingController(
      text: initialBal != 0.0 ? initialBal.abs().toStringAsFixed(2) : '',
    );
    String chosenRole = existing?.role ?? 'Member';
    String chosenOffDay = existing?.offDay ?? 'Friday';
    int chosenBathroom = existing?.bathroomGroup ?? 1;
    int chosenRoom = existing?.roomNumber ?? 1;
    int chosenColor = existing?.colorValue ?? _availableColors[_members.length % _availableColors.length];
    String? chosenPhotoPath = existing?.photoPath;
    bool chosenVacation = existing?.isOnVacation ?? false;

    final isDark = AppTheme.isDark(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              bottom: true,
              minimum: const EdgeInsets.only(bottom: 24),
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 24,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                ),
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            existing == null ? 'Add Staff Member' : 'Edit Member Profile',
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                            ),
                          ),
                          IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Avatar photo picker
                      Center(
                        child: Stack(
                          children: [
                            ClipOval(
                              child: Container(
                                width: 72,
                                height: 72,
                                color: Color(chosenColor),
                                child: (chosenPhotoPath != null && chosenPhotoPath!.isNotEmpty)
                                    ? UniversalImage(
                                        imagePath: chosenPhotoPath,
                                        width: 72,
                                        height: 72,
                                        fit: BoxFit.cover,
                                        placeholder: Center(
                                          child: Text(
                                            nameController.text.isNotEmpty ? nameController.text[0].toUpperCase() : '?',
                                            style: const TextStyle(fontSize: 28, color: Colors.white, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      )
                                    : Center(
                                        child: Text(
                                          nameController.text.isNotEmpty ? nameController.text[0].toUpperCase() : '?',
                                          style: const TextStyle(fontSize: 28, color: Colors.white, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                              ),
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: InkWell(
                                onTap: () => _showPhotoOptionsDialog(setModalState, chosenPhotoPath, (path) => chosenPhotoPath = path),
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: const BoxDecoration(
                                    color: AppTheme.brightCyan,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.camera_alt_rounded, size: 16, color: Colors.black),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Name
                      TextField(
                        controller: nameController,
                        style: TextStyle(fontFamily: 'Inter', color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                        decoration: InputDecoration(
                          labelText: 'Flatmate Name',
                          hintText: 'e.g. Mohammed, Rahul, David',
                          filled: true,
                          fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        ),
                        onChanged: (_) => setModalState(() {}),
                      ),
                      const SizedBox(height: 12),

                      // WhatsApp / Calling Phone Number (Requirement 7)
                      TextField(
                        controller: phoneController,
                        keyboardType: TextInputType.phone,
                        style: TextStyle(fontFamily: 'Inter', color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                        decoration: InputDecoration(
                          labelText: 'WhatsApp / Contact Mobile Number',
                          hintText: '+971 50 123 4567',
                          prefixIcon: const Icon(Icons.phone_outlined, size: 18, color: AppTheme.brightCyan),
                          filled: true,
                          fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 4-Digit PIN
                      TextField(
                        controller: pinController,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        style: TextStyle(fontFamily: 'Inter', color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                        decoration: InputDecoration(
                          labelText: '4-Digit Login PIN',
                          hintText: '1234',
                          filled: true,
                          fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Role Selection: Member, Admin, or Viewer (Viewer = excluded from chores & finances)
                      const Text(
                        'Member Role:',
                        style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (final roleOpt in ['Member', 'Admin', 'Viewer']) ...[
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(right: roleOpt == 'Viewer' ? 0 : 8),
                                child: ChoiceChip(
                                  selected: chosenRole == roleOpt,
                                  label: SizedBox(
                                    width: double.infinity,
                                    child: Text(roleOpt, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
                                  ),
                                  selectedColor: roleOpt == 'Viewer'
                                      ? AppTheme.electricPurple
                                      : (roleOpt == 'Admin' ? AppTheme.emeraldGreen : AppTheme.brightCyan),
                                  backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                  labelStyle: TextStyle(
                                    color: chosenRole == roleOpt
                                        ? (roleOpt == 'Member' ? Colors.black : Colors.white)
                                        : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                    fontWeight: FontWeight.bold,
                                  ),
                                  onSelected: (val) {
                                    if (val) setModalState(() => chosenRole = roleOpt);
                                  },
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (chosenRole == 'Viewer') ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.electricPurple.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.electricPurple.withOpacity(0.4)),
                          ),
                          child: const Text(
                            'Viewer Account: Can log in with their PIN to view everything, but is completely excluded from budget allowance, expense splits, settlements & chore duties.',
                            style: TextStyle(fontSize: 11, color: AppTheme.electricPurple, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),

                      if (chosenRole != 'Viewer') ...[
                      // Shop Off-Day Prompt (Friday or Sunday)
                      const Text(
                        'Shop Weekly Day Off (Bathroom cleaning day):',
                        style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          ChoiceChip(
                            selected: chosenOffDay == 'Friday',
                            label: const Text('Friday Off'),
                            selectedColor: AppTheme.brightCyan,
                            backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                            labelStyle: TextStyle(
                              color: chosenOffDay == 'Friday' ? Colors.black : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (val) {
                              if (val) setModalState(() => chosenOffDay = 'Friday');
                            },
                          ),
                          const SizedBox(width: 10),
                          ChoiceChip(
                            selected: chosenOffDay == 'Sunday',
                            label: const Text('Sunday Off'),
                            selectedColor: AppTheme.brightCyan,
                            backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                            labelStyle: TextStyle(
                              color: chosenOffDay == 'Sunday' ? Colors.black : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (val) {
                              if (val) setModalState(() => chosenOffDay = 'Sunday');
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Bathroom assignment (Bathroom 1 vs Bathroom 2)
                      const Text(
                        'Assigned Bathroom (6 members per bathroom):',
                        style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          ChoiceChip(
                            selected: chosenBathroom == 1,
                            label: const Text('Bathroom 1'),
                            selectedColor: AppTheme.royalBlue,
                            backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                            labelStyle: TextStyle(
                              color: chosenBathroom == 1 ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (val) {
                              if (val) setModalState(() => chosenBathroom = 1);
                            },
                          ),
                          const SizedBox(width: 10),
                          ChoiceChip(
                            selected: chosenBathroom == 2,
                            label: const Text('Bathroom 2'),
                            selectedColor: AppTheme.brightCyan,
                            backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                            labelStyle: TextStyle(
                              color: chosenBathroom == 2 ? Colors.black : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (val) {
                              if (val) setModalState(() => chosenBathroom = 2);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Assigned Room (3 Rooms in MAXWIN 104)
                      const Text(
                        'Assigned Room (3 Rooms in MAXWIN 104):',
                        style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [1, 2, 3].map((r) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              selected: chosenRoom == r,
                              label: Text('Room $r'),
                              selectedColor: r == 1
                                  ? AppTheme.royalBlue
                                  : (r == 2 ? AppTheme.brightCyan : AppTheme.electricPurple),
                              backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                              labelStyle: TextStyle(
                                color: chosenRoom == r ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                fontWeight: FontWeight.w600,
                              ),
                              onSelected: (val) {
                                if (val) setModalState(() => chosenRoom = r);
                              },
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),

                      // Vacation Mode Switch in Edit Dialog
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.beach_access_rounded, size: 18, color: AppTheme.brightOrange),
                              SizedBox(width: 8),
                              Text('Vacation Mode (Skip Duties):', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 13)),
                            ],
                          ),
                          Switch(
                            value: chosenVacation,
                            activeColor: AppTheme.brightOrange,
                            onChanged: (val) {
                              setModalState(() => chosenVacation = val);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ],

                      // Color picker
                      const Text('Avatar Color:', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 13)),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: _availableColors.map((c) {
                            final isSel = chosenColor == c;
                            return GestureDetector(
                              onTap: () => setModalState(() => chosenColor = c),
                              child: Container(
                                margin: const EdgeInsets.only(right: 8),
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: Color(c),
                                  shape: BoxShape.circle,
                                  border: isSel ? Border.all(color: Colors.white, width: 3) : null,
                                ),
                                child: isSel ? const Icon(Icons.check, size: 18, color: Colors.white) : null,
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Bank & AANI Repayment Details
                      const Text('Bank & AANI Repayment Details:', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, fontSize: 13)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: ibanController,
                        style: TextStyle(fontFamily: 'Inter', color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                        decoration: InputDecoration(
                          labelText: 'UAE IBAN (Bank Transfer)',
                          hintText: 'AE070331234567890123456',
                          filled: true,
                          fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: aaniController,
                        style: TextStyle(fontFamily: 'Inter', color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                        decoration: InputDecoration(
                          labelText: 'AANI Registered Mobile',
                          hintText: '+971 50 123 4567',
                          filled: true,
                          fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Opening / Initial Outstanding Balance (+ / - AED) for pre-December transition
                      const Text(
                        'Initial Outstanding Balance (+ / - AED):',
                        style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'For balances before starting the app in December. Select (+) if member owes money to flat, or (-) if member has advance credit.',
                        style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate, height: 1.3),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          ChoiceChip(
                            selected: isPositiveDebt,
                            label: const Text('+ Owes Flat (Debt)'),
                            selectedColor: AppTheme.brightRed.withOpacity(0.2),
                            backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                            labelStyle: TextStyle(
                              color: isPositiveDebt ? AppTheme.brightRed : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                            onSelected: (val) {
                              if (val) setModalState(() => isPositiveDebt = true);
                            },
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            selected: !isPositiveDebt,
                            label: const Text('- Advance Credit (Flat Owes)'),
                            selectedColor: AppTheme.emeraldGreen.withOpacity(0.2),
                            backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                            labelStyle: TextStyle(
                              color: !isPositiveDebt ? AppTheme.emeraldGreen : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                            onSelected: (val) {
                              if (val) setModalState(() => isPositiveDebt = false);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: balanceController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                        style: TextStyle(fontFamily: 'Inter', color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                        decoration: InputDecoration(
                          labelText: isPositiveDebt ? 'Outstanding Debt Amount (AED)' : 'Advance Credit Amount (AED)',
                          hintText: '0.00',
                          prefixText: isPositiveDebt ? '+ AED ' : '- AED ',
                          prefixStyle: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.bold,
                            color: isPositiveDebt ? AppTheme.brightRed : AppTheme.emeraldGreen,
                          ),
                          filled: true,
                          fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        ),
                        onChanged: (val) {
                          if (val.startsWith('-')) {
                            setModalState(() {
                              isPositiveDebt = false;
                              balanceController.text = val.replaceAll('-', '');
                              balanceController.selection = TextSelection.fromPosition(TextPosition(offset: balanceController.text.length));
                            });
                          } else if (val.startsWith('+')) {
                            setModalState(() {
                              isPositiveDebt = true;
                              balanceController.text = val.replaceAll('+', '');
                              balanceController.selection = TextSelection.fromPosition(TextPosition(offset: balanceController.text.length));
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 24),

                      // Requirement 9 (Image 7): Large Button + Bottom Spacing so it NEVER clips!
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.brightCyan,
                            foregroundColor: Colors.black,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () async {
                            final name = nameController.text.trim();
                            final pin = pinController.text.trim();
                            final phone = phoneController.text.trim();
                            if (name.isEmpty) return;

                            final rawBal = double.tryParse(balanceController.text.trim()) ?? 0.0;
                            final isViewerRole = chosenRole == 'Viewer';
                            final computedBal = isViewerRole
                                ? 0.0
                                : (rawBal == 0.0 ? 0.0 : (isPositiveDebt ? rawBal.abs() : -rawBal.abs()));

                            final member = Member(
                              id: existing?.id ?? const Uuid().v4(),
                              name: name,
                              pin: pin.length == 4 ? pin : (existing?.pin.isNotEmpty == true ? existing!.pin : '1234'),
                              role: chosenRole,
                              photoPath: chosenPhotoPath,
                              colorValue: chosenColor,
                              offDay: chosenOffDay,
                              bathroomGroup: chosenBathroom,
                              roomNumber: chosenRoom,
                              kitchenOrderIndex: existing?.kitchenOrderIndex ?? _members.length,
                              laundryOrderIndex: existing?.laundryOrderIndex ?? _members.length,
                              laundryDay: isViewerRole ? null : existing?.laundryDay,
                              bathroomOrderIndex: existing?.bathroomOrderIndex ?? _members.length,
                              roomOrderIndex: existing?.roomOrderIndex ?? _members.length,
                              iban: ibanController.text.trim().isNotEmpty ? ibanController.text.trim() : null,
                              aaniMobile: aaniController.text.trim().isNotEmpty ? aaniController.text.trim() : null,
                              phoneNumber: phone.isNotEmpty ? phone : null,
                              isOnVacation: isViewerRole ? false : chosenVacation,
                              outstandingBalance: computedBal,
                            );

                            List<Member> updated;
                            if (existing == null) {
                              updated = [..._members, member];
                            } else {
                              updated = _members.map((m) => m.id == member.id ? member : m).toList();
                            }

                            await widget.storage.saveMembers(updated);
                            CloudSyncService().syncNow(widget.storage, pushFirst: true);
                            _load();
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          child: Text(
                            existing == null ? 'Add Staff Member' : 'Save Changes',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ),
                      ),
                      const SizedBox(height: 48), // Bottom safe space preventing cut-off!
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _deleteMember(Member member) async {
    if (!_isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can remove members!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final confirmed = await AppTheme.confirmDelete(
      context,
      title: 'Remove Member',
      message: 'Are you sure you want to remove ${member.name} from the accommodation?',
    );
    if (!confirmed) return;
    await widget.storage.deleteMember(member.id);
    CloudSyncService().syncNow(widget.storage, pushFirst: true);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        titleSpacing: 8,
        backgroundColor: AppTheme.bg(context),
        title: Text(
          'Staff Members (${_members.length})',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.w600,
            fontSize: 18,
            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: SizedBox(
              width: 34,
              height: 36,
              child: IconButton(
                tooltip: 'WhatsApp Broadcast All',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                splashRadius: 18,
                icon: const Icon(Icons.campaign_rounded, color: Color(0xFF25D366), size: 21),
                onPressed: () => WhatsAppHelper.showCustomBroadcastSheet(
                  context: context,
                  members: _members,
                  senderName: _currentMember?.name,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ListenableBuilder(
              listenable: CloudSyncService(),
              builder: (context, _) {
                final isSyncing = CloudSyncService().state == CloudSyncState.syncing;
                return SizedBox(
                  width: 34,
                  height: 36,
                  child: IconButton(
                    tooltip: 'Sync Members Live',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    splashRadius: 18,
                    icon: isSyncing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: AppTheme.brightCyan),
                          )
                        : const Icon(Icons.sync_rounded, color: AppTheme.brightCyan, size: 20),
                    onPressed: () async {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('🔄 Syncing members with cloud...'), duration: Duration(milliseconds: 900)),
                      );
                      final ok = await CloudSyncService().syncNow(widget.storage);
                      _load();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(ok ? '✅ Members synchronized!' : '⚠️ Sync failed. Check network.'),
                            backgroundColor: ok ? AppTheme.brightGreen : AppTheme.brightRed,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
      // Requirement 4 (Image 5): Padding bottom: 120 so Mustafa NEVER collides with FAB!
      body: RefreshIndicator(
        onRefresh: () async {
          await CloudSyncService().syncNow(widget.storage);
          _load();
        },
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          itemCount: _members.length,
          itemBuilder: (context, index) {
          final m = _members[index];

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.surfaceColor(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Tooltip(
                      message: 'Tap to change/crop avatar',
                      child: MemberAvatar(
                        member: m,
                        size: 44,
                        onTap: () => _showQuickPhotoOptions(m),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                m.name,
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                ),
                              ),
                              if (m.isAdmin)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppTheme.emeraldGreen.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: AppTheme.emeraldGreen.withOpacity(0.35)),
                                  ),
                                  child: const Text('ADMIN', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.emeraldGreen)),
                                ),
                              if (m.isViewer)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppTheme.electricPurple.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: AppTheme.electricPurple.withOpacity(0.45)),
                                  ),
                                  child: const Text('VIEWER', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.electricPurple)),
                                ),
                              if (m.isOnVacation && !m.isViewer)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppTheme.brightOrange.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: AppTheme.brightOrange.withOpacity(0.35)),
                                  ),
                                  child: const Text('🏖️ VACATION', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.brightOrange)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            m.isViewer
                                ? 'PIN: ${m.pin} • View-Only (Excluded from chores & budget)'
                                : 'PIN: ${m.pin} • Room ${m.roomNumber} • Bathroom ${m.bathroomGroup} • Day Off: ${m.offDay}${m.isOnVacation ? " • Excluded" : ""}',
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.mutedSlate),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '📞 ${m.displayPhone}',
                            style: const TextStyle(fontSize: 11, color: AppTheme.brightCyan, fontWeight: FontWeight.w600),
                          ),
                          if (m.outstandingBalance != 0.0 &&
                              !widget.storage.isMemberOpeningHidden(m.id))
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: (m.outstandingBalance > 0 ? AppTheme.brightRed : AppTheme.emeraldGreen).withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: (m.outstandingBalance > 0 ? AppTheme.brightRed : AppTheme.emeraldGreen).withOpacity(0.35)),
                                ),
                                child: Text(
                                  m.outstandingBalance > 0
                                      ? '⚠️ Initial Balance: Owes AED ${m.outstandingBalance.toStringAsFixed(2)}'
                                      : '🎁 Initial Balance: Credit AED ${(-m.outstandingBalance).toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: m.outstandingBalance > 0 ? AppTheme.brightRed : AppTheme.emeraldGreen,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 16),
                // Action Buttons: WhatsApp, Call, Edit, Delete
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Quick Contact Actions (Available to all)
                    Row(
                      children: [
                        InkWell(
                          onTap: () => _openWhatsApp(m.displayPhone, m.name),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppTheme.brightGreen.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppTheme.brightGreen.withOpacity(0.3)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.chat_bubble_outline_rounded, size: 14, color: AppTheme.brightGreen),
                                SizedBox(width: 4),
                                Text('WhatsApp', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => _makePhoneCall(m.displayPhone),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppTheme.brightBlue.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppTheme.brightBlue.withOpacity(0.3)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.phone_rounded, size: 14, color: AppTheme.brightBlue),
                                SizedBox(width: 4),
                                Text('Call', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.brightBlue)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    // Admin Management Buttons
                    if (_isAdmin)
                      Row(
                        children: [
                          if (!m.isViewer)
                            IconButton(
                              tooltip: m.isOnVacation ? 'End Vacation' : 'Put on Vacation',
                            icon: Icon(
                              m.isOnVacation ? Icons.beach_access_rounded : Icons.beach_access_outlined,
                              color: m.isOnVacation ? AppTheme.brightOrange : AppTheme.mutedSlate,
                              size: 19,
                            ),
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final isNowVacation = !m.isOnVacation;
                              await widget.storage.setMemberVacation(m.id, isNowVacation);
                              CloudSyncService().syncNow(widget.storage, pushFirst: true);
                              _load();
                              if (mounted) {
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(isNowVacation ? '🏖️ ${m.name} is now on Vacation!' : '✅ ${m.name} returned from vacation!'),
                                    backgroundColor: isNowVacation ? AppTheme.brightOrange : AppTheme.brightGreen,
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, color: AppTheme.brightCyan, size: 19),
                            onPressed: () => _openMemberDialog(m),
                          ),
                          if (_members.length > 1)
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.neonRose, size: 19),
                              onPressed: () => _deleteMember(m),
                            ),
                        ],
                      )
                    else
                      const Row(
                        children: [
                          Icon(Icons.lock_outline_rounded, size: 14, color: AppTheme.mutedSlate),
                          SizedBox(width: 4),
                          Text('Admin Managed', style: TextStyle(fontSize: 10.5, color: AppTheme.mutedSlate)),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
    floatingActionButton: _isAdmin
          ? FloatingActionButton.extended(
              backgroundColor: AppTheme.brightCyan,
              foregroundColor: Colors.black,
              icon: const Icon(Icons.person_add_rounded),
              label: const Text('Add Member', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.bold)),
              onPressed: () => _openMemberDialog(),
            )
          : null,
    );
  }
}
