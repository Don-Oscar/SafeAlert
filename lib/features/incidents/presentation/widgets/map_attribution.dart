import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_theme.dart';

class MapAttribution extends StatelessWidget {
  const MapAttribution({super.key});

  static const _label = '© OpenStreetMap contributors';
  static const _style = TextStyle(
    fontSize: AppTypography.captionSize,
    color: AppColors.navigation,
    decoration: TextDecoration.underline,
  );

  /// Keep controls above attribution, including when its text wraps.
  static double controlsBottomInset(BuildContext context, {double? width}) {
    final text =
        TextPainter(
          text: TextSpan(
            text: _label,
            style: Theme.of(context).textTheme.bodyMedium?.merge(_style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(
          maxWidth: (width ?? MediaQuery.sizeOf(context).width) - AppSpacing.md,
        );
    final height = text.height + AppSpacing.md;
    text.dispose();
    return math.max(AppSpacing.touchTarget, height) + AppSpacing.md;
  }

  Future<void> _openLicense(BuildContext context) async {
    try {
      if (await launchUrl(
        Uri.parse('https://www.openstreetmap.org/copyright'),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // The attribution remains readable without an external browser.
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Licencia: openstreetmap.org/copyright')),
    );
  }

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: InkWell(
      key: const ValueKey('osm_attribution'),
      onTap: () => _openLicense(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: const Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xs,
          ),
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(_label, style: _style),
          ),
        ),
      ),
    ),
  );
}

/// Keep attribution visible while a sheet covers the map's lower edge.
class AttributedMapSheet extends StatelessWidget {
  const AttributedMapSheet({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(child: child),
      const SafeArea(top: false, child: MapAttribution()),
    ],
  );
}
