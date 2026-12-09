import 'package:http/http.dart' as http;

/// Native clients have no cookie jar to configure; refresh tokens travel in
/// the request body instead.
http.Client createCredentialedClient() => http.Client();

http.Client createPlainClient() => http.Client();
