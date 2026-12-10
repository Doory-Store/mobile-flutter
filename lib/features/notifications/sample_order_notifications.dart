import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/mock/sample_order_notices.dart';
import '../../data/models/commerce_models.dart';

/// The sample order notifications shown on «طلباتي» and «الكل» (MD-42),
/// timed from when the screen first needs them. Tests override it.
final sampleOrderNotificationsProvider = Provider<List<AppNotification>>(
  (ref) => sampleOrderNotifications(DateTime.now()),
);

/// Sample notifications read on this device. They are never sent to the
/// server (their ids do not exist there).
class SampleNotificationReads extends Notifier<Set<int>> {
  @override
  Set<int> build() => const {};

  void markRead(int id) {
    if (state.contains(id)) return;
    state = {...state, id};
  }

  void markAll(Iterable<int> ids) => state = {...state, ...ids};
}

final sampleNotificationReadsProvider =
    NotifierProvider<SampleNotificationReads, Set<int>>(
      SampleNotificationReads.new,
    );
