import 'dart:async';
import 'dart:io';

import 'package:doory_mobile/data/repositories/commerce/mock_repositories.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'support/mock_network_images.dart';

/// Runs before every test file: Mock repositories answer immediately so
/// widget tests never leave a pending latency timer behind, and network
/// images resolve from a 1x1 PNG instead of the network. The secure token
/// store starts empty.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  mockLatency = Duration.zero;
  // The keystore has no platform channel in tests; start with no token.
  FlutterSecureStorage.setMockInitialValues({});
  HttpOverrides.global = MockNetworkImageHttpOverrides();
  await testMain();
}
