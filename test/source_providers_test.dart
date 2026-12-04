import 'package:anisere/features/sources/application/source_providers.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the registry lists instant servers first and still keeps BDIX', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    final List<SourceProvider> providers = await container.read(sourceProvidersProvider.future);

    expect(providers.map((SourceProvider p) => p.id).first, 'vidfast');
    expect(
      providers.map((SourceProvider p) => p.id),
      containsAll(<String>['bdix', 'vidfast', 'vidlink', 'vidsrc', 'hindilinks4u-server3']),
    );
    // BDIX and HindiLinks4u search a server, so they are not instant.
    expect(providers.firstWhere((SourceProvider p) => p.id == 'bdix').instant, isFalse);
    expect(providers.firstWhere((SourceProvider p) => p.id == 'vidfast').instant, isTrue);
  });
}
