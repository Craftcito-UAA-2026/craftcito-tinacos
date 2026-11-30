import 'package:flutter/material.dart';
import 'motion_stub.dart'
    if (dart.library.js_interop) 'motion_web.dart' as browser;

/// Flutter accessibility settings + CSS prefers-reduced-motion in Web.
/// Disables our decorative entry, hover and scroll transitions.
bool reduceCraftMotion(BuildContext context) {
  return MediaQuery.disableAnimationsOf(context) ||
      browser.reducedMotionRequested;
}

Duration craftMotion(BuildContext context, int milliseconds) =>
    reduceCraftMotion(context)
        ? Duration.zero
        : Duration(milliseconds: milliseconds);
