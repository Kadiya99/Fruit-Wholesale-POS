import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Pure-Dart NIST P-256 (secp256r1) ECDSA signature verifier (public-key only).
/// Interoperates 100% with Java 17 `SHA256withECDSAinP1363Format` (64-byte raw r||s).
class EcdsaP256Verifier {
  static final BigInt _p = BigInt.parse(
    'ffffffff00000001000000000000000000000000ffffffffffffffffffffffff',
    radix: 16,
  );
  static final BigInt _a = _p - BigInt.from(3);
  static final BigInt _b = BigInt.parse(
    '5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b',
    radix: 16,
  );
  static final BigInt _n = BigInt.parse(
    'ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551',
    radix: 16,
  );
  static final _EcPoint _g = _EcPoint(
    BigInt.parse(
      '6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296',
      radix: 16,
    ),
    BigInt.parse(
      '4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5',
      radix: 16,
    ),
  );

  /// Verifies a 64-byte raw IEEE P1363 `(r || s)` ECDSA P-256 signature over
  /// UTF-8 [message] using the uncompressed public key coordinates ([pubXHex], [pubYHex]).
  static bool verify({
    required String message,
    required Uint8List signature64,
    required String pubXHex,
    required String pubYHex,
  }) {
    if (signature64.length != 64) return false;
    try {
      final r = _bytesToBigInt(signature64.sublist(0, 32));
      final s = _bytesToBigInt(signature64.sublist(32, 64));
      if (r <= BigInt.zero || r >= _n || s <= BigInt.zero || s >= _n) {
        return false;
      }

      final qx = BigInt.parse(pubXHex.trim(), radix: 16);
      final qy = BigInt.parse(pubYHex.trim(), radix: 16);
      final q = _EcPoint(qx, qy);
      if (!_isOnCurve(q)) return false;

      final digest = sha256.convert(utf8.encode(message)).bytes;
      final z = _bytesToBigInt(Uint8List.fromList(digest));

      final w = s.modInverse(_n);
      final u1 = (z * w) % _n;
      final u2 = (r * w) % _n;

      final p1 = _scalarMul(_g, u1);
      final p2 = _scalarMul(q, u2);
      final pt = _pointAdd(p1, p2);
      if (pt.isInfinity) return false;
      return (pt.x % _n) == r;
    } catch (_) {
      return false;
    }
  }

  static bool _isOnCurve(_EcPoint pt) {
    if (pt.isInfinity) return false;
    if (pt.x < BigInt.zero || pt.x >= _p || pt.y < BigInt.zero || pt.y >= _p) {
      return false;
    }
    final lhs = (pt.y * pt.y) % _p;
    final rhs = (pt.x * pt.x * pt.x + _a * pt.x + _b) % _p;
    return lhs == rhs;
  }

  static _EcPoint _pointAdd(_EcPoint p1, _EcPoint p2) {
    if (p1.isInfinity) return p2;
    if (p2.isInfinity) return p1;
    if (p1.x == p2.x) {
      if ((p1.y + p2.y) % _p == BigInt.zero) {
        return _EcPoint.infinity;
      }
      return _pointDouble(p1);
    }
    final num = (p2.y - p1.y) % _p;
    final den = (p2.x - p1.x) % _p;
    final lam = (num * den.modInverse(_p)) % _p;
    final x3 = (lam * lam - p1.x - p2.x) % _p;
    final y3 = (lam * (p1.x - x3) - p1.y) % _p;
    return _EcPoint(x3, y3);
  }

  static _EcPoint _pointDouble(_EcPoint pt) {
    if (pt.isInfinity || pt.y == BigInt.zero) return _EcPoint.infinity;
    final num = (BigInt.from(3) * pt.x * pt.x + _a) % _p;
    final den = (BigInt.two * pt.y) % _p;
    final lam = (num * den.modInverse(_p)) % _p;
    final x3 = (lam * lam - BigInt.two * pt.x) % _p;
    final y3 = (lam * (pt.x - x3) - pt.y) % _p;
    return _EcPoint(x3, y3);
  }

  static _EcPoint _scalarMul(_EcPoint base, BigInt k) {
    var result = _EcPoint.infinity;
    var addend = base;
    var scalar = k % _n;
    while (scalar > BigInt.zero) {
      if (scalar.isOdd) {
        result = _pointAdd(result, addend);
      }
      addend = _pointDouble(addend);
      scalar = scalar >> 1;
    }
    return result;
  }

  static BigInt _bytesToBigInt(Uint8List bytes) {
    var result = BigInt.zero;
    for (final b in bytes) {
      result = (result << 8) | BigInt.from(b);
    }
    return result;
  }
}

class _EcPoint {
  final BigInt x;
  final BigInt y;
  final bool isInfinity;

  const _EcPoint(this.x, this.y) : isInfinity = false;
  const _EcPoint._rawInf(this.x, this.y) : isInfinity = true;

  static final _EcPoint infinity = _EcPoint._rawInf(BigInt.zero, BigInt.zero);
}
