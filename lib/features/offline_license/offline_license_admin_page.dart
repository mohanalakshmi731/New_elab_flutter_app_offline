import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/json.dart';
import '../../core/utils/toast.dart';
import '../../data/models/session.dart';
import '../../state/providers.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_table.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/surface_card.dart';

class OfflineLicenseAdminPage extends ConsumerStatefulWidget {
  const OfflineLicenseAdminPage({super.key});

  @override
  ConsumerState<OfflineLicenseAdminPage> createState() =>
      _OfflineLicenseAdminPageState();
}

class _OfflineLicenseAdminPageState
    extends ConsumerState<OfflineLicenseAdminPage> {
  List<Map<String, dynamic>> _keys = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final body = asMap(
        await ref.read(offlineLicenseServiceProvider).listKeys(),
      );
      final rows = asList(
        body?['data'],
      ).map(asMap).whereType<Map<String, dynamic>>().toList();
      if (mounted) setState(() => _keys = rows);
    } catch (error) {
      if (mounted) {
        setState(() => _error = ApiClient.messageOf(error));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _date(dynamic value) {
    final parsed = DateTime.tryParse('$value');
    return parsed == null
        ? '—'
        : DateFormat('dd MMM yyyy').format(parsed.toLocal());
  }

  Future<void> _generate() async {
    final institute = TextEditingController();
    final limit = TextEditingController(text: '1');
    var start = DateFormat('yyyy-MM-dd').format(DateTime.now());
    var end = DateFormat(
      'yyyy-MM-dd',
    ).format(DateTime.now().add(const Duration(days: 365)));
    final form = GlobalKey<FormState>();
    var saving = false;
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: !saving,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Generate offline license'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppTextField(
                      controller: institute,
                      label: 'Institute ID',
                      required: true,
                      keyboardType: TextInputType.number,
                      validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1
                          ? 'Enter a valid institute ID'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    AppTextField(
                      controller: limit,
                      label: 'Device limit',
                      required: true,
                      keyboardType: TextInputType.number,
                      validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1
                          ? 'Enter at least one device'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    AppDateField(
                      value: start,
                      label: 'Start date',
                      required: true,
                      onChanged: (v) => setDialogState(() => start = v),
                    ),
                    const SizedBox(height: 16),
                    AppDateField(
                      value: end,
                      label: 'End date',
                      required: true,
                      onChanged: (v) => setDialogState(() => end = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            AppButton(
              label: 'Cancel',
              variant: AppButtonVariant.outline,
              onPressed: saving ? null : () => Navigator.pop(context, false),
            ),
            AppButton(
              label: 'Generate key',
              loading: saving,
              onPressed: saving
                  ? null
                  : () async {
                      if (!(form.currentState?.validate() ?? false)) return;
                      if (DateTime.parse(end).isBefore(DateTime.parse(start))) {
                        AppToast.error(
                          'End date must be after the start date.',
                        );
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        await ref
                            .read(offlineLicenseServiceProvider)
                            .generateKey(
                              instituteId: int.parse(institute.text),
                              deviceLimit: int.parse(limit.text),
                              startDate: start,
                              endDate: end,
                            );
                        if (context.mounted) Navigator.pop(context, true);
                      } catch (error) {
                        AppToast.error(ApiClient.messageOf(error));
                        setDialogState(() => saving = false);
                      }
                    },
            ),
          ],
        ),
      ),
    );
    institute.dispose();
    limit.dispose();
    if (created == true) await _load();
  }

  Future<void> _showDevices(Map<String, dynamic> key) async {
    final id = asInt(key['id']);
    if (id == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _LicenseDevicesDialog(licenseId: id),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(sessionProvider.select((s) => s.role));
    if (role != Role.admin) {
      return const Center(child: Text('Administrator access is required.'));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Offline Licenses',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Generate institute keys and manage activated devices.',
                    ),
                  ],
                ),
              ),
              AppButton(
                label: 'Generate license',
                icon: BootstrapIcons.key_fill,
                onPressed: _generate,
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (_error != null) ...[
            SurfaceCard(
              child: Row(
                children: [
                  Expanded(child: Text(_error!)),
                  AppButton(label: 'Retry', onPressed: _load),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          AppTable(
            loading: _loading,
            emptyText: 'No offline license keys have been generated.',
            minWidth: 950,
            columns: const [
              AppTableColumn('License key', flex: 1.8),
              AppTableColumn('Institute', flex: 1.3),
              AppTableColumn('Validity', flex: 1.5),
              AppTableColumn('Devices'),
              AppTableColumn('Seats'),
              AppTableColumn('Status'),
              AppTableColumn('Actions', alignEnd: true),
            ],
            rows: [
              for (final key in _keys)
                [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: SelectableText('${key['license_key'] ?? '—'}'),
                      ),
                      const SizedBox(width: 6),
                      TableActionIcon(
                        icon: BootstrapIcons.copy,
                        tooltip: 'Copy key',
                        onTap: () {
                          Clipboard.setData(
                            ClipboardData(text: '${key['license_key'] ?? ''}'),
                          );
                          AppToast.success('License key copied.');
                        },
                      ),
                    ],
                  ),
                  Text(
                    '${dig(key, ['institute', 'name']) ?? key['institute_id'] ?? '—'}',
                  ),
                  Text(
                    '${_date(key['start_date'])} – ${_date(key['end_date'])}',
                  ),
                  Text(
                    '${key['active_devices_count'] ?? 0}/${key['device_limit'] ?? 0}',
                  ),
                  Text('${key['available_seats'] ?? 0} available'),
                  StatusText(
                    key['is_valid'] == true,
                    activeLabel: 'Valid',
                    inactiveLabel: 'Inactive/expired',
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: AppButton(
                      label: 'Devices',
                      size: AppButtonSize.sm,
                      variant: AppButtonVariant.outline,
                      onPressed: () => _showDevices(key),
                    ),
                  ),
                ],
            ],
          ),
        ],
      ),
    );
  }
}

class _LicenseDevicesDialog extends ConsumerStatefulWidget {
  const _LicenseDevicesDialog({required this.licenseId});
  final int licenseId;

  @override
  ConsumerState<_LicenseDevicesDialog> createState() =>
      _LicenseDevicesDialogState();
}

class _LicenseDevicesDialogState extends ConsumerState<_LicenseDevicesDialog> {
  List<Map<String, dynamic>> _devices = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final body = asMap(
        await ref.read(offlineLicenseServiceProvider).showKey(widget.licenseId),
      );
      final key = asMap(body?['data']);
      final devices = asList(
        key?['devices'],
      ).map(asMap).whereType<Map<String, dynamic>>().toList();
      if (mounted) setState(() => _devices = devices);
    } catch (error) {
      AppToast.error(ApiClient.messageOf(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _confirm(String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirm action'),
          content: Text(message),
          actions: [
            AppButton(
              label: 'Cancel',
              variant: AppButtonVariant.outline,
              onPressed: () => Navigator.pop(context, false),
            ),
            AppButton(
              label: 'Continue',
              variant: AppButtonVariant.destructive,
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _disable(Map<String, dynamic> device) async {
    if (!await _confirm(
      'Disable ${device['device_code']}? Its seat remains occupied.',
    )) {
      return;
    }
    try {
      await ref
          .read(offlineLicenseServiceProvider)
          .disableDevice(asInt(device['id'])!);
      await _load();
    } catch (error) {
      AppToast.error(ApiClient.messageOf(error));
    }
  }

  Future<void> _endSessions(Map<String, dynamic> device) async {
    if (!await _confirm('Sign out all users on ${device['device_code']}?')) return;
    try {
      await ref.read(offlineLicenseServiceProvider).endDeviceSessions(asInt(device['id'])!);
      await _load();
    } catch (error) {
      AppToast.error(ApiClient.messageOf(error));
    }
  }

  Future<void> _delete(Map<String, dynamic> device) async {
    if (!await _confirm(
      'Delete ${device['device_code']} and release its license seat?',
    )) {
      return;
    }
    try {
      await ref
          .read(offlineLicenseServiceProvider)
          .deleteDevice(asInt(device['id'])!);
      await _load();
    } catch (error) {
      AppToast.error(ApiClient.messageOf(error));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Activated devices'),
    content: SizedBox(
      width: 850,
      child: AppTable(
        loading: _loading,
        card: false,
        minWidth: 780,
        emptyText: 'No devices have been activated with this key.',
        columns: const [
          AppTableColumn('Device code'),
          AppTableColumn('Name', flex: 1.4),
          AppTableColumn('Platform'),
          AppTableColumn('Status'),
          AppTableColumn('Actions', flex: 1.2, alignEnd: true),
        ],
        rows: [
          for (final device in _devices)
            [
              SelectableText('${device['device_code'] ?? '—'}'),
              Text('${device['device_name'] ?? device['device_id'] ?? '—'}'),
              Text('${device['platform'] ?? '—'}'),
              StatusText(
                device['is_disabled'] != true && device['is_deleted'] != true,
                inactiveLabel: device['is_deleted'] == true
                    ? 'Deleted'
                    : 'Disabled',
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TableActionIcon(
                    icon: BootstrapIcons.box_arrow_right,
                    tooltip: 'End device sessions',
                    onTap: device['is_deleted'] == true ? null : () => _endSessions(device),
                  ),
                  const SizedBox(width: 14),
                  TableActionIcon(
                    icon: BootstrapIcons.pause_circle,
                    tooltip: 'Disable device',
                    onTap: device['is_disabled'] == true
                        ? null
                        : () => _disable(device),
                  ),
                  const SizedBox(width: 14),
                  TableActionIcon(
                    icon: BootstrapIcons.trash,
                    color: context.destructiveColor,
                    tooltip: 'Delete and release seat',
                    onTap: device['is_deleted'] == true
                        ? null
                        : () => _delete(device),
                  ),
                ],
              ),
            ],
        ],
      ),
    ),
    actions: [
      AppButton(
        label: 'Close',
        variant: AppButtonVariant.outline,
        onPressed: () => Navigator.pop(context),
      ),
    ],
  );
}
