import 'package:flutter/material.dart';
import '../models/member.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/member_avatar.dart';

class LoginScreen extends StatefulWidget {
  final StorageService storage;
  final VoidCallback onLoginSuccess;

  const LoginScreen({
    super.key,
    required this.storage,
    required this.onLoginSuccess,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late List<Member> _members;
  Member? _selectedMember;
  String _enteredPin = '';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _members = widget.storage.getMembers();
  }

  void _onDigitPress(String digit) {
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
    if (_enteredPin.isNotEmpty) {
      setState(() {
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
        _errorMessage = null;
      });
    }
  }

  Future<void> _verifyPin() async {
    if (_selectedMember == null) return;

    if (_enteredPin == _selectedMember!.pin) {
      await widget.storage.setLoggedInMemberId(_selectedMember!.id);
      widget.onLoginSuccess();
    } else {
      setState(() {
        _errorMessage = 'Incorrect 4-digit PIN. Please try again.';
        _enteredPin = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.storage.getSettings();

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: SafeArea(
        child: _selectedMember == null
            ? _buildMemberSelectionView(settings.companyName)
            : _buildPinEntryView(),
      ),
    );
  }

  Widget _buildMemberSelectionView(String companyName) {
    final isDark = AppTheme.isDark(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceColor(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Image.asset(
              'assets/images/ic_logo.png',
              width: 54,
              height: 54,
              errorBuilder: (_, __, ___) => const Icon(Icons.apartment_rounded, color: AppTheme.electricPurple, size: 40),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            companyName,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Accommodation Management • Select Your Profile',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: AppTheme.mutedSlate,
            ),
          ),
          const SizedBox(height: 24),

          // Grid of members
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 12,
              childAspectRatio: 0.85,
            ),
            itemCount: _members.length,
            itemBuilder: (context, index) {
              final m = _members[index];
              return InkWell(
                onTap: () {
                  setState(() {
                    _selectedMember = m;
                    _enteredPin = '';
                    _errorMessage = null;
                  });
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceColor(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.borderColor(context)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      MemberAvatar(member: m, size: 44),
                      const SizedBox(height: 6),
                      Text(
                        m.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                        ),
                      ),
                      Text(
                        'Bath ${m.bathroomGroup} • ${m.offDay.substring(0, 3)}',
                        style: const TextStyle(fontSize: 10, color: AppTheme.mutedSlate),
                      ),
                      if (m.isAdmin)
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: AppTheme.emeraldGreen.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppTheme.emeraldGreen.withOpacity(0.35)),
                          ),
                          child: const Text(
                            'ADMIN',
                            style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: AppTheme.emeraldGreen),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPinEntryView() {
    final m = _selectedMember!;
    final isDark = AppTheme.isDark(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () {
                  setState(() {
                    _selectedMember = null;
                    _enteredPin = '';
                    _errorMessage = null;
                  });
                },
              ),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 10),
          MemberAvatar(member: m, size: 68),
          const SizedBox(height: 12),
          Text(
            m.name,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
            ),
          ),
          const Text(
            'Enter your 4-digit PIN to access accommodation account',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
          ),
          const SizedBox(height: 20),

          // 4-dot PIN indicator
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
                  color: isFilled ? AppTheme.electricPurple : Colors.transparent,
                  border: Border.all(
                    color: isFilled ? AppTheme.electricPurple : AppTheme.mutedSlate,
                    width: 2,
                  ),
                ),
              );
            }),
          ),

          if (_errorMessage != null) ...[
            const SizedBox(height: 14),
            Text(
              _errorMessage!,
              style: const TextStyle(color: AppTheme.neonRose, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],

          const Spacer(),

          // Numeric Keypad
          _buildNumericKeypad(),

          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildNumericKeypad() {
    return Column(
      children: [
        _buildKeypadRow(['1', '2', '3']),
        const SizedBox(height: 12),
        _buildKeypadRow(['4', '5', '6']),
        const SizedBox(height: 12),
        _buildKeypadRow(['7', '8', '9']),
        const SizedBox(height: 12),
        _buildKeypadBottomRow(),
      ],
    );
  }

  Widget _buildKeypadRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits.map((d) => _buildKeypadButton(d)).toList(),
    );
  }

  Widget _buildKeypadBottomRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        const SizedBox(width: 72, height: 72),
        _buildKeypadButton('0'),
        InkWell(
          onTap: _onDeletePress,
          borderRadius: BorderRadius.circular(36),
          child: Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            child: const Icon(Icons.backspace_outlined, size: 24, color: AppTheme.mutedSlate),
          ),
        ),
      ],
    );
  }

  Widget _buildKeypadButton(String digit) {
    final isDark = AppTheme.isDark(context);

    return InkWell(
      onTap: () => _onDigitPress(digit),
      borderRadius: BorderRadius.circular(36),
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          color: isDark ? AppTheme.charcoalSurface : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: AppTheme.borderColor(context)),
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
