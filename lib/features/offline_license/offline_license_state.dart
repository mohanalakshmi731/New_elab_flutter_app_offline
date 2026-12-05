import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/env.dart';
import '../../core/network/api_client.dart';
import '../../core/storage/secure_store.dart';
import '../../core/utils/json.dart';
import '../../state/providers.dart';

class OfflineLicenseState {
  const OfflineLicenseState({
    required this.deviceId,
    this.activation,
    this.error,
    this.busy = false,
  });

  final String deviceId;
  final Map<String, dynamic>? activation;
  final String? error;
  final bool busy;

  Map<String, dynamic>? get certificate => asMap(activation?['certificate']);
  String? get signature => asString(activation?['signature']);

  bool get isValid {
    final cert = certificate;
    final sig = signature;
    if (cert == null || sig == null || cert['device_id'] != deviceId) {
      return false;
    }
    final expiry = DateTime.tryParse('${cert['expires_at']}');
    if (expiry == null || !expiry.isAfter(DateTime.now().toUtc())) {
      return false;
    }
    return OfflineCertificateVerifier.verify(cert, sig);
  }

  bool validForInstitute(int? instituteId) =>
      isValid &&
      instituteId != null &&
      asInt(certificate?['institute_id']) == instituteId;

  /// Select the institute licensed for this device, falling back to the default.
  Map<String, dynamic>? selectInstitute(List<dynamic> institutes, {bool licensed = true}) {
    final licensedId = licensed && isValid ? asInt(certificate?['institute_id']) : null;
    return asMap(institutes.cast<dynamic>().firstWhere(
      (item) => licensedId != null && asInt(asMap(item)?['id']) == licensedId,
      orElse: () => institutes.cast<dynamic>().firstWhere(
        (item) => asBool(asMap(item)?['is_default']),
        orElse: () => institutes.isNotEmpty ? institutes.first : null,
      ),
    ));
  }

  Map<String, String> get requestHeaders {
    if (!isValid) return const {};
    return {
      'X-Offline-Device-ID': deviceId,
      'X-Offline-Certificate': base64Encode(
        utf8.encode(jsonEncode(certificate)),
      ),
      'X-Offline-Signature': signature!,
    };
  }

  OfflineLicenseState copyWith({
    Map<String, dynamic>? activation,
    bool clearActivation = false,
    String? error,
    bool clearError = false,
    bool? busy,
  }) => OfflineLicenseState(
    deviceId: deviceId,
    activation: clearActivation ? null : activation ?? this.activation,
    error: clearError ? null : error ?? this.error,
    busy: busy ?? this.busy,
  );

  static const deviceStorageKey = 'elab.offlineLicense.deviceId';
  static const activationStorageKey = 'elab.offlineLicense.activation';

  static Future<OfflineLicenseState> restore(SecureStore store) async {
    var deviceId = await store.read(deviceStorageKey);
    if (deviceId == null || deviceId.isEmpty) {
      deviceId = const Uuid().v4();
      await store.write(deviceStorageKey, deviceId);
    }
    final activation = await store.readJson(activationStorageKey);
    final state = OfflineLicenseState(
      deviceId: deviceId,
      activation: activation,
    );
    if (activation != null && !state.isValid) {
      return OfflineLicenseState(
        deviceId: deviceId,
        activation: activation,
        error: Env.offlineLicensePublicKey.isEmpty
            ? 'The offline license public key is missing from this build.'
            : 'The saved activation is invalid or expired.',
      );
    }
    return state;
  }
}

final initialOfflineLicenseProvider = Provider<OfflineLicenseState>(
  (ref) => const OfflineLicenseState(deviceId: ''),
);

final offlineLicenseProvider =
    NotifierProvider<OfflineLicenseController, OfflineLicenseState>(
      OfflineLicenseController.new,
    );

class OfflineLicenseController extends Notifier<OfflineLicenseState> {
  @override
  OfflineLicenseState build() => ref.read(initialOfflineLicenseProvider);

  SecureStore get _store => ref.read(secureStoreProvider);

  Future<bool> activate(String licenseKey) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      final response = asMap(
        await ref
            .read(offlineLicenseServiceProvider)
            .activateDevice(
              licenseKey: licenseKey,
              deviceId: state.deviceId,
              deviceName: _deviceName(),
              platform: Platform.operatingSystem,
            ),
      );
      final activation = asMap(response?['activation']);
      if (activation == null) {
        throw const FormatException('Activation certificate missing.');
      }
      final next = OfflineLicenseState(
        deviceId: state.deviceId,
        activation: activation,
      );
      if (!next.isValid) {
        throw StateError(
          Env.offlineLicensePublicKey.isEmpty
              ? 'The app build does not contain the offline license public key.'
              : 'The server returned an invalid activation certificate.',
        );
      }
      await _store.writeJson(
        OfflineLicenseState.activationStorageKey,
        activation,
      );
      state = next;
      return true;
    } catch (error) {
      state = state.copyWith(
        busy: false,
        error: error is StateError || error is FormatException
            ? '$error'.replaceFirst(
                RegExp(r'^(Bad state|FormatException):\s*'),
                '',
              )
            : ApiClient.messageOf(error),
      );
      return false;
    }
  }

  Future<bool> refresh() async {
    final certificate = state.certificate;
    final signature = state.signature;
    if (certificate == null || signature == null) return false;
    state = state.copyWith(busy: true, clearError: true);
    try {
      final response = asMap(
        await ref
            .read(offlineLicenseServiceProvider)
            .refreshDevice(certificate: certificate, signature: signature),
      );
      final activation = asMap(response?['activation']);
      if (activation == null) {
        throw const FormatException('Certificate missing.');
      }
      final next = OfflineLicenseState(
        deviceId: state.deviceId,
        activation: activation,
      );
      if (!next.isValid) {
        throw const FormatException('Invalid refreshed certificate.');
      }
      await _store.writeJson(
        OfflineLicenseState.activationStorageKey,
        activation,
      );
      state = next;
      return true;
    } catch (error) {
      state = state.copyWith(busy: false, error: ApiClient.messageOf(error));
      return false;
    }
  }

  Future<void> clear() async {
    await _store.delete(OfflineLicenseState.activationStorageKey);
    state = state.copyWith(
      clearActivation: true,
      clearError: true,
      busy: false,
    );
  }

  String _deviceName() {
    try {
      return Platform.localHostname;
    } catch (_) {
      return '${Platform.operatingSystem} device';
    }
  }
}

class OfflineCertificateVerifier {
  static bool verify(
    Map<String, dynamic> certificate,
    String signature, {
    String? publicKey,
  }) {
    try {
      final configuredKey = publicKey ?? Env.offlineLicensePublicKey;
      if (configuredKey.trim().isEmpty) return false;
      final key = _parsePublicKey(configuredKey);
      final signatureBytes = base64Decode(signature);
      final size = (key.$1.bitLength + 7) >> 3;
      if (signatureBytes.length != size) return false;
      final value = _bytesToBigInt(signatureBytes).modPow(key.$2, key.$1);
      final encoded = _bigIntToBytes(value, size);
      final digest = sha256
          .convert(utf8.encode(_canonicalJson(certificate)))
          .bytes;
      const prefix = [
        0x30,
        0x31,
        0x30,
        0x0d,
        0x06,
        0x09,
        0x60,
        0x86,
        0x48,
        0x01,
        0x65,
        0x03,
        0x04,
        0x02,
        0x01,
        0x05,
        0x00,
        0x04,
        0x20,
      ];
      final paddingLength = size - prefix.length - digest.length - 3;
      if (paddingLength < 8) return false;
      final expected = <int>[
        0,
        1,
        ...List.filled(paddingLength, 0xff),
        0,
        ...prefix,
        ...digest,
      ];
      var difference = 0;
      for (var i = 0; i < expected.length; i++) {
        difference |= expected[i] ^ encoded[i];
      }
      return difference == 0;
    } catch (_) {
      return false;
    }
  }

  static String _canonicalJson(Map<String, dynamic> value) {
    dynamic sort(dynamic item) {
      if (item is List) return item.map(sort).toList();
      if (item is Map) {
        final keys = item.keys.map((e) => '$e').toList()..sort();
        return {for (final key in keys) key: sort(item[key])};
      }
      return item;
    }

    return jsonEncode(sort(value));
  }

  static (BigInt, BigInt) _parsePublicKey(String configured) {
    var source = configured.trim();
    if (!source.contains('BEGIN')) {
      final decoded = utf8.decode(base64Decode(source));
      if (decoded.contains('BEGIN')) source = decoded;
    }
    final der = base64Decode(
      source.replaceAll(RegExp(r'-----[^-]+-----|\s'), ''),
    );
    final outer = _DerReader(Uint8List.fromList(der)).node(0x30);
    final body = _DerReader(outer);
    final first = body.node();
    Uint8List modulus;
    Uint8List exponent;
    if (first.$1 == 0x02) {
      modulus = first.$2;
      exponent = body.node(0x02);
    } else {
      final bitString = body.node(0x03);
      final rsa = _DerReader(bitString.sublist(1)).node(0x30);
      final values = _DerReader(rsa);
      modulus = values.node(0x02);
      exponent = values.node(0x02);
    }
    return (_bytesToBigInt(modulus), _bytesToBigInt(exponent));
  }

  static BigInt _bytesToBigInt(List<int> bytes) {
    var result = BigInt.zero;
    for (final byte in bytes) {
      result = (result << 8) | BigInt.from(byte);
    }
    return result;
  }

  static Uint8List _bigIntToBytes(BigInt value, int length) {
    final result = Uint8List(length);
    for (var i = length - 1; i >= 0; i--) {
      result[i] = (value & BigInt.from(0xff)).toInt();
      value >>= 8;
    }
    return result;
  }
}

class _DerReader {
  _DerReader(this.bytes);
  final Uint8List bytes;
  int offset = 0;

  dynamic node([int? expectedTag]) {
    final tag = bytes[offset++];
    if (expectedTag != null && tag != expectedTag) {
      throw const FormatException('Unexpected DER tag.');
    }
    var length = bytes[offset++];
    if ((length & 0x80) != 0) {
      final count = length & 0x7f;
      length = 0;
      for (var i = 0; i < count; i++) {
        length = (length << 8) | bytes[offset++];
      }
    }
    final value = Uint8List.sublistView(bytes, offset, offset + length);
    offset += length;
    return expectedTag == null ? (tag, value) : value;
  }
}
