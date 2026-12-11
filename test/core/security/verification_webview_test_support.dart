import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

class VerificationWebViewPlatform extends WebViewPlatform {
  final events = <String>[];
  late VerificationWebViewController controller;
  late VerificationNavigationDelegate navigation;
  PlatformWebViewWidgetCreationParams? widgetParams;

  @override
  PlatformWebViewController createPlatformWebViewController(
          PlatformWebViewControllerCreationParams params) =>
      controller = VerificationWebViewController(params, this);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
          PlatformNavigationDelegateCreationParams params) =>
      navigation = VerificationNavigationDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
      PlatformWebViewWidgetCreationParams params) {
    widgetParams = params;
    return _Widget(params);
  }
}

class VerificationWebViewController extends PlatformWebViewController {
  VerificationWebViewController(super.params, this.owner)
      : super.implementation();
  final VerificationWebViewPlatform owner;
  final loads = <String>[];
  String? url;
  String? userAgent = 'Synthetic exact WebView/42';
  Future<Object> Function()? inspect;
  Map<String, Object?> page = {'sidebar': false, 'isChallenge': true};

  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {
    owner.events.add('js:${mode.name}');
  }

  @override
  Future<void> enableZoom(bool enabled) async {}
  @override
  Future<void> setPlatformNavigationDelegate(
      PlatformNavigationDelegate handler) async {}
  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    url = params.uri.toString();
    loads.add(url!);
    owner.events.add('load:$url');
    owner.navigation.started?.call(url!);
    if (url == 'about:blank') owner.navigation.finished?.call(url!);
  }

  @override
  Future<String?> currentUrl() async => url;
  @override
  Future<String?> getUserAgent() async => userAgent;
  @override
  Future<void> clearCache() async {
    owner.events.add('cache:clear');
  }

  @override
  Future<void> clearLocalStorage() async {
    owner.events.add('storage:clear');
  }

  @override
  Future<Object> runJavaScriptReturningResult(String script) =>
      inspect?.call() ?? Future.value(jsonEncode({'url': url, ...page}));
}

class VerificationNavigationDelegate extends PlatformNavigationDelegate {
  VerificationNavigationDelegate(super.params) : super.implementation();
  NavigationRequestCallback? request;
  PageEventCallback? started;
  PageEventCallback? finished;
  ProgressCallback? progress;
  @override
  Future<void> setOnNavigationRequest(
      NavigationRequestCallback callback) async {
    request = callback;
  }

  @override
  Future<void> setOnPageStarted(PageEventCallback callback) async {
    started = callback;
  }

  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async {
    finished = callback;
  }

  @override
  Future<void> setOnProgress(ProgressCallback callback) async {
    progress = callback;
  }
}

class _Widget extends PlatformWebViewWidget {
  _Widget(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
