import 'package:elab_app/features/offline_license/offline_license_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const publicKey =
      'LS0tLS1CRUdJTiBQVUJMSUMgS0VZLS0tLS0KTUlJQklqQU5CZ2txaGtpRzl3MEJBUUVGQUFPQ0FROEFNSUlCQ2dLQ0FRRUF5K01NQzFnZVNRRDJtWWJoS0dsZQp0dnVDNTNoTC9mQ0lmdjAyM3dSMlpXQm5JV1k0ZXhCVzFOdm9GaXlSdTU2anlRY2VHSi9FZkREQ1M0YkxNdmpDCjdQcHhTampBNGxwbFNmL2gzSVpJSU1hZXdJK0JwSlM4T0lWSi8xSkt1Q0daMGV4TjJTVVFVZUJxVXVnNDFyUU8KZ2RrOFRPZTI0WTRNbHI0NkV0MHZxMWl3ZTQ2c3liNE51dVUwT1FVRjNWRnI4dGxQR3Nja3VBK09lcjM2VjFTUQpQdisvQUJSd2lDemNVYVVlbGxvbmZhMUtKTlVQQXFOdGlTU29nZ2J3VDRqcjBRQ1RVUkRoeXFEbGgyQ0RRT25SCkh4Q0JNREJoeXlSNWdCdFdIZ0k1RHlhclFkZ3NhLzZ1YzFOdnJYMzNBbi9PaWcwdWFQbDVZR2xFN0lFVWMrMlkKWlFJREFRQUIKLS0tLS1FTkQgUFVCTElDIEtFWS0tLS0tCg==';
  const signature =
      'plg3M7KZZiZTbvCcQ4fW+2zXB1iBj92YH1QK+tH4Vu5svDBoFKa1/ZhhT8FyvUrKZgoPM9vYERyAlrmTWP3j4DgQGDyr8VWUR9QMuDafrpkSjqsTTt2Ezp5KgeIZMHsuc+499EBbRNVYMRN7jICPCIG6QRWaQeMfbvFQ+VqQttNZqyade2pcQvy3AA46GoQaOc2+zG85FlG22/gNZrjzyr7w6gUlBUubv30rPITcdI5UcgGl3lWOIEnn+D01iGwqcOAUlwTIhiaQxPa6v3IrXPLKSo9BZyhuwbLbQ4U/QofzkCvslIvLBLz+LNqWm4cb0BdTn5Tpc6u/ssMTB9JBYA==';
  final certificate = <String, dynamic>{
    'device_code': 'SCH01-1',
    'device_id': 'device-123',
    'device_record_id': 7,
    'expires_at': '2099-01-01T00:00:00.000Z',
    'institute_code': 'SCH01',
    'institute_id': 2,
    'issued_at': '2026-12-02T00:00:00.000Z',
    'license_id': 3,
    'platform': 'windows',
    'schema_version': 1,
    'serial_number': 1,
  };

  test('accepts an RS256 certificate signed by the backend format', () {
    expect(
      OfflineCertificateVerifier.verify(
        certificate,
        signature,
        publicKey: publicKey,
      ),
      isTrue,
    );
  });

  test('rejects a certificate after its device identity is changed', () {
    expect(
      OfflineCertificateVerifier.verify(
        {...certificate, 'device_id': 'another-device'},
        signature,
        publicKey: publicKey,
      ),
      isFalse,
    );
  });
}
