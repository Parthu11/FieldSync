import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/connectivity_service.dart';
import '../visit_providers.dart';

class DemoSyncSheet extends ConsumerWidget {
  const DemoSyncSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final network = ref.read(connectivityProvider);
    final remote = ref.read(mockRemoteProvider);
    final state = ref.watch(networkStateProvider).value ?? network.state;

    void showFeedback(String text) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Text(
                'Sync demo settings',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            RadioGroup<NetworkMode>(
              groupValue: state.mode,
              onChanged: (mode) {
                if (mode == null) return;
                network.setMode(mode);
                Navigator.of(context).pop();
              },
              child: const Column(
                children: [
                  RadioListTile(
                    value: NetworkMode.device,
                    title: Text('Use device connection'),
                  ),
                  RadioListTile(
                    value: NetworkMode.online,
                    title: Text('Simulate online'),
                  ),
                  RadioListTile(
                    value: NetworkMode.offline,
                    title: Text('Simulate offline'),
                  ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.warning_amber_rounded),
              title: const Text('Fail next sync request'),
              onTap: () {
                remote.failNextRequest();
                showFeedback('The next mock sync request will fail.');
              },
            ),
            ListTile(
              leading: const Icon(Icons.check_circle_outline_rounded),
              title: const Text('Restore successful sync'),
              onTap: () {
                remote.restoreSuccess();
                network.setMode(NetworkMode.online);
                showFeedback('Mock sync is online and accepting requests.');
              },
            ),
          ],
        ),
      ),
    );
  }
}
