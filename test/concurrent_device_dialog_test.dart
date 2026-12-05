import 'package:dio/dio.dart';
import 'package:elab_app/features/auth/concurrent_device_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows the institute device-limit message', (tester) async {
    final options = RequestOptions(path: '/auth/licensed-login');
    final error = DioException(
      requestOptions: options,
      response: Response(
        requestOptions: options,
        statusCode: 403,
        data: {'code': 'CONCURRENT_DEVICE_LIMIT', 'message': 'All four devices are in use.'},
      ),
    );
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => showConcurrentDeviceLimit(context, error),
          child: const Text('Sign in'),
        ),
      )),
    ));
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Device limit reached'), findsOneWidget);
    expect(find.text('All four devices are in use.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Device limit reached'), findsNothing);
  });
}
