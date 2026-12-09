// Picks the platform implementation of [AuthStore].
export 'auth_storage_native.dart' if (dart.library.html) 'auth_storage_web.dart';
export 'auth_store.dart';
