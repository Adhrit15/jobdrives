import 'package:material_ui/material_ui.dart';

import 'google_button_stub.dart' if (dart.library.js_interop) 'google_button_web.dart' as impl;

/// "Sign in with Google" (D-71). On the web this is Google's own button; [onIdToken] gets the
/// ID token the server checks. Elsewhere (the Android app for now) nothing is shown.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key, required this.clientId, required this.onIdToken, required this.onError});

  final String clientId;
  final ValueChanged<String> onIdToken;
  final ValueChanged<Object> onError;

  static bool get supported => impl.supported;

  @override
  Widget build(BuildContext context) => impl.button(clientId: clientId, onIdToken: onIdToken, onError: onError);
}
