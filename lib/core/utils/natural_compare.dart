final RegExp _chunks = RegExp(r'\d+|\D+');

/// Compares strings so that "ep2" sorts before "ep10".
int naturalCompare(String a, String b) {
  final List<String> left = _chunks.allMatches(a.toLowerCase()).map((RegExpMatch m) => m[0]!).toList();
  final List<String> right = _chunks.allMatches(b.toLowerCase()).map((RegExpMatch m) => m[0]!).toList();
  final int shared = left.length < right.length ? left.length : right.length;
  for (int i = 0; i < shared; i++) {
    final int? leftNumber = int.tryParse(left[i]);
    final int? rightNumber = int.tryParse(right[i]);
    final int result = (leftNumber != null && rightNumber != null)
        ? leftNumber.compareTo(rightNumber)
        : left[i].compareTo(right[i]);
    if (result != 0) {
      return result;
    }
  }
  return left.length.compareTo(right.length);
}
