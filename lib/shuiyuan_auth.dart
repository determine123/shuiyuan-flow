import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/api.dart';
import 'package:pointycastle/asymmetric/api.dart';
import 'package:pointycastle/asymmetric/pkcs1.dart';
import 'package:pointycastle/asymmetric/rsa.dart';
import 'package:pointycastle/key_generators/api.dart';
import 'package:pointycastle/key_generators/rsa_key_generator.dart';
import 'package:pointycastle/random/fortuna_random.dart';

import 'forum_api.dart';

/// Dela 实测的水源社区 Discourse User API Key 授权协议：
/// 本机生成 RSA-2048 密钥对与随机 nonce，浏览器打开授权页；
/// 站点加密返回 {"key":"...","nonce":"..."}，仅在本机解密并校验 nonce。
/// 私钥只留在内存中，不落盘；最终密钥写入系统安全存储。
class ShuiyuanAuthSession {
  final String clientId;
  final String nonce;
  final RSAPrivateKey _privateKey;
  final RSAPublicKey _publicKey;

  ShuiyuanAuthSession._(this.clientId, this.nonce, this._publicKey, this._privateKey);

  static ShuiyuanAuthSession create() {
    final random = Random.secure();
    String hex(int length) => List<int>.generate(length, (_) => random.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final seed = Uint8List.fromList(
      List<int>.generate(32, (_) => random.nextInt(256)),
    );
    final rng = FortunaRandom()..seed(KeyParameter(seed));
    final generator = RSAKeyGenerator()
      ..init(
        ParametersWithRandom<RSAKeyGeneratorParameters>(
          RSAKeyGeneratorParameters(BigInt.parse('65537'), 2048, 64),
          rng,
        ),
      );
    final pair = generator.generateKeyPair();
    return ShuiyuanAuthSession._(
      hex(16),
      hex(16),
      pair.publicKey,
      pair.privateKey,
    );
  }

  /// 仅供测试与本地校验：生成密钥对的公钥部分。
  RSAPublicKey get publicKey => _publicKey;

  Uri authorizeUri({String applicationName = '源流'}) => Uri.parse(
        '$communityOrigin/user-api-key/new',
      ).replace(
        queryParameters: {
          'scopes': 'read,write',
          'application_name': applicationName,
          'client_id': clientId,
          'nonce': nonce,
          'public_key': _spkiPem(_publicKey),
        },
      );

  /// 解密用户从授权页复制的 base64 密文，返回 User API Key。
  String decryptKey(String ciphertext) {
    final cleaned = ciphertext.replaceAll(RegExp(r'\s+'), '');
    if (cleaned.isEmpty) {
      throw const ForumException('请先粘贴授权页显示的密文');
    }
    Uint8List decrypted;
    try {
      final cipher = PKCS1Encoding(RSAEngine())
        ..init(false, PrivateKeyParameter<RSAPrivateKey>(_privateKey));
      decrypted = cipher.process(base64.decode(cleaned));
    } catch (_) {
      throw const ForumException('密文解密失败：请确认整段复制完整，或重新发起授权');
    }
    Map<String, dynamic> payload;
    try {
      final json = utf8.decode(decrypted);
      final parsed = jsonDecode(json);
      if (parsed is! Map<String, dynamic>) throw const FormatException();
      payload = parsed;
    } catch (_) {
      throw const ForumException('密文内容无法识别，请重新发起授权');
    }
    final key = payload['key'];
    if (key is! String || key.trim().isEmpty) {
      throw const ForumException('密文缺少 API Key，请重新发起授权');
    }
    if (payload['nonce'] != nonce) {
      throw const ForumException('密文与本次授权不匹配，请重新点击「发起授权」后再试');
    }
    return key.trim();
  }
}

List<int> _derLength(int length) {
  if (length < 0x80) return [length];
  final bytes = <int>[];
  var n = length;
  while (n > 0) {
    bytes.insert(0, n & 0xff);
    n >>= 8;
  }
  return [0x80 | bytes.length, ...bytes];
}

List<int> _der(int tag, List<int> content) => [tag, ..._derLength(content.length), ...content];

List<int> _derInteger(BigInt value) {
  var hex = value.toRadixString(16);
  if (hex.length.isOdd) hex = '0$hex';
  final bytes = <int>[];
  for (var i = 0; i < hex.length; i += 2) {
    bytes.add(int.parse(hex.substring(i, i + 2), radix: 16));
  }
  while (bytes.length > 1 && bytes[0] == 0) bytes.removeAt(0);
  if (bytes[0] & 0x80 != 0) bytes.insert(0, 0);
  return _der(0x02, bytes);
}

/// 输出 RFC 5280 SubjectPublicKeyInfo PEM（与 Node crypto 的 spki/pem 等价）。
String _spkiPem(RSAPublicKey public) {
  const algorithmIdentifier = <int>[
    0x30, 0x0d, // SEQUENCE, 13 bytes
    0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, // rsaEncryption OID
    0x05, 0x00, // NULL
  ];
  final rsaPublicKey = _der(
    0x30,
    [
      ..._derInteger(public.modulus!),
      ..._derInteger(public.exponent!),
    ],
  );
  final spki = _der(
    0x30,
    [
      ...algorithmIdentifier,
      ..._der(0x03, [0x00, ...rsaPublicKey]), // BIT STRING, 0 unused bits
    ],
  );
  final encoded = base64.encode(spki);
  final lines = <String>[];
  for (var i = 0; i < encoded.length; i += 64) {
    lines.add(encoded.substring(i, min(i + 64, encoded.length)));
  }
  return '-----BEGIN PUBLIC KEY-----\n${lines.join('\n')}\n-----END PUBLIC KEY-----';
}
