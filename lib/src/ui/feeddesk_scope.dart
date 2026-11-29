import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/navigation.dart';
import '../feeddesk.dart';
import '../feeddesk_client.dart';
import '../i18n/feeddesk_strings.dart';
import 'common/sheet_context.dart';
import 'feeddesk_launcher.dart';
import 'home/feeddesk_home.dart';
import 'inbox/inbox_banner.dart';
import 'feeddesk_theme.dart';
import 'screenshot.dart';

typedef ScreenshotCapture =
    Future<ScreenshotState> Function(RenderRepaintBoundary? boundary);

class FeedDeskScope extends StatefulWidget {
  const FeedDeskScope({
    super.key,
    required this.child,
    this.showLauncher,
    this.client,
    this.screenshotCapture,
    this.showInboxBanner = true,
  });

  final Widget child;
  final bool? showLauncher;
  final FeedDeskClient? client;
  final ScreenshotCapture? screenshotCapture;
  final bool showInboxBanner;

  @override
  State<FeedDeskScope> createState() => _FeedDeskScopeState();
}

class _FeedDeskScopeState extends State<FeedDeskScope>
    with WidgetsBindingObserver
    implements FeedDeskPresenter {
  final GlobalKey _boundaryKey = GlobalKey(debugLabel: 'feeddesk.boundary');
  final ValueNotifier<ScreenshotState> _screenshot = ValueNotifier(
    const ScreenshotState.idle(),
  );
  final ValueNotifier<FeedDeskRoute> _route = ValueNotifier(
    const FeedDeskRoute(),
  );
  FeedDeskClient? _client;
  bool _open = false;
  int _session = 0;

  @override
  bool get isPresenting => _open;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FeedDesk.clientListenable.addListener(_onClientChanged);
    _bind(widget.client ?? FeedDesk.maybeClient);
  }

  @override
  void didUpdateWidget(FeedDeskScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      _bind(widget.client ?? FeedDesk.maybeClient);
    }
  }

  void _onClientChanged() {
    if (widget.client == null) _bind(FeedDesk.maybeClient);
  }

  void _bind(FeedDeskClient? client) {
    if (identical(client, _client)) return;
    _client?.detachPresenter(this);
    _client?.removeListener(_onClientNotified);
    _client = client;
    client?.attachPresenter(this);
    client?.addListener(_onClientNotified);
    if (mounted) setState(() {});
  }

  void _onClientNotified() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _client?.onAppResumed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FeedDesk.clientListenable.removeListener(_onClientChanged);
    _client?.detachPresenter(this);
    _client?.removeListener(_onClientNotified);
    _screenshot.dispose();
    _route.dispose();
    super.dispose();
  }

  @override
  void present(FeedDeskRoute route) {
    if (!mounted) return;
    if (_open) {
      _route.value = route;
      return;
    }
    final session = ++_session;
    _screenshot.value = const ScreenshotState.capturing();
    _route.value = route;
    setState(() => _open = true);
    final boundary =
        _boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    final capture = widget.screenshotCapture ?? ScreenshotCapturer.capture;
    unawaited(
      capture(boundary).then((state) {
        if (mounted && session == _session) _screenshot.value = state;
      }),
    );
  }

  @override
  void dismiss() {
    if (!_open || !mounted) return;
    setState(() => _open = false);
    _session++;
    _screenshot.value = const ScreenshotState.idle();
  }

  @override
  Widget build(BuildContext context) {
    final client = _client;
    final launcherVisible =
        client != null &&
        !_open &&
        (widget.showLauncher ?? client.showLauncher);
    return Directionality(
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(key: _boundaryKey, child: widget.child),
          if (launcherVisible)
            _LauncherOverlay(
              position: client.launcherPosition,
              child: const FeedDeskLauncher(),
            ),
          if (client != null && !_open && widget.showInboxBanner)
            FeedDeskInboxBanner(client: client),
          if (_open && client != null)
            FeedDeskPanel(
              key: ValueKey(_session),
              client: client,
              screenshot: _screenshot,
              route: _route,
              onClose: dismiss,
            ),
        ],
      ),
    );
  }
}

class _LauncherOverlay extends StatelessWidget {
  const _LauncherOverlay({required this.position, required this.child});

  final String position;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media =
        MediaQuery.maybeOf(context) ??
        MediaQueryData.fromView(View.of(context));
    final left = position.contains('left');
    final top = position.contains('top');
    return Positioned(
      left: left ? media.padding.left + 16 : null,
      right: left ? null : media.padding.right + 16,
      top: top ? media.padding.top + 16 : null,
      bottom: top ? null : media.padding.bottom + 16,
      child: child,
    );
  }
}

class FeedDeskPanel extends StatefulWidget {
  const FeedDeskPanel({
    super.key,
    required this.client,
    required this.screenshot,
    required this.onClose,
    required this.route,
  });

  final FeedDeskClient client;
  final ValueNotifier<ScreenshotState> screenshot;
  final VoidCallback onClose;
  final ValueListenable<FeedDeskRoute> route;

  @override
  State<FeedDeskPanel> createState() => _FeedDeskPanelState();
}

class _FeedDeskPanelState extends State<FeedDeskPanel>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  final FeedDeskBackController _back = FeedDeskBackController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    final navigator = _navigator.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    } else if (!_back.handleBack()) {
      widget.onClose();
    }
    return true;
  }

  Locale _materialLocale(FeedDeskStrings strings) {
    final parts = strings.locale.split('-');
    final locale = parts.length > 1
        ? Locale.fromSubtags(languageCode: parts[0], scriptCode: parts[1])
        : Locale(parts[0]);
    if (GlobalMaterialLocalizations.delegate.isSupported(locale)) return locale;
    return const Locale('en');
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery.fromView(
      view: View.of(context),
      child: Builder(builder: _buildPanel),
    );
  }

  Widget _buildPanel(BuildContext context) {
    final client = widget.client;
    final strings = client.strings;
    final brightness = FeedDeskThemeBuilder.brightnessFor(
      client.themeMode,
      MediaQuery.platformBrightnessOf(context),
    );
    final theme = FeedDeskThemeBuilder.forClient(client, brightness);
    final direction = strings.isRtl ? TextDirection.rtl : TextDirection.ltr;

    return Localizations(
      locale: _materialLocale(strings),
      delegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      child: Directionality(
        textDirection: direction,
        child: Theme(
          data: theme,
          child: DefaultTextEditingShortcuts(
            child: Navigator(
              key: _navigator,
              onGenerateRoute: (_) => PageRouteBuilder<void>(
                opaque: false,
                pageBuilder: (context, animation, _) => _Sheet(
                  animation: animation,
                  onClose: widget.onClose,
                  child: FeedDeskSheetContext(
                    client: client,
                    strings: strings,
                    onClose: widget.onClose,
                    back: _back,
                    screenshot: widget.screenshot,
                    child: FeedDeskHome(route: widget.route),
                  ),
                ),
                transitionDuration: const Duration(milliseconds: 260),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.animation,
    required this.onClose,
    required this.child,
  });

  final Animation<double> animation;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
    );
    final strings = MaterialLocalizations.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: FadeTransition(
            opacity: curved,
            child: Semantics(
              label: strings.modalBarrierDismissLabel,
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClose,
                child: const ColoredBox(color: Color(0x8A000000)),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(curved),
            child: Padding(
              padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 600,
                  maxHeight:
                      (media.size.height - media.viewInsets.bottom) * 0.92,
                ),
                child: Material(
                  color: theme.colorScheme.surface,
                  elevation: 8,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      top: FeedDeskShape.of(context).radius(24),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SafeArea(
                    top: false,
                    child: Semantics(
                      scopesRoute: true,
                      namesRoute: true,
                      explicitChildNodes: true,
                      label: strings.dialogLabel,
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
