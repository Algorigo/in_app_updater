import 'dart:async';

import 'package:app_update_kit/app_update_kit.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const MyApp());
}

/// Wires [AppUpdateController] and [AppUpdatePromptHost] into an app.
class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  // Pass `iosCountry` when the app is released only in some App Store
  // countries, for example `iosCountry: 'kr'`.
  final _updates = AppUpdateController();

  @override
  void dispose() {
    _updates.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      builder: (context, child) => AppUpdatePromptHost(
        controller: _updates,
        navigatorKey: _navigatorKey,
        builder: (context, prompt, controller) =>
            UpdateDialog(prompt: prompt, controller: controller),
        child: child!,
      ),
      home: UpdateDemoPage(updates: _updates),
    );
  }
}

/// The app's own dialog for each prompt.
class UpdateDialog extends StatelessWidget {
  const UpdateDialog({
    super.key,
    required this.prompt,
    required this.controller,
  });

  final AppUpdatePrompt prompt;
  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) {
    final (title, message, action) = switch (prompt.kind) {
      AppUpdatePromptKind.required => (
        'Update required',
        'Version ${prompt.decision.installedVersion ?? '?'} is no longer '
            'supported. Update to continue.',
        'Update',
      ),
      AppUpdatePromptKind.optional => (
        'Update available',
        'A new version is available.',
        'Update',
      ),
      AppUpdatePromptKind.restart => (
        'Update downloaded',
        'Restart the app to finish the update.',
        'Restart',
      ),
    };
    return AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        if (prompt.canPostpone)
          TextButton(
            onPressed: controller.postpone,
            child: const Text('Later'),
          ),
        TextButton(onPressed: controller.update, child: Text(action)),
      ],
    );
  }
}

/// Shows what the store reported and runs single plugin calls.
class UpdateDemoPage extends StatefulWidget {
  const UpdateDemoPage({super.key, required this.updates});

  final AppUpdateController updates;

  @override
  State<UpdateDemoPage> createState() => _UpdateDemoPageState();
}

class _UpdateDemoPageState extends State<UpdateDemoPage> {
  final _updater = const InAppUpdater();
  final _minimumVersion = TextEditingController();
  StreamSubscription<InstallState>? _installSub;
  InstallState? _installState;
  String _log = '';

  @override
  void initState() {
    super.initState();
    _installSub = _updater.installStates.listen(
      (state) => setState(() => _installState = state),
      onError: (Object error) => _addLog('install state error: $error'),
    );
  }

  @override
  void dispose() {
    _installSub?.cancel();
    _minimumVersion.dispose();
    super.dispose();
  }

  Future<void> _run(String name, Future<Object?> Function() action) async {
    try {
      final result = await action();
      _addLog('$name: ${result ?? 'ok'}');
    } on InAppUpdateException catch (error) {
      _addLog('$name: $error');
    }
  }

  void _addLog(String line) {
    if (!mounted) return;
    setState(() => _log = '$line\n$_log');
  }

  void _applyMinimumVersion() {
    final value = _minimumVersion.text.trim();
    final monitor = widget.updates.monitor;
    monitor.policy = UpdatePolicy(minimumVersion: value.isEmpty ? null : value);
    unawaited(monitor.check(force: true));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('app_update_kit')),
      body: ListenableBuilder(
        listenable: widget.updates,
        builder: (context, _) => _buildBody(context, widget.updates.decision),
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppUpdateDecision? decision) {
    final info = decision?.info;
    final installState = _installState;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Requirement: ${decision?.requirement.name ?? 'checking'}'),
        Text('Installed: ${decision?.installedVersion ?? '-'}'),
        Text('Availability: ${info?.availability.name ?? '-'}'),
        if (decision?.error != null) Text('Check error: ${decision!.error}'),
        if (info?.storeVersion != null) Text('Store: ${info!.storeVersion}'),
        if (info?.availableVersionCode != null)
          Text('Play version code: ${info!.availableVersionCode}'),
        if (info != null && _updater.supportsInAppUpdates)
          Text(
            'Immediate: ${info.immediateAllowed}, '
            'flexible: ${info.flexibleAllowed}, '
            'priority: ${info.updatePriority}',
          ),
        if (installState != null) ...[
          const SizedBox(height: 8),
          Text('Install: ${installState.status.name}'),
          LinearProgressIndicator(value: installState.progress),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _minimumVersion,
          decoration: const InputDecoration(
            labelText: 'Minimum version (from your server)',
            hintText: '2.0.0',
          ),
          onSubmitted: (_) => _applyMinimumVersion(),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: _applyMinimumVersion,
              child: const Text('Check now'),
            ),
            if (_updater.supportsInAppUpdates) ...[
              OutlinedButton(
                onPressed: () =>
                    _run('immediate', _updater.startImmediateUpdate),
                child: const Text('Immediate'),
              ),
              OutlinedButton(
                onPressed: () => _run('flexible', _updater.startFlexibleUpdate),
                child: const Text('Flexible'),
              ),
              OutlinedButton(
                onPressed: () => _run(
                  'completeFlexibleUpdate',
                  _updater.completeFlexibleUpdate,
                ),
                child: const Text('Complete'),
              ),
            ],
            OutlinedButton(
              onPressed: () => _run(
                'openStore',
                () => _updater.openStore(iosAppStoreId: info?.appStoreId),
              ),
              child: const Text('Open store'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(_log, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
