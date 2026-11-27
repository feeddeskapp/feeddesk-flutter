import 'package:feeddesk_flutter/src/core/pii_masker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const masker = PiiMasker();
  const r = PiiMasker.redacted;

  group('PiiMasker.maskText', () {
    test('masks e-mail addresses', () {
      expect(
        masker.maskText('contact ali.veli+x@example.com now'),
        'contact $r now',
      );
    });

    test('masks card-like numbers with and without separators', () {
      expect(masker.maskText('card 4111 1111 1111 1111 ok'), 'card $r ok');
      expect(masker.maskText('card 4111-1111-1111-1111'), 'card $r');
      expect(masker.maskText('pan=4111111111111111'), 'pan=$r');
    });

    test('masks phone numbers', () {
      expect(masker.maskText('call +90 532 123 45 67'), 'call $r');
      expect(masker.maskText('tel (212) 555-1234 ext'), 'tel $r ext');
    });

    test('masks password assignments', () {
      expect(masker.maskText('password=hunter2&user=a'), 'password=$r&user=a');
      expect(masker.maskText('{"password": "s3cret"}'), '{"password": "$r"}');
      expect(masker.maskText('Pwd: abc'), 'Pwd: $r');
    });

    test('keeps dates, versions, short numbers and ids intact', () {
      const text =
          'GET /items/42 v2.3.0 at 2026-11-24T10:00:00Z took 120ms '
          'ip 192.168.100.200 build 230';
      expect(masker.maskText(text), text);
    });

    test('disabled masker returns input unchanged', () {
      const off = PiiMasker(enabled: false);
      expect(
        off.maskText('a@b.com +90 532 123 45 67'),
        'a@b.com +90 532 123 45 67',
      );
    });
  });

  group('PiiMasker structures', () {
    test('masks password keys and nested strings', () {
      final masked = masker.maskMap({
        'password': 'x',
        'userPassword': 'y',
        'nested': {
          'email': 'me@site.io',
          'list': ['4111 1111 1111 1111', 3],
        },
        'count': 5,
      });
      expect(masked['password'], r);
      expect(masked['userPassword'], r);
      final nested = masked['nested'] as Map;
      expect(nested['email'], r);
      expect(nested['list'], [r, 3]);
      expect(masked['count'], 5);
    });

    test('maskCards only touches card-like numbers', () {
      expect(
        masker.maskCards('mail a@b.com card 4111111111111111'),
        'mail a@b.com card $r',
      );
    });

    test('maskUrlQuery masks query values and drops user info', () {
      expect(
        PiiMasker.maskUrlQuery(
          'https://user:pw@api.example.com/v1/items?token=abc&page=2#frag',
        ),
        'https://api.example.com/v1/items?token=$r&page=$r',
      );
      expect(PiiMasker.maskUrlQuery('https://a.com/p'), 'https://a.com/p');
    });
  });
}
