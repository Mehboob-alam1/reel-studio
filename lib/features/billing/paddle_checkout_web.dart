import 'dart:js_interop';

@JS('reelOpenPaddleCheckout')
external JSPromise<JSAny?> _openCheckout(
  JSString token,
  JSString priceId,
  JSBoolean sandbox,
  JSString uid,
  JSString email,
);

Future<void> openPaddleCheckout({
  required String clientToken,
  required String priceId,
  required bool sandbox,
  required String uid,
  String? email,
}) async {
  await _openCheckout(
    clientToken.toJS,
    priceId.toJS,
    sandbox.toJS,
    uid.toJS,
    (email ?? '').toJS,
  ).toDart;
}
