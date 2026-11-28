import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'update_prompt.dart';

/// Builds the content of an update prompt. Call
/// [AppUpdateController.update] or [AppUpdateController.postpone] from its
/// buttons; the host closes the prompt when the controller's prompt changes.
typedef AppUpdatePromptBuilder =
    Widget Function(
      BuildContext context,
      AppUpdatePrompt prompt,
      AppUpdateController controller,
    );

/// Builds the route that shows an update prompt, for apps with their own
/// dialog transitions. Use [settings] for the route and [builder] for its
/// content; [builder] already blocks the back button for a required update.
typedef AppUpdatePromptRouteBuilder =
    Route<void> Function(
      BuildContext context,
      AppUpdatePrompt prompt,
      WidgetBuilder builder,
      RouteSettings settings,
    );

/// Shows [AppUpdateController.prompt] as a dialog on the app's navigator.
///
/// Wrap the navigator with it, usually in `MaterialApp.builder`:
///
/// ```dart
/// MaterialApp(
///   navigatorKey: navigatorKey,
///   builder: (context, child) => AppUpdatePromptHost(
///     controller: updates,
///     navigatorKey: navigatorKey,
///     builder: (context, prompt, controller) => MyUpdateDialog(prompt),
///     child: child!,
///   ),
/// )
/// ```
///
/// - One prompt is open at a time. When the controller's prompt changes, for
///   example from an offer to a required update, the open one is replaced.
/// - A required prompt cannot be closed with the back button or the barrier.
///   If the app removes it, it opens again while the update is still
///   required.
/// - Closing an optional or restart prompt any other way than through the
///   controller counts as [AppUpdateController.postpone].
/// - While [enabled] is false, no prompt opens; one that is already open
///   stays. Use it to wait for a splash or onboarding screen, for example
///   with [AppUpdateRouteGate].
class AppUpdatePromptHost extends StatefulWidget {
  /// Creates a host that shows [controller]'s prompts above [child].
  const AppUpdatePromptHost({
    super.key,
    required this.controller,
    required this.navigatorKey,
    required this.builder,
    this.enabled,
    this.routeBuilder,
    this.startController = true,
    required this.child,
  });

  /// The `RouteSettings.name` of prompt routes.
  static const routeName = 'app_update_kit/prompt';

  /// The prompts to show. The host does not dispose it.
  final AppUpdateController controller;

  /// The navigator to show prompts on.
  final GlobalKey<NavigatorState> navigatorKey;

  /// Builds a prompt's content, such as an `AlertDialog`.
  final AppUpdatePromptBuilder builder;

  /// Whether a prompt may open now. Null means always.
  final ValueListenable<bool>? enabled;

  /// Builds the prompt route. Defaults to a [RawDialogRoute] with a dark
  /// barrier.
  final AppUpdatePromptRouteBuilder? routeBuilder;

  /// Whether the host calls [AppUpdateController.start].
  final bool startController;

  /// The app below the prompts.
  final Widget child;

  @override
  State<AppUpdatePromptHost> createState() => _AppUpdatePromptHostState();
}

class _AppUpdatePromptHostState extends State<AppUpdatePromptHost> {
  Route<void>? _route;
  AppUpdatePrompt? _shown;
  bool _syncScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_scheduleSync);
    widget.enabled?.addListener(_scheduleSync);
    if (widget.startController) unawaited(widget.controller.start());
    _scheduleSync();
  }

  @override
  void didUpdateWidget(AppUpdatePromptHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_scheduleSync);
      widget.controller.addListener(_scheduleSync);
      if (widget.startController) unawaited(widget.controller.start());
    }
    if (oldWidget.enabled != widget.enabled) {
      oldWidget.enabled?.removeListener(_scheduleSync);
      widget.enabled?.addListener(_scheduleSync);
    }
    _scheduleSync();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_scheduleSync);
    widget.enabled?.removeListener(_scheduleSync);
    _route = null;
    super.dispose();
  }

  // Routes cannot change while the navigator builds or handles a
  // navigation, so every change is applied after the frame.
  void _scheduleSync({bool requestFrame = true}) {
    if (_syncScheduled) return;
    _syncScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (mounted) _sync();
    });
    if (requestFrame) SchedulerBinding.instance.ensureVisualUpdate();
  }

  void _sync() {
    final prompt = widget.controller.prompt;
    if (_route != null) {
      if (prompt == _shown) return;
      _removeRoute();
    }
    if (prompt == null || !(widget.enabled?.value ?? true)) return;

    final navigator = widget.navigatorKey.currentState;
    if (navigator == null) {
      // Try again with the next frame the app draws anyway.
      _scheduleSync(requestFrame: false);
      return;
    }
    _show(navigator, prompt);
  }

  void _show(NavigatorState navigator, AppUpdatePrompt prompt) {
    final settings = RouteSettings(
      name: AppUpdatePromptHost.routeName,
      arguments: prompt,
    );
    Widget content(BuildContext context) => PopScope(
      canPop: prompt.canPostpone,
      child: widget.builder(context, prompt, widget.controller),
    );
    final route =
        widget.routeBuilder?.call(
          navigator.context,
          prompt,
          content,
          settings,
        ) ??
        RawDialogRoute<void>(
          pageBuilder: (context, _, _) => content(context),
          barrierDismissible: prompt.canPostpone,
          barrierLabel: 'Dismiss',
          barrierColor: const Color(0x8A000000),
          settings: settings,
        );
    _route = route;
    _shown = prompt;
    unawaited(navigator.push(route).whenComplete(() => _closed(route, prompt)));
  }

  void _closed(Route<void> route, AppUpdatePrompt prompt) {
    // Routes this host removed itself were already forgotten.
    if (!identical(route, _route)) return;
    _route = null;
    _shown = null;
    if (!mounted) return;
    if (prompt.canPostpone && widget.controller.prompt == prompt) {
      widget.controller.postpone();
    }
    _scheduleSync();
  }

  void _removeRoute() {
    final route = _route;
    _route = null;
    _shown = null;
    if (route != null && route.isActive) {
      route.navigator?.removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Reports whether the route on top of a navigator allows an update prompt,
/// for [AppUpdatePromptHost.enabled].
///
/// Add it to the navigator's observers. Its [value] is true while the top
/// route is a page (not a dialog, sheet or menu) whose name is not in
/// [blockedRouteNames], such as a splash screen that replaces the whole
/// route stack.
///
/// ```dart
/// final gate = AppUpdateRouteGate(blockedRouteNames: {'/splash'});
/// MaterialApp(navigatorObservers: [gate], ...);
/// AppUpdatePromptHost(enabled: gate, ...);
/// ```
class AppUpdateRouteGate extends NavigatorObserver
    with ChangeNotifier
    implements ValueListenable<bool> {
  /// Creates a gate that also waits while a route named in
  /// [blockedRouteNames] is on top.
  AppUpdateRouteGate({this.blockedRouteNames = const {}});

  /// Route names that must not be covered by a prompt.
  final Set<String> blockedRouteNames;

  Route<dynamic>? _top;

  @override
  bool get value {
    final top = _top;
    return top is PageRoute &&
        top.isActive &&
        !blockedRouteNames.contains(top.settings.name);
  }

  void _setTop(Route<dynamic>? route) {
    _top = route;
    notifyListeners();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _setTop(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (identical(route, _top)) _setTop(previousRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (identical(route, _top)) _setTop(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (identical(oldRoute, _top)) _setTop(newRoute);
  }
}
