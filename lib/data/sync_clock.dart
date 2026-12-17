// Ids and timestamps that let two devices merge their data (step 6a).
//
// Every row gets a `syncId` that is the same on every device, and a
// `changedAt` stamp from a hybrid logical clock (HLC). When the same row
// was changed on two devices, the newer stamp wins.

import 'dart:math';

final _random = Random.secure();

/// A random 128-bit id as 32 hex characters, e.g. "3f9a...". Random (not a
/// counter) so two devices never pick the same id for different rows.
/// 128 random bits make a clash practically impossible.
String newSyncId() {
  final b = StringBuffer();
  for (var i = 0; i < 16; i++) {
    b.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return b.toString();
}

/// A shorter random id for this device (64 bits, 16 hex characters).
String newDeviceId() => newSyncId().substring(0, 16);

// GOAL: order edits made on different devices, even when their clocks
//       disagree a little.
// HOW:  a stamp is "wall-clock milliseconds + counter + device id". Each
//       new stamp is bigger than every stamp this device has made OR seen,
//       even if the wall clock went backwards. The text form is padded so
//       comparing two strings alphabetically compares them in time order.
// RESULT: "newest wins" means the same thing on both devices, and an exact
//         tie is broken by the device id, so both pick the same winner.
class Hlc {
  const Hlc(this.millis, this.counter, this.deviceId);

  final int millis;
  final int counter;
  final String deviceId;

  /// The oldest possible stamp for a device: used for data that existed
  /// before sync (starter categories, rows from before schema v4), so any
  /// real edit wins over it.
  static String zero(String deviceId) => Hlc(0, 0, deviceId).toString();

  /// 15 digits of milliseconds last until the year 33658; 4 hex digits of
  /// counter allow 65,536 edits in the same millisecond.
  @override
  String toString() =>
      '${millis.toString().padLeft(15, '0')}-'
      '${counter.toRadixString(16).padLeft(4, '0')}-$deviceId';

  /// Reads a stamp, or returns null if [s] is not one (input from another
  /// device is untrusted).
  static Hlc? tryParse(String s) {
    final m = RegExp(r'^(\d{15})-([0-9a-f]{4})-([0-9a-f]{1,32})$')
        .firstMatch(s);
    if (m == null) return null;
    return Hlc(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!, radix: 16),
      m.group(3)!,
    );
  }
}

class HlcClock {
  HlcClock(this.deviceId, {DateTime Function()? now, String? last})
    : _now = now ?? DateTime.now {
    final l = last == null ? null : Hlc.tryParse(last);
    if (l != null) {
      _millis = l.millis;
      _counter = l.counter;
    }
  }

  final String deviceId;
  final DateTime Function() _now;
  int _millis = 0;
  int _counter = 0;

  /// A new stamp for a change made on this device.
  String stamp() {
    final wall = _now().millisecondsSinceEpoch;
    if (wall > _millis) {
      _millis = wall;
      _counter = 0;
    } else {
      // Same millisecond, or the wall clock went back: keep counting up.
      _counter++;
    }
    return Hlc(_millis, _counter, deviceId).toString();
  }

  /// Remember a stamp received from another device, so our next stamp is
  /// newer than it ("I have seen this edit, mine come after").
  void observe(String stamp) {
    final h = Hlc.tryParse(stamp);
    if (h == null) return;
    if (h.millis > _millis || (h.millis == _millis && h.counter > _counter)) {
      _millis = h.millis;
      _counter = h.counter;
    }
  }
}
