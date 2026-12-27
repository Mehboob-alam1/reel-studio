int _seq = 0;

String newId([String prefix = 'id']) {
  _seq += 1;
  return '$prefix-${DateTime.now().microsecondsSinceEpoch}-$_seq';
}
