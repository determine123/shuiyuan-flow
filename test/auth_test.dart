import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/api.dart';
import 'package:pointycastle/asymmetric/api.dart';
import 'package:pointycastle/asymmetric/pkcs1.dart';
import 'package:pointycastle/asymmetric/rsa.dart';
import 'package:shuiyuan_flow/forum_api.dart';
import 'package:shuiyuan_flow/shuiyuan_auth.dart';

/// 校验输出为合法 SPKI DER（SEQUENCE + rsaEncryption OID + BIT STRING）。
void _assertValidSpkiPem(String pem) {
  expect(pem, contains('-----BEGIN PUBLIC KEY-----'));
  expect(pem, contains('-----END PUBLIC KEY-----'));
  final body = pem
      .replaceAll('-----BEGIN PUBLIC KEY-----', '')
      .replaceAll('-----END PUBLIC KEY-----', '')
      .replaceAll(RegExp(r'\s+'), '');
  final spki = base64.decode(body);
  expect(spki[0], 0x30);
  expect(
    spki,
    containsAll([0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01]),
  );
  expect(spki, contains(0x03));
}

String _encrypt(String payload, ShuiyuanAuthSession session) {
  final cipher = PKCS1Encoding(RSAEngine())
    ..init(true, PublicKeyParameter<RSAPublicKey>(session.publicKey));
  return base64.encode(cipher.process(utf8.encode(payload)));
}

void main() {
  test('RSA 授权参数与密文解密往返一致', () {
    final session = ShuiyuanAuthSession.create();
    final uri = session.authorizeUri();
    expect(uri.host, 'shuiyuan.sjtu.edu.cn');
    expect(uri.path, '/user-api-key/new');
    expect(uri.queryParameters['scopes'], 'read,write');
    expect(uri.queryParameters['client_id']?.length, 32);
    expect(uri.queryParameters['nonce']?.length, 32);
    _assertValidSpkiPem(uri.queryParameters['public_key']!);

    final cipher = _encrypt(
      jsonEncode({'key': 'test-api-key', 'nonce': uri.queryParameters['nonce']}),
      session,
    );
    expect(session.decryptKey(cipher), 'test-api-key');
  });

  test('nonce 不匹配与损坏密文给出明确错误', () {
    final session = ShuiyuanAuthSession.create();
    final wrongNonce = _encrypt(
      jsonEncode({'key': 'k', 'nonce': 'wrong'}),
      session,
    );
    expect(() => session.decryptKey(wrongNonce), throwsA(isA<ForumException>()));
    expect(
      () => session.decryptKey('not-base64!!!'),
      throwsA(isA<ForumException>()),
    );
  });
}
