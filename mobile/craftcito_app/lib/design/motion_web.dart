import 'package:web/web.dart' as web;

/// Reads the browser's actual prefers-reduced-motion media query.
/// No JavaScript eval and no access to user data.
bool get reducedMotionRequested =>
    web.window.matchMedia('(prefers-reduced-motion: reduce)').matches;
