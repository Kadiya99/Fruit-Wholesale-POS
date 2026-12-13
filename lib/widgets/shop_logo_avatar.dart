import 'dart:io';

import 'package:material_ui/material_ui.dart';

class ShopLogoAvatar extends StatelessWidget {
  final String? logoPath;
  final double size;

  const ShopLogoAvatar({
    super.key,
    required this.logoPath,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final hasFile = logoPath != null && File(logoPath!).existsSync();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(size * 0.24),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasFile
          ? Image.file(
              File(logoPath!),
              fit: BoxFit.cover,
            )
          : Image.asset(
              'assets/app_logo.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Icon(
                Icons.storefront_rounded,
                size: size * 0.58,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
    );
  }
}
