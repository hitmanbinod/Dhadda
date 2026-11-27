// avatar_name_field.dart -- the "Your name" field of the Account & avatar sheet, exactly as in the canvas.
// Label sits INSIDE the filled container (never on its border), label and value share the same left edge.
import 'package:flutter/material.dart';

class AvatarNameField extends StatelessWidget {
  const AvatarNameField({super.key, required this.controller, this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: cs.onSurface.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your name', style: TextStyle(fontSize: 11, height: 14 / 11, color: cs.onSurface.withOpacity(0.6))),
          const SizedBox(height: 2),
          TextField(
            controller: controller,
            onChanged: onChanged,
            textCapitalization: TextCapitalization.words,
            maxLength: 30,
            style: const TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              isDense: true,
              counterText: '',
              hintText: 'Set your name',
              hintStyle: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: cs.onSurface.withOpacity(0.35)),
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }
}
