// MD-25: «اسم العنوان» goes to the server as `label`; «علامة مميزة» has no
// server field and stays on the phone. Fakes only; no network.
import 'package:doory_mobile/data/account/account_api.dart';
import 'package:doory_mobile/data/account/address_marks.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/commerce/live_repositories.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_transport.dart';

void main() {
  test('the label is sent and read back; no unknown keys', () async {
    final writes = FakeAuthWrites(
      (method, path, data) async => {'data': <String, Object>{}},
    );
    final reads = FakeTransport(
      (path, query) async => {
        'data': [
          {
            'id': 7,
            'lat': 34.73,
            'lng': 36.71,
            'neighborhood_id': 1,
            'label': 'العمل',
            'landmark': 'شارع الحضارة، بناء 3',
          },
        ],
      },
    );
    final repo = LiveAddressRepository(AccountApi(reads, writes), reads);

    final list = await repo.save(
      const BuyerAddress(
        id: 0,
        lat: 0,
        lng: 0,
        neighborhoodId: 1,
        label: 'العمل',
        landmark: 'شارع الحضارة، بناء 3',
      ),
    );
    final calls = [...writes.calls, ...writes.accountCalls];
    expect(
      [for (final c in calls) '${c.method} ${c.path}'],
      ['POST /addresses'],
    );
    final body = calls.single.data! as Map;
    expect(body['label'], 'العمل');
    expect(body['landmark'], 'شارع الحضارة، بناء 3');
    expect(
      body.keys.toSet().difference({'lat', 'lng', 'landmark', 'label'}),
      isEmpty,
    );
    expect(list.single.label, 'العمل');
    expect(list.single.title, 'العمل');

    // An empty name is not sent.
    writes.accountCalls.clear();
    await repo.save(
      const BuyerAddress(id: 0, lat: 0, lng: 0, neighborhoodId: 1, label: ''),
    );
    final empty = writes.accountCalls.single.data! as Map;
    expect(empty.containsKey('label'), isFalse);
  });

  test('«علامة مميزة» is kept on the device per address', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    final marks = container.read(addressMarksProvider.notifier);

    await marks.set(7, '  بجانب مسجد خالد  ');
    expect(container.read(addressMarksProvider), {7: 'بجانب مسجد خالد'});
    expect(prefs.getString(AddressMarksController.storageKey), isNotNull);

    // A fresh read of the phone keeps it.
    final again = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(again.dispose);
    expect(again.read(addressMarksProvider.notifier).of(7), 'بجانب مسجد خالد');

    await marks.set(7, '');
    expect(container.read(addressMarksProvider), isEmpty);
    expect(prefs.getString(AddressMarksController.storageKey), isNull);
  });
}
