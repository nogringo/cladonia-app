import 'package:cladonia/protocol/pairing_link.dart';
import 'package:flutter_test/flutter_test.dart';

const _code = 'Zm9vYmFyYmF6cXV4cXV1eA';

void main() {
  test('the link the website shows', () {
    final link = PairingLink.parse(
      Uri.parse('cladonia://pair?code=$_code&api=https%3A%2F%2Fcladonia.net'),
    )!;
    expect(link.code, _code);
    expect(link.origin, Uri.parse('https://cladonia.net'));
  });

  test('a port is kept and a final slash dropped', () {
    final link = PairingLink.parse(
      Uri.parse(
        'cladonia://pair?code=$_code&api=https%3A%2F%2Fexample.org%3A8443%2F',
      ),
    )!;
    expect(link.origin.toString(), 'https://example.org:8443');
  });

  test('HTTP only for a local server in development', () {
    final uri = Uri.parse(
      'cladonia://pair?code=$_code&api=http%3A%2F%2F127.0.0.1%3A4180',
    );
    expect(PairingLink.parse(uri), isNull);
    expect(
      PairingLink.parse(uri, allowHttp: true)!.origin.toString(),
      'http://127.0.0.1:4180',
    );
  });

  test('other links are not pairing links', () {
    for (final link in [
      'https://cladonia.net/pair?code=$_code&api=https%3A%2F%2Fcladonia.net',
      'cladonia://open?code=$_code&api=https%3A%2F%2Fcladonia.net',
      'cladonia://pair?api=https%3A%2F%2Fcladonia.net',
      'cladonia://pair?code=short&api=https%3A%2F%2Fcladonia.net',
      'cladonia://pair?code=$_code',
      'cladonia://pair?code=$_code&api=https%3A%2F%2Fcladonia.net%2Fapi',
      'cladonia://pair?code=$_code&api=https%3A%2F%2Fuser%40cladonia.net',
      'cladonia://pair?code=$_code&api=ftp%3A%2F%2Fcladonia.net',
    ]) {
      expect(PairingLink.parse(Uri.parse(link)), isNull, reason: link);
    }
  });
}
