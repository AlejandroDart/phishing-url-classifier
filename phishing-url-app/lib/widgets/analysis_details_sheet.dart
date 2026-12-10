import 'package:flutter/material.dart';

import '../theme/app_design.dart';
import 'swipe_dismissible_sheet.dart';

void showAnalysisDetailsSheet({
  required BuildContext context,
  required BoxDecoration decoration,
  required IconData statusIcon,
  required Color statusColor,
  required Color titleColor,
  required Color subtleColor,
  required List<Widget> details,
}) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    enableDrag: false,
    useSafeArea: true,
    builder: (sheetContext) {
      final isLandscape =
          MediaQuery.orientationOf(sheetContext) == Orientation.landscape;

      return SafeArea(
        top: false,
        minimum: const EdgeInsets.all(AppDesign.gapSmall),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Align(
              alignment: Alignment.bottomCenter,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight:
                      constraints.maxHeight * (isLandscape ? 0.90 : 0.82),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppDesign.gapSmall),
                  child: SwipeDismissibleSheet(
                    decoration: decoration,
                    header: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 12, 10, 4),
                      child: Column(
                        children: [
                          Center(
                            child: Container(
                              width: 48,
                              height: 5,
                              decoration: BoxDecoration(
                                color: subtleColor.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(
                                  AppDesign.radiusPanel,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppDesign.gapXSmall),
                          Row(
                            children: [
                              Icon(
                                statusIcon,
                                color: statusColor,
                                size: AppDesign.topBarActionIconSize,
                              ),
                              const SizedBox(width: AppDesign.gapCompact),
                              Expanded(
                                child: Text(
                                  'DETALLE DEL ANÁLISIS',
                                  style: TextStyle(
                                    color: titleColor,
                                    fontSize: AppDesign.fontSectionTitle,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.5,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Cerrar',
                                onPressed: () => Navigator.pop(sheetContext),
                                icon: Icon(
                                  Icons.close_rounded,
                                  color: titleColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    body: SingleChildScrollView(
                      physics: SwipeDismissibleSheet.scrollPhysics,
                      padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: details,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}
