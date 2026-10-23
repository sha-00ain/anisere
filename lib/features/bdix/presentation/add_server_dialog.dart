import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showAddServerDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => const AddServerDialog(),
  );
}

class AddServerDialog extends ConsumerStatefulWidget {
  const AddServerDialog({super.key});

  @override
  ConsumerState<AddServerDialog> createState() => _AddServerDialogState();
}

class _AddServerDialogState extends ConsumerState<AddServerDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _url = TextEditingController();
  final TextEditingController _paths = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _paths.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final BdixServer? server = BdixServer.tryCreate(
      name: _name.text,
      url: _url.text,
      paths: _paths.text.split(','),
    );
    if (server == null) {
      setState(() => _error = 'Enter a valid address, e.g. 10.0.0.5 or http://10.0.0.5:8080/');
      return;
    }
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    final bool added = await ref.read(bdixServersProvider.notifier).add(server);
    if (added && mounted) {
      ref.read(bdixHealthProvider.notifier).refresh();
    }
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(content: Text(added ? 'Server added.' : 'That server is already in the list.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add BDIX server'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name (optional)'),
            ),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Address',
                hintText: 'http://10.0.0.5/',
                errorText: _error,
              ),
              onChanged: (String value) {
                if (_error != null) {
                  setState(() => _error = null);
                }
              },
            ),
            TextField(
              controller: _paths,
              decoration: const InputDecoration(
                labelText: 'Media folders (optional)',
                hintText: '/Movies/, /Series/',
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }
}
