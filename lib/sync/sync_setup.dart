// What the Sync screen needs from the device (step 6d), in one place so
// tests can swap in memory stores and fixed addresses.

import 'dart:io';

import 'identity.dart';
import 'peers.dart';

/// The port the computer listens on. Fixed, so the phone can find the
/// computer again at the same place after pairing.
const defaultSyncPort = 47800;

class SyncSetup {
  SyncSetup({
    IdentityStore? identities,
    PeerStore? peers,
    String? deviceName,
    bool? canHost,
    bool? canScanQr,
    this.port = defaultSyncPort,
    this.allowLoopback = false,
    Future<List<String>> Function()? addresses,
    DateTime Function()? now,
  }) : identities = identities ?? SecureIdentityStore(),
       peers = peers ?? SecurePeerStore(),
       deviceName = deviceName ?? defaultDeviceName(),
       canHost = canHost ?? isComputer,
       canScanQr = canScanQr ?? (Platform.isAndroid || Platform.isIOS),
       addresses = addresses ?? homeAddresses,
       now = now ?? DateTime.now;

  final IdentityStore identities;
  final PeerStore peers;

  /// Shown on the other device ("Android", "DESKTOP-4F2").
  final String deviceName;

  /// Computers wait for others (show a QR code); phones connect.
  final bool canHost;

  /// Phones read the QR code from a photo.
  final bool canScanQr;

  final int port;

  /// Tests only: allow this machine's own address.
  final bool allowLoopback;

  /// This device's addresses on the home network.
  final Future<List<String>> Function() addresses;

  /// The clock for the pairing countdown (tests use a fake one).
  final DateTime Function() now;
}

bool get isComputer =>
    Platform.isWindows || Platform.isLinux || Platform.isMacOS;

/// A name the other device shows for this one. The phone's model name would
/// need another permission-free plugin; "Android" is enough to tell a phone
/// from a computer, and computers have their own names.
String defaultDeviceName() {
  if (Platform.isAndroid) return 'Android';
  if (Platform.isIOS) return 'iPhone';
  final name = Platform.localHostname;
  return name.length > 40 ? name.substring(0, 40) : name;
}

// GOAL: the addresses to show (and put in the QR code) on the computer.
// HOW:  ask the system for its network cards' IPv4 addresses and keep only
//       home-network ones; 192.168.x first, because that is what most home
//       routers hand out (10.x and 172.16-31.x are more often VPNs or
//       virtual machines).
// RESULT: e.g. ["192.168.1.23"]; empty if the computer is not on Wi-Fi/LAN.
Future<List<String>> homeAddresses() async {
  final cards = await NetworkInterface.list(type: InternetAddressType.IPv4);
  final found = [
    for (final card in cards)
      for (final a in card.addresses)
        if (isHomeAddress(a)) a.address,
  ];
  int rank(String a) => a.startsWith('192.168.')
      ? 0
      : a.startsWith('10.')
      ? 1
      : 2;
  found.sort((a, b) => rank(a).compareTo(rank(b)));
  return found;
}
