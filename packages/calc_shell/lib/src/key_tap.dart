import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The small tap felt on each calculator key (phones; on computers the call
/// does nothing).
///
/// The iPhone gets its selection tick. Android plays that tick faintly or
/// not at all (Pixels skip it), so it gets the tap made for keyboard keys
/// (Flutter's light impact is Android's VIRTUAL_KEY), the one its own
/// keyboard gives. Both still follow the phone's touch-feedback setting.
void keyTap() {
  if (defaultTargetPlatform == TargetPlatform.android) {
    HapticFeedback.lightImpact();
  } else {
    HapticFeedback.selectionClick();
  }
}
