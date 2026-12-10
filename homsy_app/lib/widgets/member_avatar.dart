import 'package:flutter/material.dart';
import '../models/member.dart';
import 'universal_image.dart';

class MemberAvatar extends StatelessWidget {
  final Member? member;
  final double radius;
  final bool isSelected;
  final VoidCallback? onTap;

  const MemberAvatar({
    super.key,
    this.member,
    double? radius,
    double? size,
    this.isSelected = false,
    this.onTap,
  }) : radius = radius ?? (size != null ? size / 2 : 20.0);

  @override
  Widget build(BuildContext context) {
    final color = member != null ? Color(member!.colorValue) : const Color(0xFF64748B);
    final initial = member != null && member!.name.isNotEmpty
        ? member!.name[0].toUpperCase()
        : '?';

    Widget avatarContent;

    if (member?.photoPath != null && member!.photoPath!.isNotEmpty) {
      avatarContent = ClipOval(
        child: UniversalImage(
          imagePath: member!.photoPath!,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          placeholder: _buildFallbackInitial(initial, color),
          errorWidget: _buildFallbackInitial(initial, color),
        ),
      );
    } else {
      avatarContent = _buildFallbackInitial(initial, color);
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: isSelected
              ? Border.all(color: color, width: 3)
              : Border.all(color: Colors.transparent, width: 3),
        ),
        padding: const EdgeInsets.all(2),
        child: avatarContent,
      ),
    );
  }

  Widget _buildFallbackInitial(String initial, Color color) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: color,
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.9,
          fontFamily: 'Poppins',
        ),
      ),
    );
  }
}
