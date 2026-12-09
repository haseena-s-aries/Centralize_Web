import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

/// Browser client that sends/accepts cookies on cross-origin requests
/// (needed for the HttpOnly refresh cookie on /auth/*).
http.Client createCredentialedClient() => BrowserClient()..withCredentials = true;

/// Plain client for ordinary bearer-token API calls.
http.Client createPlainClient() => BrowserClient();
