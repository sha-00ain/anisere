import 'package:anisere/core/utils/natural_compare.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sorts numbers inside text by value', () {
    final List<String> names = <String>['ep10', 'ep2', 'ep1', 'Ep3'];

    names.sort(naturalCompare);

    expect(names, <String>['ep1', 'ep2', 'Ep3', 'ep10']);
  });

  test('equal strings compare as 0 and a prefix sorts first', () {
    expect(naturalCompare('a1', 'a1'), 0);
    expect(naturalCompare('a', 'a1'), lessThan(0));
    expect(naturalCompare('a1', 'a'), greaterThan(0));
  });
}
