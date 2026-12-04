import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/env.dart';
import '../../core/theme/app_theme.dart';
import '../../router/app_router.dart';
import '../../state/providers.dart';
import '../../widgets/app_button.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/surface_card.dart';
import 'offline_license_state.dart';

class DeviceActivationPage extends ConsumerStatefulWidget {
  const DeviceActivationPage({super.key});

  @override
  ConsumerState<DeviceActivationPage> createState() =>
      _DeviceActivationPageState();
}

class _DeviceActivationPageState extends ConsumerState<DeviceActivationPage> {
  final _keyController = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final success = await ref
        .read(offlineLicenseProvider.notifier)
        .activate(_keyController.text);
    if (!mounted || !success) return;
    final session = ref.read(sessionProvider);
    context.go(
      session.isLoggedIn ? AppRoutes.homeFor(session) : AppRoutes.loginPath,
    );
  }

  @override
  Widget build(BuildContext context) {
    final license = ref.watch(offlineLicenseProvider);
    final session = ref.watch(sessionProvider);
    final certificate = license.certificate;
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              context.colors.primary.withValues(alpha: 0.14),
              context.colors.surface,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SurfaceCard(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.verified_user_rounded,
                        size: 52,
                        color: context.colors.primary,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Activate offline learning',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        license.isValid
                            ? 'This device is activated.'
                            : 'Enter the license key supplied by your administrator. Internet is required once for activation.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      if (license.isValid) ...[
                        _InfoRow(
                          'Device code',
                          '${certificate?['device_code'] ?? '—'}',
                        ),
                        _InfoRow('Device ID', license.deviceId),
                        _InfoRow(
                          'Valid until',
                          '${certificate?['expires_at'] ?? '—'}',
                        ),
                        const SizedBox(height: 20),
                        AppButton(
                          label: 'Continue',
                          expand: true,
                          onPressed: () => context.go(
                            session.isLoggedIn
                                ? AppRoutes.homeFor(session)
                                : AppRoutes.loginPath,
                          ),
                        ),
                        const SizedBox(height: 10),
                        AppButton(
                          label: 'Refresh activation',
                          expand: true,
                          loading: license.busy,
                          variant: AppButtonVariant.outline,
                          onPressed: () => ref
                              .read(offlineLicenseProvider.notifier)
                              .refresh(),
                        ),
                      ] else ...[
                        Form(
                          key: _form,
                          child: AppTextField(
                            controller: _keyController,
                            label: 'License key',
                            required: true,
                            hint: 'XXXX-XXXX-XXXX-XXXX',
                            validator: (value) => (value ?? '').trim().isEmpty
                                ? 'Enter your license key'
                                : null,
                            onSubmitted: (_) => _activate(),
                          ),
                        ),
                        const SizedBox(height: 18),
                        AppButton(
                          label: 'Activate device',
                          expand: true,
                          loading: license.busy,
                          onPressed: _activate,
                        ),
                        const SizedBox(height: 14),
                        SelectableText(
                          'Device ID: ${license.deviceId}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.mutedFgColor,
                          ),
                        ),
                      ],
                      if (license.error != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          license.error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.destructiveColor),
                        ),
                      ],
                      if (Env.offlineLicensePublicKey.isEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          'This build is missing OFFLINE_LICENSE_PUBLIC_KEY.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.destructiveColor),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 105,
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(child: SelectableText(value)),
      ],
    ),
  );
}
