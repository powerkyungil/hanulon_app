import 'package:flutter/material.dart';

import '../../app/theme/app_radii.dart';
import '../../app/theme/app_theme_palette.dart';

/// Static placeholder block used to sketch content while it loads.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    this.width,
    required this.height,
    this.radius = AppRadii.tag,
    super.key,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: context.appPalette.surfaceSubtle,
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}
