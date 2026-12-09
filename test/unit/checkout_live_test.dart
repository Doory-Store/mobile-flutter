// MD-22: the live checkout sends exactly POST /checkouts + Idempotency-Key,
// then POST /checkouts/{id}/payment with its own key. Fakes only; no network.
import 'package:doory_mobile/data/account/account_api.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/commerce/live_repositories.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_auth.dart';
import '../support/fake_transport.dart';

void main() {
  test('placeOrder and COD pay carry their Idempotency-Keys', () async {
    final writes = FakeAuthWrites((method, path, data) async {
      if (path == '/checkouts') {
        return {
          'data': {
            'public_id': 'chk-1',
            'status': 'pending_payment',
            'payment_status': 'unpaid',
            'items_total_syp': 10000,
            'delivery_fee_total_syp': 5000,
            'grand_total_syp': 15000,
            'store_orders': <Object>[],
          },
        };
      }
      return {'data': <String, Object>{}};
    });
    final reads = FakeTransport((path, query) async => {'data': <Object>[]});
    final repo = LiveCheckoutRepository(AccountApi(reads, writes), reads);

    final result = await repo.placeOrder(
      cartPublicId: 'cart-1',
      addressId: 9,
      method: DeliveryMethod.standard,
      idempotencyKey: 'key-a',
    );
    expect(result.publicId, 'chk-1');
    expect(result.grandTotalSyp, 15000);

    await repo.pay(
      checkoutPublicId: result.publicId,
      method: 'cod',
      amountSyp: 15000,
      idempotencyKey: 'key-b',
    );

    final calls = [...writes.calls, ...writes.accountCalls];
    expect(
      [for (final c in calls) '${c.method} ${c.path}'],
      ['POST /checkouts', 'POST /checkouts/chk-1/payment'],
    );
    final order = calls.first.data! as Map;
    expect(order['cart_public_id'], 'cart-1');
    expect(order['address_id'], 9);
    expect(order['delivery_method'], DeliveryMethod.standard.apiValue);
    expect(order.containsKey('delivery_slot_id'), isFalse);
    expect(writes.headers, [
      {'Idempotency-Key': 'key-a'},
      {'Idempotency-Key': 'key-b'},
    ]);
    final pay = calls.last.data! as Map;
    expect(pay, {'method': 'cod', 'amount_syp': 15000});
  });
}
