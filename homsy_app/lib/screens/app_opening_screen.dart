import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import '../main.dart';
import '../models/member.dart';
import '../services/storage_service.dart';
import '../services/audio_service.dart';
import '../services/cloud_sync_service.dart';
import '../theme/app_theme.dart';
import '../widgets/member_avatar.dart';
import 'main_navigation_screen.dart';

enum OpeningPhase {
  splash,
  auth,
}

class AppOpeningScreen extends StatefulWidget {
  final StorageService storage;
  final OpeningPhase initialPhase;

  const AppOpeningScreen({
    super.key,
    required this.storage,
    this.initialPhase = OpeningPhase.splash,
  });

  @override
  State<AppOpeningScreen> createState() => _AppOpeningScreenState();
}

class _AppOpeningScreenState extends State<AppOpeningScreen> with SingleTickerProviderStateMixin {
  late OpeningPhase _currentPhase;
  List<Member> _members = [];
  Member? _activeMember;
  bool _isSelectingProfile = false;
  bool _isLoadingCloud = false;

  String _enteredPin = '';
  String? _errorMessage;
  bool _isAuthenticating = false;
  Timer? _splashTimer;

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _currentPhase = widget.initialPhase;
    _members = widget.storage.getMembers();

    final loggedIn = widget.storage.getLoggedInMember();
    if (loggedIn != null) {
      _activeMember = loggedIn;
      _isSelectingProfile = false;
    } else {
      _activeMember = null;
      _isSelectingProfile = true;
    }

    widget.storage.addListener(_onStorageUpdated);

    if (_members.isEmpty) {
      _isLoadingCloud = true;
      CloudSyncService().syncNow(widget.storage).then((_) {
        if (mounted) {
          setState(() {
            _members = widget.storage.getMembers();
            _isLoadingCloud = false;
            final currentLoggedIn = widget.storage.getLoggedInMember();
            if (currentLoggedIn != null) {
              _activeMember = currentLoggedIn;
              _isSelectingProfile = false;
            } else {
              _activeMember = null;
              _isSelectingProfile = true;
            }
          });
        }
      });
    } else {
      CloudSyncService().syncNow(widget.storage);
    }

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fadeAnimation = CurvedAnimation(parent: _fadeController, curve: Curves.easeOut);
    _scaleAnimation = Tween<double>(begin: 0.82, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeOutBack),
    );

    _fadeController.forward();

    if (_currentPhase == OpeningPhase.splash) {
      // Auto-transition to auth after 1.8 seconds
      _splashTimer = Timer(const Duration(milliseconds: 1800), () {
        if (mounted) {
          _transitionToAuth();
        }
      });
    } else {
      // Direct auth mode: attempt biometric prompt after brief mount delay
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _triggerBiometricAuth();
      });
    }
  }

  void _onStorageUpdated() {
    if (!mounted) return;
    setState(() {
      _members = widget.storage.getMembers();
      if (_members.isNotEmpty && _isLoadingCloud) {
        _isLoadingCloud = false;
      }
      if (_activeMember != null) {
        final currentId = _activeMember!.id;
        final match = _members.where((m) => m.id == currentId).firstOrNull;
        if (match != null) {
          _activeMember = match;
        }
      } else {
        final loggedIn = widget.storage.getLoggedInMember();
        if (loggedIn != null) {
          _activeMember = loggedIn;
          _isSelectingProfile = false;
        }
      }
    });
  }

  @override
  void dispose() {
    widget.storage.removeListener(_onStorageUpdated);
    _splashTimer?.cancel();
    _fadeController.dispose();
    super.dispose();
  }

  void _transitionToAuth() {
    setState(() {
      _currentPhase = OpeningPhase.auth;
    });
    // Attempt biometric prompt automatically when entering auth phase
    Future.delayed(const Duration(milliseconds: 250), () {
      if (mounted) {
        _triggerBiometricAuth();
      }
    });
  }

  Future<void> _triggerBiometricAuth() async {
    if (_isAuthenticating || _activeMember == null || _isSelectingProfile) return;
    try {
      final auth = LocalAuthentication();
      final isSupported = await auth.isDeviceSupported() || await auth.canCheckBiometrics;
      if (!isSupported) return;

      setState(() => _isAuthenticating = true);
      final didAuth = await auth.authenticate(
        localizedReason: 'Touch fingerprint sensor to unlock MAXWIN 104',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );

      if (didAuth && mounted) {
        _onAuthenticationSuccess();
      }
    } catch (_) {
      // Biometrics failed/cancelled, fall back to PIN
    } finally {
      if (mounted) {
        setState(() => _isAuthenticating = false);
      }
    }
  }

  void _onDigitPress(String digit) {
    HapticFeedback.lightImpact();
    if (_enteredPin.length < 4) {
      setState(() {
        _enteredPin += digit;
        _errorMessage = null;
      });

      if (_enteredPin.length == 4) {
        _verifyPin();
      }
    }
  }

  void _onDeletePress() {
    HapticFeedback.lightImpact();
    if (_enteredPin.isNotEmpty) {
      setState(() {
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
        _errorMessage = null;
      });
    }
  }

  Future<void> _verifyPin() async {
    if (_activeMember == null) return;
    final memberPin = _activeMember!.pin.trim();

    if (memberPin.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() {
        _errorMessage = 'No PIN set for ${_activeMember!.name}. Contact Admin.';
        _enteredPin = '';
      });
      return;
    }

    final isValid = _enteredPin == memberPin;

    if (isValid) {
      _onAuthenticationSuccess();
    } else {
      HapticFeedback.heavyImpact();
      setState(() {
        _errorMessage = 'Incorrect PIN. Try again or use Fingerprint.';
        _enteredPin = '';
      });
    }
  }

  Future<void> _onAuthenticationSuccess() async {
    if (_activeMember == null) return;
    AppTheme.triggerHaptic('heavy');
    AudioService().playDoneSound();
    await widget.storage.setLoggedInMemberId(_activeMember!.id);

    if (mounted) {
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 500),
          pageBuilder: (_, __, ___) => MainNavigationScreen(
            storage: widget.storage,
            initialIndex: 0,
          ),
          transitionsBuilder: (_, animation, __, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );
    }
  }

  void _openMemberPickerModal() {
    final isDark = AppTheme.isDark(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: isDark ? const Color(0xFF0F0E17) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (bCtx) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  AppTheme.neonBadge(
                    icon: Icons.people_alt_rounded,
                    color: AppTheme.brightCyan,
                    size: 38,
                    iconSize: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Select Staff Profile',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                          ),
                        ),
                        Text(
                          '${_members.length} Accommodation Flatmates',
                          style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.mutedSlate),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                    onPressed: () => Navigator.pop(bCtx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_members.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      const SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: AppTheme.brightCyan),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Connecting & syncing flatmates from cloud...',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _members.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final m = _members[index];
                      final isSelected = _activeMember != null && m.id == _activeMember!.id;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          setState(() {
                            _activeMember = m;
                            _isSelectingProfile = false;
                            _enteredPin = '';
                            _errorMessage = null;
                          });
                          Navigator.pop(bCtx);
                        },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppTheme.brightCyan.withOpacity(0.12)
                              : (isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC)),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected
                                ? AppTheme.brightCyan
                                : (isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                            width: isSelected ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            MemberAvatar(member: m, size: 40),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        m.name,
                                        style: TextStyle(
                                          fontFamily: 'Poppins',
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13.5,
                                          color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                        ),
                                      ),
                                      if (m.isAdmin) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                          decoration: BoxDecoration(
                                            color: AppTheme.brightOrange.withOpacity(0.18),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(color: AppTheme.brightOrange, width: 0.8),
                                          ),
                                          child: const Text(
                                            'Admin',
                                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                                          ),
                                        ),
                                      ],
                                      if (m.isViewer) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                          decoration: BoxDecoration(
                                            color: AppTheme.electricPurple.withOpacity(0.18),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(color: AppTheme.electricPurple, width: 0.8),
                                          ),
                                          child: const Text(
                                            'Viewer',
                                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.electricPurple),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  Text(
                                    m.isViewer ? '${m.displayPhone} • View-Only' : '${m.displayPhone} • Bath ${m.bathroomGroup}',
                                    style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.mutedSlate),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              const Icon(Icons.check_circle_rounded, color: AppTheme.brightCyan, size: 20),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  void _toggleTheme() {
    final isDark = themeNotifier.value == ThemeMode.dark;
    final newMode = isDark ? ThemeMode.light : ThemeMode.dark;
    themeNotifier.value = newMode;
    widget.storage.saveThemeModeString(newMode == ThemeMode.dark ? 'dark' : 'light');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF070709) : AppTheme.bg(context),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          child: _currentPhase == OpeningPhase.splash
              ? _buildSplashPhase(isDark)
              : _buildAuthPhase(isDark),
        ),
      ),
    );
  }

  // =========================================================================
  // STAGE 1: Big App Icon & Name Splash Screen
  // =========================================================================
  Widget _buildSplashPhase(bool isDark) {
    return GestureDetector(
      key: const ValueKey('splash_phase'),
      behavior: HitTestBehavior.opaque,
      onTap: _transitionToAuth,
      child: Center(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(flex: 2),

                // Big App Icon with Glowing Ambient Shadow
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF14131D) : Colors.white,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: AppTheme.brightCyan.withOpacity(0.65),
                      width: 2.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.brightCyan.withOpacity(0.40),
                        blurRadius: 36,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(18),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset(
                      'assets/images/ic_logo.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.home_work_rounded,
                        size: 58,
                        color: AppTheme.brightCyan,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Big Bold App Name
                Text(
                  'MAXWIN 104',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w800,
                    fontSize: 34,
                    letterSpacing: 2.0,
                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                    shadows: [
                      Shadow(
                        color: AppTheme.brightCyan.withOpacity(0.5),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Subtitle Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.brightCyan.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.brightCyan.withOpacity(0.35)),
                  ),
                  child: const Text(
                    'AUTO PARTS STAFF ACCOMMODATION',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                      letterSpacing: 1.8,
                      color: AppTheme.brightCyan,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Flat 104 • Staff Accommodation Hub',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    color: AppTheme.mutedSlate,
                  ),
                ),

                const Spacer(flex: 3),

                // Bottom loading & security indicator
                Column(
                  children: [
                    SizedBox(
                      width: 44,
                      height: 3,
                      child: LinearProgressIndicator(
                        backgroundColor: isDark ? Colors.white12 : Colors.black12,
                        valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.brightCyan),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.fingerprint_rounded, size: 14, color: AppTheme.brightCyan),
                        SizedBox(width: 6),
                        Text(
                          'Secured with PIN & Biometric Lock',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11.5,
                            color: AppTheme.mutedSlate,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // STAGE 2: Authentication / Profile Selection / PIN Entry
  // =========================================================================
  Widget _buildAuthPhase(bool isDark) {
    if (_isLoadingCloud && _members.isEmpty) {
      return _buildCloudSyncingView(isDark);
    }
    if (_isSelectingProfile || _activeMember == null) {
      return _buildProfileSelectionView(isDark);
    }
    return _buildPinEntryView(isDark);
  }

  Widget _buildCloudSyncingView(bool isDark) {
    return Column(
      key: const ValueKey('cloud_syncing_view'),
      children: [
        _buildTopBar(isDark),
        const Spacer(flex: 2),
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFE4F2EB),
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.brightCyan.withOpacity(0.5), width: 2),
            boxShadow: [
              BoxShadow(
                color: AppTheme.brightCyan.withOpacity(0.25),
                blurRadius: 20,
              ),
            ],
          ),
          child: const Icon(Icons.cloud_sync_rounded, color: AppTheme.brightCyan, size: 40),
        ),
        const SizedBox(height: 20),
        Text(
          'Connecting to MAXWIN 104',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
          ),
        ),
        const SizedBox(height: 8),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'Syncing accommodation flatmates from Cloud Vault...',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.mutedSlate),
          ),
        ),
        const SizedBox(height: 28),
        const SizedBox(
          width: 32,
          height: 32,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            valueColor: AlwaysStoppedAnimation<Color>(AppTheme.brightCyan),
          ),
        ),
        const Spacer(flex: 3),
      ],
    );
  }

  Widget _buildProfileSelectionView(bool isDark) {
    return Column(
      key: const ValueKey('profile_select_view'),
      children: [
        _buildTopBar(isDark),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              Text(
                'Select Staff Profile',
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.bold,
                  fontSize: 22,
                  color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${_members.length} Accommodation Flatmates • Tap your name to unlock',
                style: const TextStyle(fontFamily: 'Inter', fontSize: 12.5, color: AppTheme.mutedSlate),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_members.isEmpty)
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: AppTheme.brightCyan),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Loading flatmates from cloud...',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    icon: const Icon(Icons.refresh_rounded, size: 16, color: AppTheme.brightCyan),
                    label: const Text('Retry Cloud Sync', style: TextStyle(color: AppTheme.brightCyan)),
                    onPressed: () async {
                      setState(() => _isLoadingCloud = true);
                      await CloudSyncService().syncNow(widget.storage);
                      if (mounted) {
                        setState(() {
                          _members = widget.storage.getMembers();
                          _isLoadingCloud = false;
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                itemCount: _members.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final m = _members[index];
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      setState(() {
                        _activeMember = m;
                        _isSelectingProfile = false;
                        _enteredPin = '';
                        _errorMessage = null;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1B1A22) : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(isDark ? 0.2 : 0.04),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          MemberAvatar(member: m, size: 44),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      m.name,
                                      style: TextStyle(
                                        fontFamily: 'Poppins',
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.5,
                                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                      ),
                                    ),
                                    if (m.isAdmin) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.brightOrange.withOpacity(0.18),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: AppTheme.brightOrange, width: 0.8),
                                        ),
                                        child: const Text(
                                          'Admin',
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                                        ),
                                      ),
                                    ],
                                    if (m.isViewer) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.electricPurple.withOpacity(0.18),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: AppTheme.electricPurple, width: 0.8),
                                        ),
                                        child: const Text(
                                          'Viewer',
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.electricPurple),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  m.isViewer ? '${m.displayPhone} • View-Only' : '${m.displayPhone} • Bathroom ${m.bathroomGroup}',
                                  style: const TextStyle(fontFamily: 'Inter', fontSize: 11.5, color: AppTheme.mutedSlate),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: AppTheme.brightCyan),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTopBar(bool isDark, {bool showBack = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          if (showBack) ...[
            IconButton(
              icon: Icon(Icons.arrow_back_rounded, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
              onPressed: () {
                setState(() {
                  _isSelectingProfile = true;
                  _enteredPin = '';
                  _errorMessage = null;
                });
              },
            ),
            const SizedBox(width: 4),
          ],
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFE4F2EB),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/ic_logo.png',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.home_work_rounded, color: AppTheme.brightCyan, size: 18),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'MAXWIN 104',
            style: TextStyle(
              fontFamily: 'Poppins',
              fontWeight: FontWeight.bold,
              fontSize: 15,
              letterSpacing: 0.5,
              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
            ),
          ),
          const Spacer(),
          // Theme toggle
          IconButton(
            tooltip: isDark ? 'Light Mode' : 'Dark Mode',
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              color: isDark ? AppTheme.brightOrange : AppTheme.brightViolet,
              size: 20,
            ),
            onPressed: _toggleTheme,
          ),
        ],
      ),
    );
  }

  Widget _buildPinEntryView(bool isDark) {
    final member = _activeMember!;
    return Column(
      key: const ValueKey('pin_entry_view'),
      children: [
        _buildTopBar(isDark, showBack: true),
        const Spacer(flex: 1),

        // Active Profile Card
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.brightCyan.withOpacity(0.5), width: 2),
            boxShadow: [
              BoxShadow(
                color: AppTheme.brightCyan.withOpacity(0.25),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: MemberAvatar(member: member, size: 70),
        ),
        const SizedBox(height: 12),

        // Name & Admin Badge
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              member.name,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.bold,
                fontSize: 20,
                color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
              ),
            ),
            if (member.isAdmin) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.brightOrange.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppTheme.brightOrange, width: 0.8),
                ),
                child: const Text(
                  'Admin',
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),

        // Switch Staff Member Pill
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _openMemberPickerModal,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.swap_horiz_rounded, size: 14, color: AppTheme.brightCyan),
                const SizedBox(width: 4),
                Text(
                  'Switch Staff Member',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(Icons.arrow_drop_down_rounded, size: 16, color: AppTheme.mutedSlate),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // PIN prompt instruction
        Text(
          'Enter 4-Digit Security PIN for ${member.name}',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 12,
            color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
          ),
        ),
        const SizedBox(height: 14),

        // 4-Dot PIN Indicator
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(4, (index) {
            final isFilled = index < _enteredPin.length;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 10),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isFilled ? AppTheme.brightCyan : Colors.transparent,
                border: Border.all(
                  color: isFilled ? AppTheme.brightCyan : (isDark ? Colors.white30 : Colors.black26),
                  width: 2,
                ),
                boxShadow: isFilled
                    ? [
                        BoxShadow(
                          color: AppTheme.brightCyan.withOpacity(0.5),
                          blurRadius: 10,
                          spreadRadius: 1,
                        ),
                      ]
                    : null,
              ),
            );
          }),
        ),

        // Error message if any
        if (_errorMessage != null) ...[
          const SizedBox(height: 10),
          Text(
            _errorMessage!,
            style: const TextStyle(
              fontFamily: 'Inter',
              color: AppTheme.brightRed,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ] else ...[
          const SizedBox(height: 24),
        ],

        const Spacer(flex: 1),

        // Numeric Keypad
        _buildNumericKeypad(isDark),

        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildNumericKeypad(bool isDark) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildKeypadRow(['1', '2', '3'], isDark),
        const SizedBox(height: 12),
        _buildKeypadRow(['4', '5', '6'], isDark),
        const SizedBox(height: 12),
        _buildKeypadRow(['7', '8', '9'], isDark),
        const SizedBox(height: 12),
        _buildKeypadBottomRow(isDark),
      ],
    );
  }

  Widget _buildKeypadRow(List<String> digits, bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: digits.map((d) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: _buildKeypadButton(d, isDark),
        );
      }).toList(),
    );
  }

  Widget _buildKeypadBottomRow(bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Biometric / Fingerprint Action Button
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              _triggerBiometricAuth();
            },
            borderRadius: BorderRadius.circular(35),
            child: Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF14131D) : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppTheme.brightCyan.withOpacity(0.5),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.brightCyan.withOpacity(0.18),
                    blurRadius: 10,
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.fingerprint_rounded,
                size: 32,
                color: AppTheme.brightCyan,
              ),
            ),
          ),
        ),

        // Digit 0
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: _buildKeypadButton('0', isDark),
        ),

        // Backspace Button
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: InkWell(
            onTap: _onDeletePress,
            onLongPress: () {
              HapticFeedback.mediumImpact();
              setState(() {
                _enteredPin = '';
                _errorMessage = null;
              });
            },
            borderRadius: BorderRadius.circular(35),
            child: Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF14131D) : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
                border: Border.all(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.backspace_outlined,
                size: 24,
                color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildKeypadButton(String digit, bool isDark) {
    return InkWell(
      onTap: () => _onDigitPress(digit),
      borderRadius: BorderRadius.circular(35),
      child: Container(
        width: 70,
        height: 70,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF16151F) : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(
            color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.25 : 0.05),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          digit,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
          ),
        ),
      ),
    );
  }
}
