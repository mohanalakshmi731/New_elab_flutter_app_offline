import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

/// Returns true when the error was handled as an institute device-limit dialog.
Future<bool> showConcurrentDeviceLimit(BuildContext context, Object error) async {
  if (error is! DioException) return false;
  final data = error.response?.data;
  if (data is! Map || data['code'] != 'CONCURRENT_DEVICE_LIMIT') return false;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Device limit reached'),
      content: Text(data['message']?.toString() ??
          'The institute has reached its device limit. Sign out on another device or contact your administrator.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
    ),
  );
  return true;
}
