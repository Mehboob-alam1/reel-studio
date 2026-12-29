Future<void> openPaddleCheckout({
  required String clientToken,
  required String priceId,
  required bool sandbox,
  required String uid,
  String? email,
}) async {
  throw UnsupportedError('Paddle checkout is only used on the web.');
}
