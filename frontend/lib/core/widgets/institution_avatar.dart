import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logos/logo_image_provider.dart';
import '../logos/logo_ref.dart';
import 'logo_zoom.dart';
import 'monogram_avatar.dart';

/// Institution/merchant avatar: the [MonogramAvatar], or the logo the user
/// set on a categorization rule that matches this row.
///
/// The app never ships third-party logos or looks one up on its own; a [logo]
/// is always one the user supplied, uploaded or fetched from an address they
/// pasted, and served by the local backend. The monogram stays the
/// fallback while the picture loads, when it can't be fetched and when it
/// doesn't decode, so the chip never renders broken or empty.
class InstitutionAvatar extends ConsumerWidget {
  const InstitutionAvatar({
    super.key,
    required this.name,
    this.size = MonogramAvatar.small,
    this.logo,
    this.zoomable = false,
  });

  final String name;
  final double size;

  /// The rule logo this row shows; `null` for the monogram.
  final LogoRef? logo;

  /// Whether clicking the logo opens it larger. Only the picture is
  /// clickable: the monogram fallback stays inert.
  final bool zoomable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monogram = MonogramAvatar(name: name, size: size);
    final logo = this.logo;
    if (logo == null) return monogram;
    final bytes = ref.watch(logoImageProvider(logo)).value;
    if (bytes == null) return monogram;
    final picture = ClipRRect(
      key: const Key('institutionAvatarLogo'),
      borderRadius: BorderRadius.circular(MonogramAvatar.radiusFor(size)),
      child: Image.memory(
        bytes,
        width: size,
        height: size,
        // Decode at display size: logos are stored square, so the height sets both.
        cacheHeight: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => monogram,
      ),
    );
    if (!zoomable) return picture;
    return LogoZoomTarget(bytes: bytes, child: picture);
  }
}
