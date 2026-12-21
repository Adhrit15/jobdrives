import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_web/web_only.dart' as web;
import 'package:material_ui/material_ui.dart';

const supported = true;

Widget button({
  required String clientId,
  required ValueChanged<String> onIdToken,
  required ValueChanged<Object> onError,
}) => _GoogleButton(clientId: clientId, onIdToken: onIdToken, onError: onError);

/// Google Identity Services must be initialised once per page; later screens reuse it.
Future<void>? _initialised;
String? _initialisedFor;

class _GoogleButton extends StatefulWidget {
  const _GoogleButton({required this.clientId, required this.onIdToken, required this.onError});

  final String clientId;
  final ValueChanged<String> onIdToken;
  final ValueChanged<Object> onError;

  @override
  State<_GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends State<_GoogleButton> {
  StreamSubscription<GoogleSignInAuthenticationEvent>? _sub;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    if (_initialisedFor != widget.clientId) {
      _initialisedFor = widget.clientId;
      _initialised = GoogleSignIn.instance.initialize(clientId: widget.clientId);
    }
    _initialised!.then((_) {
      if (!mounted) return;
      _sub = GoogleSignIn.instance.authenticationEvents.listen((event) {
        if (event is GoogleSignInAuthenticationEventSignIn) {
          final token = event.user.authentication.idToken;
          if (token != null) widget.onIdToken(token);
        }
      }, onError: widget.onError);
      setState(() => _ready = true);
    }, onError: widget.onError);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const SizedBox(height: 44);
    return SizedBox(
      height: 44,
      child: Center(
        child: web.renderButton(
          configuration: web.GSIButtonConfiguration(
            theme: Theme.of(context).brightness == Brightness.dark
                ? web.GSIButtonTheme.filledBlack
                : web.GSIButtonTheme.outline,
            size: web.GSIButtonSize.large,
            text: web.GSIButtonText.continueWith,
            shape: web.GSIButtonShape.pill,
            minimumWidth: 280,
          ),
        ),
      ),
    );
  }
}
