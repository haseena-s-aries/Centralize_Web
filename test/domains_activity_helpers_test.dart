import 'package:flutter_test/flutter_test.dart';
import 'package:centraliseapp/dashboard/software_domains_view.dart';

void main() {
  test('domain URL validation', () {
    expect(validateDomainUrl(''), isNotNull);
    expect(validateDomainUrl('not a url'), isNotNull);
    expect(validateDomainUrl('ftp://x.com'), isNotNull);
    expect(validateDomainUrl('https://user:pw@x.com'), isNotNull);
    expect(validateDomainUrl('example'), isNotNull);
    expect(validateDomainUrl('https://app.example.com'), isNull);
    expect(validateDomainUrl('app.example.com/path'), isNull);
  });
}
