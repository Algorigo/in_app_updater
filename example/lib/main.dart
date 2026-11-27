import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:in_app_updater/in_app_updater.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: UpdateDemoPage());
  }
}

/// Shows how an app wires [AppUpdateMonitor] to its own UI.
class UpdateDemoPage extends StatefulWidget {
  const UpdateDemoPage({super.key});

  @override
  State<UpdateDemoPage> createState() => _UpdateDemoPageState();
}

class _UpdateDemoPageState extends State<UpdateDemoPage> {
  final _updater = const InAppUpdater();
  final _minimumVersion = TextEditingController();
  late final AppUpdateMonitor _monitor;
  StreamSubscription<AppUpdateDecision>? _decisionSub;
  StreamSubscription<InstallState>? _installSub;

  AppUpdateDecision? _decision;
  InstallState? _installState;
  String _log = '';
  bool _requiredDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _monitor = AppUpdateMonitor(updater: _updater);
    _decisionSub = _monitor.decisions.listen(_onDecision);
    _installSub = _updater.installStates.listen(
      (state) => setState(() => _installState = state),
      onError: (Object error) => _addLog('install state error: $error'),
    );
    _monitor.start();
  }

  @override
  void dispose() {
    _decisionSub?.cancel();
    _installSub?.cancel();
    _monitor.dispose();
    _minimumVersion.dispose();
    super.dispose();
  }

  void _onDecision(AppUpdateDecision decision) {
    setState(() => _decision = decision);
    if (decision.error != null) _addLog('check failed: ${decision.error}');

    if (decision.requirement == UpdateRequirement.required) {
      _showRequiredDialog(decision);
    } else if (decision.readyToInstall) {
      _showRestartBanner();
    }
  }

  Future<void> _showRequiredDialog(AppUpdateDecision decision) async {
    if (_requiredDialogOpen || !mounted) return;
    _requiredDialogOpen = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Update required'),
          content: Text(
            'Version ${decision.installedVersion ?? '?'} is no longer '
            'supported. Update to continue.',
          ),
          actions: [
            TextButton(
              onPressed: () => _run(
                'startUpdate(immediate)',
                () =>
                    _updater.startUpdate(info: decision.info, immediate: true),
              ),
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
    _requiredDialogOpen = false;
  }

  void _showRestartBanner() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('The update is downloaded.'),
        duration: const Duration(days: 1),
        action: SnackBarAction(
          label: 'Restart',
          onPressed: () =>
              _run('completeFlexibleUpdate', _updater.completeFlexibleUpdate),
        ),
      ),
    );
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
    _monitor.policy = UpdatePolicy(
      minimumVersion: value.isEmpty ? null : value,
    );
    _monitor.check(force: true);
  }

  @override
  Widget build(BuildContext context) {
    final decision = _decision;
    final info = decision?.info;
    final progress = _installState?.progress;

    return Scaffold(
      appBar: AppBar(title: const Text('in_app_updater')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Requirement: ${decision?.requirement.name ?? 'checking'}'),
          Text('Installed: ${decision?.installedVersion ?? '-'}'),
          Text('Availability: ${info?.availability.name ?? '-'}'),
          if (info?.storeVersion != null) Text('Store: ${info!.storeVersion}'),
          if (info?.availableVersionCode != null)
            Text('Play version code: ${info!.availableVersionCode}'),
          if (info != null && _updater.supportsInAppUpdates)
            Text(
              'Immediate: ${info.immediateAllowed}, '
              'flexible: ${info.flexibleAllowed}, '
              'priority: ${info.updatePriority}',
            ),
          if (_installState != null) ...[
            const SizedBox(height: 8),
            Text('Install: ${_installState!.status.name}'),
            LinearProgressIndicator(value: progress),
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
                  onPressed: () =>
                      _run('flexible', _updater.startFlexibleUpdate),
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
      ),
    );
  }
}
