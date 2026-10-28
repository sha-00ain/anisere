import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/data/server_inspector.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:anisere/features/media/application/media_providers.dart';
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
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _paths.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    BdixServer? server = BdixServer.tryCreate(
      name: _name.text,
      url: _url.text,
      paths: _paths.text.split(','),
      username: _username.text,
      password: _password.text,
    );
    if (server == null) {
      setState(() => _error = 'Enter a valid address, e.g. 10.0.0.5 or http://10.0.0.5:8080/');
      return;
    }
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    String note = 'Server added.';
    try {
      // A Jellyfin or Emby server is recognised by its public info page.
      final MediaServerInfo? info = await detectMediaServer(ref.read(httpClientProvider), server.baseUri);
      if (info != null) {
        server = server.copyWith(kind: BdixKind.mediaServer);
        note = '${info.product} server added.';
      }
      final bool added = await ref.read(bdixServersProvider.notifier).add(server);
      if (added && mounted) {
        ref.read(bdixHealthProvider.notifier).refresh();
      }
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(content: Text(added ? note : 'That server is already in the list.')),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = describeError(error);
        });
      }
    }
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
            TextField(
              controller: _username,
              decoration: const InputDecoration(
                labelText: 'Login (Jellyfin/Emby only, optional)',
                hintText: 'user name',
              ),
            ),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password (optional)'),
            ),
            if (_busy) ...<Widget>[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _busy ? null : _submit, child: const Text('Add')),
      ],
    );
  }
}
