import 'package:flutter/material.dart';
import 'gc_ui.dart';

class GcLockedJobCard extends StatelessWidget {
  final String title;
  final String jobNumber;
  final String karagarName;

  const GcLockedJobCard({
    super.key,
    required this.title,
    required this.jobNumber,
    required this.karagarName,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: GcUi.goldTint,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: GcUi.border),
        ),
        child: Row(children: [
          const Icon(Icons.lock_outline_rounded, color: GcUi.goldDark),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: GcUi.ink)),
                Text('#$jobNumber · $karagarName',
                    style: const TextStyle(color: GcUi.muted, fontSize: 12)),
              ],
            ),
          ),
        ]),
      );
}
