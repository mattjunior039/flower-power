import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flower_power/services/extension_check.dart';

void main() {
  // Real messages from installed extensions and the extension server.
  final cases = <String, ExtensionIssue>{
    'Select library in extension settings \n\n\nstatusCode: 500':
        ExtensionIssue.needsSetup,
    'Addons must be manually added if not logged in \n\n\nstatusCode: 500':
        ExtensionIssue.needsSetup,
    'Failed to bypass Cloudflare.\n\n\nYou can try to bypass it manually in the webview \n\n\nstatusCode: 403':
        ExtensionIssue.cloudflare,
    'ClientException with SocketException: Connection refused (OS Error: Connection refused, errno = 61), address = 127.0.0.1, port = 51234':
        ExtensionIssue.serverDown,
    'HTTP error 522 \n\n\nstatusCode: 522': ExtensionIssue.siteDown,
    'ClientException with SocketException: Failed host lookup: \'example.invalid\'':
        ExtensionIssue.siteDown,
    'timeout after 45s': ExtensionIssue.timeout,
    "SyntaxError: unexpected token: '<'\n    at <input>:1:1\n    at parse (native)":
        ExtensionIssue.broken,
    'canceled due to java.lang.VerifyError: Bad type on operand stack':
        ExtensionIssue.broken,
    'eu/kanade/tachiyomi/animesource/model/HttpServer \n\n\nstatusCode: 500':
        ExtensionIssue.broken,
  };

  cases.forEach((message, expected) {
    test('${expected.name}: ${message.split('\n').first}', () {
      expect(classifyExtensionError(message), expected);
    });
  });

  test('a missing zstd library is recognised', () {
    expect(
      isMissingZstdError(
        'canceled due to java.lang.NoClassDefFoundError: Could not initialize class com.github.luben.zstd.ZstdInputStreamNoFinalizer',
      ),
      isTrue,
    );
    expect(
      isMissingZstdError('java.lang.NoClassDefFoundError: okhttp3/Foo'),
      isFalse,
    );
  });

  test('a TimeoutException is a timeout', () {
    expect(
      classifyExtensionError(TimeoutException('x')),
      ExtensionIssue.timeout,
    );
  });
}
