import 'package:anisere/features/sources/application/source_providers.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the registry lists BDIX first and Internet Archive second', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    final List<SourceProvider> providers = await container.read(sourceProvidersProvider.future);

    expect(providers.map((SourceProvider p) => p.id).take(2), <String>['bdix', 'internet-archive']);
  });
}
