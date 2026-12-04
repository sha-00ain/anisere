import 'package:anisere/features/sources/data/primary_source_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('nothing is remembered at first', () async {
    expect(await const PrimarySourceStore().read(), isNull);
  });

  test('the last written source is remembered', () async {
    const PrimarySourceStore store = PrimarySourceStore();
    await store.write('vidfast');
    await store.write('vidlink');

    expect(await store.read(), 'vidlink');
  });

  test('clearIf forgets only the source it is given', () async {
    const PrimarySourceStore store = PrimarySourceStore();
    await store.write('vidlink');

    await store.clearIf('vidfast');
    expect(await store.read(), 'vidlink');

    await store.clearIf('vidlink');
    expect(await store.read(), isNull);
  });
}
