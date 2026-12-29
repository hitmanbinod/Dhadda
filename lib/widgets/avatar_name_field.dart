// avatar_name_field.dart -- the name field of the Account & avatar sheet.
// The name sits on its own in a compact filled pill.
import 'package:flutter/material.dart';

import '../theme/shape.dart';

class AvatarNameField extends StatelessWidget {
  const AvatarNameField({super.key, required this.controller, this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: cs.onSurface.withOpacity(0.06),
        borderRadius: AppShape.of(context).cornerRadius(16),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textCapitalization: TextCapitalization.words,
        maxLength: 30,
        style: const TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          isDense: true,
          counterText: '',
          hintText: 'Name',
          hintStyle: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: cs.onSurface.withOpacity(0.35)),
          contentPadding: EdgeInsets.zero,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }
}
