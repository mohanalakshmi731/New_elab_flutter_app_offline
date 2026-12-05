import '../../core/network/api_client.dart';

/// Administration and device activation endpoints implemented by the backend.
class OfflineLicenseService {
  OfflineLicenseService(this._api);

  final ApiClient _api;

  Future<dynamic> generateKey({
    required int instituteId,
    required int deviceLimit,
    required String startDate,
    required String endDate,
  }) => _api.post(
    '/offline-licenses/keys',
    data: {
      'institute_id': instituteId,
      'device_limit': deviceLimit,
      'start_date': startDate,
      'end_date': endDate,
    },
  );

  Future<dynamic> listKeys({int? instituteId, int page = 1}) => _api.get(
    '/offline-licenses/keys',
    query: {'institute_id': instituteId, 'page': page},
    silent: true,
  );

  Future<dynamic> showKey(int id) =>
      _api.get('/offline-licenses/keys/$id', silent: true);

  Future<dynamic> listDevices({int? licenseKeyId, int page = 1}) => _api.get(
    '/offline-licenses/devices',
    query: {'license_key_id': licenseKeyId, 'page': page},
    silent: true,
  );

  Future<dynamic> disableDevice(int id) =>
      _api.post('/offline-licenses/devices/$id/disable');

  Future<dynamic> endDeviceSessions(int id) =>
      _api.delete('/offline-licenses/devices/$id/sessions');

  Future<dynamic> deleteDevice(int id) =>
      _api.delete('/offline-licenses/devices/$id');

  Future<dynamic> activateDevice({
    required String licenseKey,
    required String deviceId,
    String? deviceName,
    String? platform,
  }) => _api.post(
    '/offline-licenses/devices/activate',
    data: {
      'license_key': licenseKey.trim().toUpperCase(),
      'device_id': deviceId,
      'device_name': deviceName,
      'platform': platform,
    },
    silent: true,
  );

  Future<dynamic> refreshDevice({
    required Map<String, dynamic> certificate,
    required String signature,
  }) => _api.post(
    '/offline-licenses/devices/refresh',
    data: {'certificate': certificate, 'signature': signature},
    silent: true,
  );
}
