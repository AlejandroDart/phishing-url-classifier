import 'package:flutter/material.dart';

import '../theme/app_design.dart';

class AppFooter extends StatelessWidget {
  const AppFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF0A84FF)
        : const Color(0xFF1565C0);

    return Padding(
      padding: const EdgeInsets.only(
        top: AppDesign.gapStandard,
        bottom: AppDesign.gapLarge,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: IconTheme(
              data: IconThemeData(color: color, size: AppDesign.footerIconSize),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.shield_outlined),
                  SizedBox(width: AppDesign.footerIconGap),
                  Icon(Icons.key_outlined),
                  SizedBox(width: AppDesign.footerIconGap),
                  Icon(Icons.fingerprint),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppDesign.gapContent),
          Text(
            '© 2026 Alejandro Mayró Lena',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontSize: AppDesign.fontLabel,
              letterSpacing: 2,
            ),
          ),
        ],
      ),
    );
  }
}
