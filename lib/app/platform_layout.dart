import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Dual-track ergonomics mode for Renew Atelier:
/// - [mobileThumbFirst]: Android / narrow handheld touchscreens
/// - [desktopGnomeHig]: Windows / desktop pointer + keyboard layouts
enum AtelierShellMode {
  mobileThumbFirst,
  desktopGnomeHig,
}

const double kDesktopShellBreakpoint = 840.0;

AtelierShellMode resolveAtelierShellMode(
  BuildContext context, {
  AtelierShellMode? override,
}) {
  if (override != null) return override;
  final width = MediaQuery.sizeOf(context).width;
  final isDesktopPlatform = switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.linux ||
    TargetPlatform.macOS => true,
    _ => false,
  };
  if (isDesktopPlatform && width >= kDesktopShellBreakpoint) {
    return AtelierShellMode.desktopGnomeHig;
  }
  if (width >= 1024) {
    return AtelierShellMode.desktopGnomeHig;
  }
  return AtelierShellMode.mobileThumbFirst;
}
