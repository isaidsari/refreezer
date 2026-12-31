import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refreezer/settings.dart';
import 'package:refreezer/ui/login_screen.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'fakes.dart';

/// Web view that only remembers what the app asked it to do
class FakeWebView extends WebViewPlatform {
  FakeNavigation? navigation;
  Uri? opened;
  final scripts = <String>[];
  int cleared = 0;

  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) =>
      FakeController(params, this);
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) =>
      navigation = FakeNavigation(params);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) => FakeWidget(params);
  @override
  PlatformWebViewCookieManager createPlatformCookieManager(PlatformWebViewCookieManagerCreationParams params) =>
      FakeCookies(params, this);
}

class FakeController extends PlatformWebViewController {
  final FakeWebView web;
  FakeController(super.params, this.web) : super.implementation();
  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async {}
  @override
  Future<void> loadRequest(LoadRequestParams params) async => web.opened = params.uri;
  @override
  Future<void> runJavaScript(String javaScript) async => web.scripts.add(javaScript);
}

class FakeNavigation extends PlatformNavigationDelegate {
  NavigationRequestCallback? request;
  PageEventCallback? started;
  FakeNavigation(super.params) : super.implementation();
  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback callback) async => request = callback;
  @override
  Future<void> setOnPageStarted(PageEventCallback callback) async => started = callback;
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class FakeWidget extends PlatformWebViewWidget {
  FakeWidget(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const Text('web page');
}

class FakeCookies extends PlatformWebViewCookieManager {
  final FakeWebView web;
  FakeCookies(super.params, this.web) : super.implementation();
  @override
  Future<bool> clearCookies() async {
    web.cleared++;
    return true;
  }
}

void main() {
  late FakeWebView web;
  String? cookies;
  final arl = 'c3' * 96;

  Future<int Function()> open(WidgetTester t, {bool cookiesWork = true}) async {
    setupFakes(t);
    settings.arl = null;
    WebViewPlatform.instance = web = FakeWebView();
    cookies = 'sid=fr1';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('r.r.refreezer/system'), (c) async {
      expect(c.method, 'webCookies');
      if (!cookiesWork) throw PlatformException(code: 'x');
      return cookies;
    });
    int logins = 0;
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => LoginBrowser(() => logins++))),
                child: const Text('open')))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('web page'), findsOneWidget);
    expect(web.opened.toString(), 'https://deezer.com/login');
    return () => logins;
  }

  testWidgets('the cookie of a finished login is enough', (t) async {
    final logins = await open(t);
    await t.pump(const Duration(seconds: 3));
    expect(settings.arl, null);
    expect(logins(), 0);

    cookies = 'sid=fr1; arl=$arl';
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(settings.arl, arl);
    expect(logins(), 1);
    expect(find.text('web page'), findsNothing);
    expect(web.cleared, 1);
    //No timer left behind
    await t.pump(const Duration(seconds: 5));
    expect(logins(), 1);
  });

  testWidgets('the app link works without cookies', (t) async {
    final logins = await open(t, cookiesWork: false);
    await t.pump(const Duration(seconds: 2));
    web.navigation!.started!('https://www.deezer.com/tr/');
    expect(web.scripts.single, contains('/open_app'));
    final link = Uri.encodeComponent('https://www.deezer.com/?arl=$arl');
    final decision = await web.navigation!.request!(NavigationRequest(
        url: 'intent://link.deezer.com/?dest=$link#Intent;scheme=https;end', isMainFrame: true));
    expect(decision, NavigationDecision.prevent);
    await t.pumpAndSettle();
    expect(settings.arl, arl);
    expect(logins(), 1);
  });
}
