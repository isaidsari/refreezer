import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:logging/logging.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../api/deezer.dart';
import '../api/deezer_login.dart';
import '../api/definitions.dart';
import '../settings.dart';
import '../translations.i18n.dart';
import '../utils/native.dart';
import 'elements.dart';
import 'home_screen.dart';
import 'theme/look.dart';
import 'widgets/states.dart';

class LoginWidget extends StatefulWidget {
  final Function? callback;
  const LoginWidget({required this.callback, super.key});

  @override
  _LoginWidgetState createState() => _LoginWidgetState();
}

class _LoginWidgetState extends State<LoginWidget> {
  String? _arl;
  String? _error;
  final TextEditingController _tokenController = TextEditingController();
  // For "DPAD center" key handling on remote controls
  late final FocusNode _tokenFocus = FocusNode(
    skipTraversal: true,
    descendantsAreFocusable: false,
    onKeyEvent: (node, event) {
      if (event.logicalKey == LogicalKeyboardKey.select) goARL();
      return KeyEventResult.handled;
    },
  );

  @override
  void dispose() {
    _tokenController.dispose();
    _tokenFocus.dispose();
    super.dispose();
  }

  //Initialize deezer etc
  Future _init() async {
    deezerAPI.arl = settings.arl;
    //await GetIt.I<AudioPlayerHandler>().start();

    //Pre-cache homepage
    if (!await HomePage().exists()) {
      await deezerAPI.authorize();
      settings.offlineMode = false;
      HomePage hp = await deezerAPI.homePage();
      if (hp.sections.isNotEmpty) await hp.save();
    }
  }

  //Call _init()
  void _start() async {
    if (settings.arl != null) {
      _init().then((_) {
        if (widget.callback != null) widget.callback!();
      });
    }
  }

  //Check if deezer available in current country
  void _checkAvailability() async {
    bool? available = await DeezerAPI.checkAvailability();
    if (!(available ?? false)) {
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Deezer is unavailable'.i18n),
          content: Text(
            'Deezer is unavailable in your country, ReFreezer might not work properly. Please use a VPN'
                .i18n,
          ),
          actions: [
            TextButton(
              child: Text('Continue'.i18n),
              onPressed: () {
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          ],
        ),
      );
    }
  }

  /* No idea why this is needed, seems to trigger superfluous _start() execution...
  @override
  void didUpdateWidget(LoginWidget oldWidget) {
    _start();
    super.didUpdateWidget(oldWidget);
  }*/

  @override
  void initState() {
    _start();
    _checkAvailability();
    super.initState();
  }

  void errorDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Error'.i18n),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Error logging in! Please check your token and internet connection and try again.'
                    .i18n,
              ),
              if (_error != null) Text('\n\n$_error'),
            ],
          ),
          actions: <Widget>[
            TextButton(
              child: Text('Dismiss'.i18n),
              onPressed: () {
                _error = null;
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  void _update() async {
    setState(() => {});

    //Try logging in
    try {
      deezerAPI.arl = settings.arl;
      bool resp = await deezerAPI.rawAuthorize(
        onError: (e) => setState(() => _error = e.toString()),
      );
      if (resp == false) {
        //false, not null
        int arlLength = (settings.arl ?? '').length;
        if (arlLength != 175 && arlLength != 192) {
          _error = '${(_error ?? '')}Invalid ARL length!';
        }
        setState(() => settings.arl = null);
        errorDialog();
      }
      //On error show dialog and reset to null
    } catch (e) {
      _error = e.toString();
      if (kDebugMode) {
        print('Login error: $e');
      }
      setState(() => settings.arl = null);
      errorDialog();
    }

    await settings.save();
    _start();
  }

  // ARL auth: called on "Save" click, Enter and DPAD_Center press
  void goARL() {
    _tokenFocus.unfocus();
    _tokenController.clear();
    settings.arl = _arl?.trim();
    Navigator.of(context, rootNavigator: true).pop();
    _update();
  }

  void _tokenLogin() {
    // autofocus doesn't work - it's replacement
    Future.delayed(const Duration(seconds: 1), () {
      if (mounted) _tokenFocus.requestFocus();
    });
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Enter ARL'.i18n),
        content: TextField(
          onChanged: (String s) => _arl = s,
          decoration: InputDecoration(labelText: 'Token (ARL)'.i18n),
          focusNode: _tokenFocus,
          controller: _tokenController,
          onSubmitted: (_) => goARL(),
        ),
        actions: <Widget>[
          TextButton(
            child: Text('Cancel'.i18n),
            onPressed: () => Navigator.of(context).pop(),
          ),
          FilledButton(onPressed: goARL, child: Text('Save'.i18n)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    //If arl is set, show loading
    if (settings.arl != null) {
      return const Scaffold(body: Center(child: Loading()));
    }

    final c = context.colors;
    final muted = context.texts.bodyMedium!.copyWith(color: c.onSurfaceVariant);
    const button = Size.fromHeight(54);
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .55],
            colors: [c.primaryContainer, c.surface],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: context.look.margin),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const FreezerTitle(),
                        Text(
                          'Please login using your Deezer account.'.i18n,
                          textAlign: TextAlign.center,
                          style: context.texts.bodyLarge,
                        ),
                        const SizedBox(height: 28),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: button),
                          icon: const Icon(Icons.language_rounded),
                          label: Text('Login using browser'.i18n),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (context) => LoginBrowser(_update),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        //Email login dialog
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(minimumSize: button),
                          icon: const Icon(Icons.mail_rounded),
                          label: Text('Login using email'.i18n),
                          onPressed: () => showDialog(
                            context: context,
                            builder: (context) => EmailLogin(_update),
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(minimumSize: button),
                          icon: const Icon(Icons.key_rounded),
                          label: Text('Login using token'.i18n),
                          onPressed: _tokenLogin,
                        ),
                        const SizedBox(height: 32),
                        Text(
                          "If you don't have account, you can register on deezer.com for free."
                              .i18n,
                          textAlign: TextAlign.center,
                          style: muted,
                        ),
                        TextButton(
                          child: Text('Open in browser'.i18n),
                          onPressed: () => launchUrlString(
                            'https://deezer.com/register',
                            mode: LaunchMode.externalApplication,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          "By using this app, you don't agree with the Deezer ToS"
                              .i18n,
                          textAlign: TextAlign.center,
                          style: muted.copyWith(fontSize: 12),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LoginBrowser extends StatefulWidget {
  final Function updateParent;
  const LoginBrowser(this.updateParent, {super.key});

  @override
  _LoginBrowserState createState() => _LoginBrowserState();
}

class _LoginBrowserState extends State<LoginBrowser> {
  late final WebViewController _controller;
  Timer? _cookieCheck;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (_handleArl(request.url)) return NavigationDecision.prevent;
            return NavigationDecision.navigate;
          },
          onPageStarted: _onPageStarted,
        ),
      )
      ..loadRequest(Uri.parse('https://deezer.com/login'));
    //Deezer keeps the ARL in a cookie as soon as the login is done
    _cookieCheck = Timer.periodic(const Duration(seconds: 1), (_) => _checkCookies());
  }

  @override
  void dispose() {
    _cookieCheck?.cancel();
    super.dispose();
  }

  Future<void> _checkCookies() async {
    try {
      final arl = arlFromCookies(await Native.webCookies('https://www.deezer.com/'));
      if (arl != null && mounted) _finish(arl);
    } catch (e) {
      //The app link is still there as another way
      Logger.root.warning('Unable to read login cookies: $e');
      _cookieCheck?.cancel();
    }
  }

  void _onPageStarted(String url) {
    if (_handleArl(url)) return;
    //Logged in, ask Deezer to open its app: that link carries the ARL too
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.scheme.startsWith('http')) return;
    if (!uri.path.contains('/login') && !uri.path.contains('/register')) {
      _controller.runJavaScript('window.location.href = "/open_app"');
    }
  }

  //Parse arl from url, true if the url was the app link
  bool _handleArl(String url) {
    final arl = arlFromAppLink(url);
    if (arl == null) return false;
    _finish(arl);
    return true;
  }

  void _finish(String arl) {
    if (_done) return;
    _done = true;
    _cookieCheck?.cancel();
    settings.arl = arl;
    // Clear cookies for next login after logout
    WebViewCookieManager().clearCookies();
    Navigator.of(context).pop();
    widget.updateParent();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: FreezerAppBar('Login using browser'.i18n),
      body: SafeArea(top: false, child: WebViewWidget(controller: _controller)),
    );
  }
}

/// ARL from the cookies of deezer.com, null if not logged in
String? arlFromCookies(String? cookies) {
  for (final cookie in (cookies ?? '').split(';')) {
    final at = cookie.indexOf('=');
    if (at < 0 || cookie.substring(0, at).trim() != 'arl') continue;
    final value = cookie.substring(at + 1).trim();
    //Deleted ones may stay behind empty
    if (value.length > 20) return value;
  }
  return null;
}

/// ARL from the link Deezer opens its own app with, null for any other url
String? arlFromAppLink(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'intent' || !DeezerAPI.shareHosts.contains(uri.host)) {
    return null;
  }
  try {
    //Actual url is in `link` query parameter (`dest` in newer links)
    final link = uri.queryParameters['link'] ?? uri.queryParameters['dest'];
    if (link == null) return uri.queryParameters['arl'];
    return Uri.parse(link).queryParameters['arl'];
  } catch (e) {
    Logger.root.severe('Error loading ARL from browser login: $e');
    return null;
  }
}

class EmailLogin extends StatefulWidget {
  final Function callback;
  const EmailLogin(this.callback, {super.key});

  @override
  _EmailLoginState createState() => _EmailLoginState();
}

class _EmailLoginState extends State<EmailLogin> {
  String? _email;
  String? _password;
  bool _loading = false;

  Future _login() async {
    setState(() => _loading = true);
    //Try logging in
    String? arl;
    String? exception;
    try {
      arl = await DeezerLogin.getArlByEmailAndPassword(_email!, _password!);
    } on DeezerLoginException catch (dle) {
      exception = dle.toString();
    } catch (e, st) {
      exception = e.toString();
      if (kDebugMode) {
        print(e);
        print(st);
      }
    }
    setState(() => _loading = false);
    settings.arl = arl;
    if (mounted) Navigator.of(context).pop();

    if (exception == null) {
      //Success
      widget.callback();
      return;
    } else if (mounted) {
      //Error
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Error logging in!'.i18n),
          content: Text(
            'Error logging in using email, please check your credentials.\n\nError: ${exception!}',
          ),
          actions: [
            TextButton(
              child: Text('Dismiss'.i18n),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Email Login'.i18n),
      scrollable: true,
      content: _loading
          ? const Loading(compact: true)
          : AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  TextField(
                    decoration: InputDecoration(labelText: 'Email'.i18n),
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    onChanged: (s) => _email = s,
                  ),
                  TextField(
                    obscureText: true,
                    decoration: InputDecoration(labelText: 'Password'.i18n),
                    autofillHints: const [AutofillHints.password],
                    onChanged: (s) => _password = s,
                  ),
                ],
              ),
            ),
      actions: [
        if (!_loading)
          FilledButton(
            child: Text('Login'.i18n),
            onPressed: () async {
              if (_email != null && _password != null) {
                await _login();
              } else {
                Fluttertoast.showToast(
                  msg: 'Missing email or password!'.i18n,
                  gravity: ToastGravity.BOTTOM,
                  toastLength: Toast.LENGTH_SHORT,
                );
              }
            },
          ),
      ],
    );
  }
}
