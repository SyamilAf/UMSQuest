import 'dart:async';

import 'package:flutter/material.dart';

import '../models/app_status.dart';
import '../utils/app_dates.dart';
import '../services/app_status_service.dart';
import '../theme/app_colors.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

/// Sits above every screen (MaterialApp.builder) and swaps the whole app for
/// the maintenance screen while an admin has maintenance mode on, signed in
/// or not. It listens live, so the app locks and unlocks within seconds of
/// the admin's change, and re-checks by itself at a scheduled start or end.
class MaintenanceGate extends StatefulWidget {
  const MaintenanceGate({super.key, required this.child});

  final Widget child;

  @override
  State<MaintenanceGate> createState() => _MaintenanceGateState();
}

class _MaintenanceGateState extends State<MaintenanceGate> {
  final AppStatusService _service = AppStatusService();
  StreamSubscription<AppStatus>? _subscription;
  Timer? _timer;
  AppStatus _status = const AppStatus();
  AppGeneralInfo? _general;

  @override
  void initState() {
    super.initState();
    _subscription = _service.watchStatus().listen(_apply);
  }

  void _apply(AppStatus status) {
    if (!mounted) return;
    setState(() => _status = status);
    _scheduleNextCheck();
    if (status.isLockedAt(DateTime.now()) && _general == null) {
      _service.fetchGeneral().then((general) {
        if (mounted) setState(() => _general = general);
      });
    }
  }

  /// Rebuild exactly when a scheduled start or end time arrives.
  void _scheduleNextCheck() {
    _timer?.cancel();
    final next = _status.nextChangeAfter(DateTime.now());
    if (next == null) return;
    final wait = next.difference(DateTime.now()) + const Duration(seconds: 1);
    _timer = Timer(wait, () => _apply(_status));
  }

  Future<bool> _checkAgain() async {
    try {
      final status = await _service.fetchStatus(fromServer: true);
      _apply(status);
      return !status.isLockedAt(DateTime.now());
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_status.isLockedAt(DateTime.now())) return widget.child;
    return MaintenanceScreen(
      status: _status,
      general: _general ?? const AppGeneralInfo(),
      onCheckAgain: _checkAgain,
    );
  }
}

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key, required this.status, required this.general, required this.onCheckAgain});

  final AppStatus status;
  final AppGeneralInfo general;

  /// Returns true if the app is open again.
  final Future<bool> Function() onCheckAgain;

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  bool _checking = false;
  String? _checkedNote;

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _checkedNote = null;
    });
    final open = await widget.onCheckAgain();
    if (!mounted || open) return;
    final now = TimeOfDay.now();
    setState(() {
      _checking = false;
      _checkedNote = tr(
        'Still under maintenance (checked ${_time(now.hour, now.minute)})',
        'Masih dalam penyelenggaraan (disemak pada ${_time(now.hour, now.minute)})',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final backBy = widget.status.backBy;

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - 48),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    widget.general.appName.toUpperCase(),
                    style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 1.2),
                  ),
                  const SizedBox(height: 28),
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(color: colors.warningBackground, shape: BoxShape.circle),
                    child: AppIcon(Icons.build_rounded, size: 44, color: colors.warningText),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    widget.status.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: colors.textPrimary),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.status.message,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, height: 1.5, color: colors.textSecondary),
                  ),
                  if (backBy != null) ...[
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(14)),
                      child: Column(
                        children: [
                          Text(tr('Expected back', 'Dijangka kembali'), style: TextStyle(fontSize: 12.5, color: colors.textSecondary)),
                          const SizedBox(height: 2),
                          Text(
                            formatMaintenanceTime(backBy),
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.brandGreen),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  OutlinedButton.icon(
                    onPressed: _checking ? null : _check,
                    icon: _checking
                        ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.brandGreen))
                        : AppIcon(Icons.refresh_rounded, color: AppColors.brandGreen, size: 18),
                    label: Text(tr('Check again', 'Semak semula'), style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w800)),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: AppColors.brandGreen, width: 1.5),
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                      shape: const StadiumBorder(),
                    ),
                  ),
                  if (_checkedNote != null) ...[
                    const SizedBox(height: 10),
                    Text(_checkedNote!, style: TextStyle(fontSize: 12.5, color: colors.textMuted)),
                  ],
                  const SizedBox(height: 36),
                  Text(
                    tr(
                      'This screen closes by itself when ${widget.general.appName} is back.',
                      'Skrin ini akan tertutup sendiri apabila ${widget.general.appName} kembali beroperasi.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: colors.textMuted),
                  ),
                  if (widget.general.supportEmail.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      tr('Questions? ${widget.general.supportEmail}', 'Ada soalan? ${widget.general.supportEmail}'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: colors.textMuted),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _time(int hour, int minute) => AppDates.clock(hour, minute);

/// "Today, 5:00 PM", "Tomorrow, 9:00 AM" or "Mon, 27 Oct, 5:00 PM"
/// (in Malay: "Hari ini, 5:00 PTG", "Isn, 27 Okt, 5:00 PTG").
String formatMaintenanceTime(DateTime when) {
  final local = when.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  final diff = day.difference(today).inDays;
  final time = _time(local.hour, local.minute);
  if (diff == 0) return tr('Today, $time', 'Hari ini, $time');
  if (diff == 1) return tr('Tomorrow, $time', 'Esok, $time');
  return '${AppDates.weekdayShort(local.weekday)}, ${local.day} ${AppDates.monthShort(local.month)}, $time';
}
