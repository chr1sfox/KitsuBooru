import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../l10n/generated/app_localizations.dart';
import 'site_verification_outcome.dart';
import 'site_verification_page.dart';
import 'site_web_session_store.dart';

/// A visible manual browser. All injected JavaScript only reads public DOM.
class SiteVerificationBottomSheet extends StatefulWidget {
  const SiteVerificationBottomSheet(
      {super.key,
      required this.targetUrl,
      required this.expectedHost,
      required this.store,
      required this.channel});

  final String targetUrl;
  final String expectedHost;
  final SiteWebSessionStore store;
  final MethodChannel channel;

  static Future<SiteVerificationOutcome?> show(BuildContext context,
          {required String targetUrl,
          required String expectedHost,
          required SiteWebSessionStore store,
          required MethodChannel channel}) =>
      showModalBottomSheet<SiteVerificationOutcome>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          enableDrag: false,
          isDismissible: false,
          showDragHandle: false,
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
          clipBehavior: Clip.antiAlias,
          builder: (_) => SiteVerificationBottomSheet(
              targetUrl: targetUrl,
              expectedHost: expectedHost,
              store: store,
              channel: channel));

  @override
  State<SiteVerificationBottomSheet> createState() =>
      _SiteVerificationBottomSheetState();
}

class _SiteVerificationBottomSheetState
    extends State<SiteVerificationBottomSheet> {
  static const _inspectionTimeout = Duration(milliseconds: 1500);
  static const _platformTimeout = Duration(seconds: 2);
  WebViewController? _controller;
  Timer? _timer;
  late final Future<void> _startup;
  bool _ready = false;
  bool _finishing = false;
  bool _checking = false;
  bool _canPop = false;
  bool _failed = false;
  int _progress = 0;
  int _generation = 0;
  Completer<void>? _blankLoaded;

  @override
  void initState() {
    super.initState();
    _startup = _initialize();
  }

  Future<void> _initialize() async {
    try {
      final controller = _controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.enableZoom(true);
      await controller.setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (request) {
          if (_finishing) {
            return request.url == 'about:blank'
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          }
          // Subresources load natively; only main-frame navigation is scoped.
          return !request.isMainFrame ||
                  isVerificationNavigationAllowed(
                      request.url, widget.expectedHost)
              ? NavigationDecision.navigate
              : NavigationDecision.prevent;
        },
        onPageStarted: (_) {
          _generation++;
          if (mounted && !_finishing) setState(() => _progress = 0);
        },
        onProgress: (progress) {
          if (mounted && !_finishing) setState(() => _progress = progress);
        },
        onPageFinished: (url) {
          if (url == 'about:blank' && _blankLoaded?.isCompleted == false) {
            _blankLoaded!.complete();
          }
          unawaited(_checkCompleted());
        },
      ));
      final platform = controller.platform;
      if (platform is AndroidWebViewController) {
        await platform.setAllowFileAccess(false);
        await platform.setAllowContentAccess(false);
        // Android defaults to NEVER_ALLOW mixed content for our target SDK;
        // network_security_config also forbids all cleartext traffic.
        final cookies = WebViewCookieManager().platform;
        if (cookies is AndroidWebViewCookieManager) {
          await cookies.setAcceptThirdPartyCookies(platform, true);
        }
      }
      await widget.channel
          .invokeMethod<void>('clearWebCookies')
          .timeout(_platformTimeout);
      await controller.clearCache();
      if (!mounted || _finishing) return;
      _ready = true;
      await controller.loadRequest(Uri.parse(widget.targetUrl));
      _startTimer();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted && !_finishing) setState(() => _failed = true);
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (!mounted || _finishing) return;
    _timer = Timer.periodic(
        const Duration(milliseconds: 700), (_) => unawaited(_checkCompleted()));
  }

  Future<SiteVerificationPage?> _inspect() async {
    try {
      final raw = await _controller!
          .runJavaScriptReturningResult(siteVerificationInspectionScript)
          .timeout(_inspectionTimeout);
      return SiteVerificationPage.decode(raw);
    } catch (_) {
      return null; // Optional metadata must never prevent manual completion.
    }
  }

  Future<void> _checkCompleted() async {
    if (!mounted || !_ready || _finishing || _checking) return;
    _checking = true;
    final generation = _generation;
    try {
      final page = await _inspect();
      if (!mounted || _finishing || generation != _generation) return;
      if (page != null &&
          page.hasSidebar &&
          !page.isChallenge &&
          isVerificationSiteUrl(page.url, widget.expectedHost)) {
        await _finish(true, page: page);
      }
    } finally {
      _checking = false;
    }
  }

  Future<String?> _userAgent() async {
    try {
      final agent = await _controller?.getUserAgent().timeout(_platformTimeout);
      if (agent != null &&
          SiteWebSession(cookie: '', userAgent: agent).isValid) {
        return agent;
      }
    } catch (_) {/* Fall back to the same OS WebView identity. */}
    return widget.store
        .getDefaultUserAgent(channel: widget.channel)
        .timeout(_platformTimeout, onTimeout: () => null);
  }

  Future<void> _scrub() async {
    final controller = _controller;
    if (controller != null) {
      // Stop the document first so it cannot repopulate the cleared cookie jar.
      try {
        await controller
            .setJavaScriptMode(JavaScriptMode.disabled)
            .timeout(_platformTimeout);
        _blankLoaded = Completer<void>();
        await controller
            .loadRequest(Uri.parse('about:blank'))
            .timeout(_platformTimeout);
        await _blankLoaded!.future.timeout(_inspectionTimeout);
      } catch (_) {/* Clear storage even when the WebView is unresponsive. */}
      try {
        await controller.clearCache().timeout(_platformTimeout);
        await controller.clearLocalStorage().timeout(_platformTimeout);
      } catch (_) {/* Native WebStorage cleanup below is authoritative. */}
    }
    await widget.channel
        .invokeMethod<void>('clearWebCookies')
        .timeout(_platformTimeout);
  }

  Future<void> _finish(bool verified, {SiteVerificationPage? page}) async {
    if (_finishing) return;
    setState(() {
      _finishing = true;
      _failed = false;
    });
    _timer?.cancel();
    try {
      await _startup.timeout(_platformTimeout, onTimeout: () {});
      SiteWebSession? session;
      var metadata = const SiteVerificationResult();
      if (verified) {
        final generation = _generation;
        page ??= await _inspect();
        if (generation == _generation) {
          metadata = page?.metadataFor(widget.targetUrl, widget.expectedHost) ??
              const SiteVerificationResult();
        }
        String? current;
        try {
          current = await _controller?.currentUrl().timeout(_platformTimeout);
        } catch (_) {/* Root and target still capture HttpOnly clearance. */}
        final site = widget.expectedHost.replaceFirst(RegExp(r'^www\.'), '');
        final urls = <String>{
          'https://${widget.expectedHost}/', widget.targetUrl,
          // Never merge challenge-host or other subdomain cookies into the
          // saved bare/www session, even though navigation there is allowed.
          if (current != null &&
              isVerificationSiteUrl(current, widget.expectedHost) &&
              {site, 'www.$site'}.contains(Uri.parse(current).host))
            current,
        };
        final cookie = await widget.channel.invokeMethod<String>(
            'getCookies', {'urls': urls.toList()}).timeout(_platformTimeout);
        final agent = await _userAgent();
        session = SiteWebSession(cookie: cookie ?? '', userAgent: agent ?? '');
        if (!session.isValid) throw StateError('Browser identity unavailable');
      }
      await _scrub();
      if (session != null) {
        await widget.store.saveSession(widget.expectedHost, session);
      }
      if (!mounted) return;
      setState(() => _canPop = true);
      // PopScope must rebuild before the programmatic pop is accepted.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      Navigator.of(context).pop(SiteVerificationOutcome(
          verified: verified,
          pageTagCategories: metadata.pageTagCategories,
          pageRating: metadata.pageRating));
    } catch (_) {
      try {
        await _scrub();
      } catch (_) {/* Never expose platform payloads. */}
      if (mounted) {
        setState(() {
          _finishing = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _reload() async {
    if (_finishing || _controller == null) return;
    setState(() {
      _failed = false;
      _progress = 0;
      _generation++;
    });
    try {
      await _controller!.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _controller!.loadRequest(Uri.parse(widget.targetUrl));
      _ready = true;
      _startTimer();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!_canPop) {
      _finishing = true;
      // Parent-route removal is also scrubbed; normal actions await cleanup.
      unawaited(_scrub().catchError((Object _) {}));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return PopScope<SiteVerificationOutcome>(
      canPop: _canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_finish(false));
      },
      child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .88,
          child: ColoredBox(
              color: theme.colorScheme.surface,
              child: Column(children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    child: Row(children: [
                      Icon(Icons.verified_user_outlined,
                          color: theme.colorScheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(widget.expectedHost,
                              style: theme.textTheme.titleMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                      IconButton(
                          tooltip: l.actionClose,
                          onPressed: _finishing ? null : () => _finish(false),
                          icon: const Icon(Icons.close)),
                    ])),
                SizedBox(
                    height: 2,
                    child: _progress < 100 && !_failed
                        ? LinearProgressIndicator(
                            value: _progress == 0 ? null : _progress / 100)
                        : null),
                if (_failed)
                  Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(l.viewerVerificationError,
                          style: TextStyle(color: theme.colorScheme.error))),
                Expanded(
                    child: _controller != null && _ready
                        ? AbsorbPointer(
                            absorbing: _finishing,
                            child: WebViewWidget(
                                controller: _controller!,
                                gestureRecognizers: {
                                  Factory<VerticalDragGestureRecognizer>(
                                      () => VerticalDragGestureRecognizer()),
                                }))
                        : const SizedBox.expand()),
                const Divider(height: 1),
                SafeArea(
                    top: false,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        child: Row(children: [
                          OutlinedButton.icon(
                              onPressed: _finishing ? null : _reload,
                              icon: const Icon(Icons.refresh),
                              label: Text(l.viewerVerificationReload)),
                          const Spacer(),
                          TextButton(
                              onPressed:
                                  _finishing ? null : () => _finish(false),
                              child: Text(l.actionCancel)),
                          const SizedBox(width: 8),
                          FilledButton(
                              onPressed:
                                  _finishing ? null : () => _finish(true),
                              child: _finishing
                                  ? const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : Text(l.viewerVerificationDone)),
                        ]))),
              ]))),
    );
  }
}
