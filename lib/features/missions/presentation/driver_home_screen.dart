import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/clock.dart';
import '../../../core/features.dart';
import '../../../core/widgets/maintenance_screen.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/french_dates.dart';
import '../../../core/theme/parcsur_colors.dart';
import '../../../core/theme/parcsur_text.dart';
import '../../../core/widgets/parc_buttons.dart';
import '../../../core/widgets/parc_error_alert.dart';
import '../../../core/widgets/parc_icon.dart';
import '../../../core/widgets/parcsur_logo.dart';
import '../../alerts/data/alerts_providers.dart';
import '../../auth/application/session.dart';
import '../../auth/domain/mobile_profile.dart';
import '../../../core/uuid.dart';
import '../data/missions_gateway.dart';
import '../data/missions_providers.dart';
import '../domain/mission.dart';
import 'chauffeur_nav.dart';
import 'journey_widgets.dart';

/// Mob-C01 · Accueil chauffeur.
class DriverHomeScreen extends ConsumerWidget {
  const DriverHomeScreen({super.key});

  /// « Mission du jour »: leaves today, or already under way (left, not yet back).
  static bool isToday(Mission m, DateTime now) =>
      FrenchDates.sameDay(m.departure, now) || (m.inProgress) || (!m.departure.isAfter(now) && m.plannedReturn.isAfter(now));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final driver = ref.watch(sessionProvider);
    final async = ref.watch(missionsProvider);
    final pending = ref.watch(pendingRequestsProvider).value ?? const <Mission>[];
    final missions = async.value ?? const <Mission>[];
    final todays = missions.where((m) => isToday(m, now)).toList();
    final upcoming = missions.where((m) => m.departure.isAfter(now) && !isToday(m, now)).toList();

    final List<Widget> content;
    if (async.isLoading && !async.hasValue) {
      content = const [SizedBox(height: 40), Center(child: CircularProgressIndicator(color: ParcColors.primary))];
    } else if (async.hasError && !async.hasValue) {
      content = [
        const ParcErrorAlert(message: 'Impossible de charger vos missions.'),
        const SizedBox(height: 12),
        ParcOutlinedButton(label: 'Réessayer', height: 46, onPressed: () => ref.invalidate(missionsProvider)),
      ];
    } else {
      content = [
        // « À venir » fits on one line, the other labels on two: the cards stretch to one height.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _Stat(valueKey: const Key('home.stat.today'), value: todays.length, label: "Mission aujourd'hui", color: ParcColors.primary)),
              const SizedBox(width: 10),
              Expanded(child: _Stat(valueKey: const Key('home.stat.new'), value: pending.length, label: 'Nouvelle demande', color: ParcColors.pendingText)),
              const SizedBox(width: 10),
              Expanded(child: _Stat(valueKey: const Key('home.stat.upcoming'), value: upcoming.length, label: 'À venir', color: ParcColors.text)),
            ],
          ),
        ),
        if (pending.isNotEmpty) ...[
          const SizedBox(height: 18),
          const SectionCaps('Nouvelle demande'),
          const SizedBox(height: 14),
          for (final r in pending) ...[_PendingCard(request: r), const SizedBox(height: 14)],
        ] else
          const SizedBox(height: 14),
        const SizedBox(height: 6),
        const SectionCaps('Mission du jour'),
        const SizedBox(height: 14),
        if (todays.isEmpty) Text("Aucune mission aujourd'hui.", style: parcText(14, color: ParcColors.textMuted)),
        for (final m in todays) ...[_TodayCard(mission: m), const SizedBox(height: 14)],
      ];
    }

    return Scaffold(
      backgroundColor: ParcColors.background,
      body: Column(
        children: [
          if (driver != null)
            _Header(driver: driver, now: now, pending: pending, unreadAlerts: ref.watch(unreadAlertsCountProvider)),
          const OfflineBanner(),
          Expanded(
            child: RefreshIndicator(
              color: ParcColors.primary,
              onRefresh: () {
                ref.invalidate(pendingRequestsProvider);
                return ref.refresh(missionsProvider.future);
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: content),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: const ChauffeurBottomNav(currentIndex: 0),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.driver, required this.now, required this.pending, required this.unreadAlerts});

  final MobileProfile driver;
  final DateTime now;
  final List<Mission> pending;
  final int unreadAlerts;

  /// Bell: a request awaiting an answer opens it (C02); otherwise the alerts (C12).
  String get _bellLabel {
    final p = pending.length;
    if (p > 0) return 'Notifications : $p nouvelle${p > 1 ? 's' : ''} demande${p > 1 ? 's' : ''}';
    if (unreadAlerts > 0) return 'Notifications : $unreadAlerts alerte${unreadAlerts > 1 ? 's' : ''} non lue${unreadAlerts > 1 ? 's' : ''}';
    return 'Notifications';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final top = MediaQuery.paddingOf(context).top;
    final count = pending.length + unreadAlerts;
    return Container(
      width: double.infinity,
      color: ParcColors.navy,
      padding: EdgeInsets.fromLTRB(20, 22 + top, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const ParcSurMark(size: 28),
              const SizedBox(width: 8),
              const ParcSurWordmark(fontSize: 18),
              const Spacer(),
              Semantics(
                button: true,
                label: _bellLabel,
                excludeSemantics: true,
                child: Material(
                  color: ParcColors.headerChip,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: () => pending.isNotEmpty
                        ? context.push(Routes.requestNotice(pending.first.id))
                        : context.go(Routes.alerts),
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Stack(
                        children: [
                          const Center(child: ParcIcon(ParcIcons.bell, size: 22, color: ParcColors.surface)),
                          if (count > 0)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Container(
                                constraints: const BoxConstraints(minWidth: 16),
                                height: 16,
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                decoration: BoxDecoration(color: ParcColors.accent, borderRadius: BorderRadius.circular(999)),
                                alignment: Alignment.center,
                                child: Text('$count', style: parcText(10, weight: 800, color: ParcColors.navy)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(color: ParcColors.headerChip, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Text(driver.initials, style: parcText(18, weight: 800, color: ParcColors.surface)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Bonjour, ${driver.firstName}', style: parcText(22, weight: 800, color: ParcColors.surface)),
                    // The prototype adds the driver's fleet (« · Parc central »): not in profil_mobile().
                    Text('Chauffeur', style: parcText(13, color: ParcColors.onDarkMuted)),
                    Text(FrenchDates.longDay(now), style: parcText(13, color: ParcColors.onDarkMuted)),
                  ],
                ),
              ),
            ],
          ),
          if (ref.watch(featuresProvider).availabilityCard) ...[
            const SizedBox(height: 16),
            const _AvailabilityRow(),
          ],
        ],
      ),
    );
  }
}

/// « Je suis disponible » (decisions of 16/11/2026): switched off, an absence starts at the time of the tap
/// (`declarer_indisponible`); switched on, it ends then (`declarer_disponible`). Refused by the server when a
/// mission is assigned that day. « Page en maintenance » until the migration is applied ([Features.driverAvailability]).
class _AvailabilityRow extends ConsumerStatefulWidget {
  const _AvailabilityRow();

  @override
  ConsumerState<_AvailabilityRow> createState() => _AvailabilityRowState();
}

class _AvailabilityRowState extends ConsumerState<_AvailabilityRow> {
  bool? _available;
  bool _busy = false;
  String? _error;

  Future<void> _toggle(bool current) async {
    if (_busy) return;
    final gateway = ref.read(missionsGatewayProvider);
    final at = ref.read(clockProvider)();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (current) {
        await gateway.declareUnavailable(id: uuidV4(), at: at);
      } else {
        await gateway.declareAvailable(at: at);
      }
      if (mounted) setState(() => _available = !current);
    } on MissionsGatewayException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Votre disponibilité n’a pas pu être enregistrée. Réessayez.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wired = ref.watch(featuresProvider).driverAvailability;
    if (!wired) {
      return GestureDetector(onTap: () => openMaintenance(context, 'Disponibilité'), child: _row(true, null));
    }
    final available = _available ?? ref.watch(availabilityProvider).value ?? true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _row(available, _busy ? null : () => _toggle(available)),
        if (_error != null) ...[const SizedBox(height: 8), ParcErrorAlert(message: _error!)],
      ],
    );
  }

  Widget _row(bool available, VoidCallback? onTap) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(color: ParcColors.headerChip, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Je suis disponible', style: parcText(14, weight: 700, color: ParcColors.surface)),
                Text(
                  available ? 'Les nouvelles demandes peuvent vous être confiées' : 'Vous ne recevrez pas de nouvelles demandes',
                  style: parcText(12, color: ParcColors.onPrimaryMuted),
                ),
              ],
            ),
          ),
          Semantics(
            toggled: available,
            button: true,
            label: 'Disponibilité',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: onTap,
              child: Container(
                margin: const EdgeInsets.only(right: 6),
                width: 52,
                height: 32,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  // Off: #5B7BA3 of the C01 prototype.
                  color: available ? ParcColors.accent : const Color(0xFF5B7BA3),
                  borderRadius: BorderRadius.circular(999),
                ),
                alignment: available ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(color: ParcColors.surface, shape: BoxShape.circle),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.valueKey, required this.value, required this.label, required this.color});

  final Key valueKey;
  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ParcColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ParcColors.divider),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('$value', key: valueKey, style: parcText(24, weight: 800, color: color)),
          Text(label, textAlign: TextAlign.center, style: parcText(12, weight: 600, color: ParcColors.textMuted)),
        ],
      ),
    );
  }
}

/// No origin in the database: the route shows the destination only (see README).
class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.request});

  final Mission request;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final received = r.receivedAt;
    return Material(
      color: ParcColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: ParcColors.accent, width: 1.5),
      ),
      child: InkWell(
        onTap: () => context.push(Routes.requestNotice(r.id)),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const StatusChip('À répondre', bg: ParcColors.pendingBg, fg: ParcColors.pendingText),
                  if (received != null)
                    Text('Reçue à ${FrenchDates.time(received)}', style: parcText(12, weight: 600, color: ParcColors.textMuted)),
                ],
              ),
              const SizedBox(height: 10),
              Text(r.destination, style: parcText(17, weight: 800)),
              const SizedBox(height: 10),
              Text(
                '${FrenchDates.shortDay(r.departure)} ${FrenchDates.time(r.departure)} → '
                '${FrenchDates.shortDay(r.plannedReturn, capitalize: false)} ${FrenchDates.time(r.plannedReturn)} · '
                '${r.requester} · ${_passengers(r.passengers)}',
                style: parcText(13, color: ParcColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _passengers(int n) => '$n passager${n > 1 ? 's' : ''}';

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.mission});

  final Mission mission;

  @override
  Widget build(BuildContext context) {
    final m = mission;
    final String? action;
    final String? route;
    if (!m.departureCheckDone) {
      action = 'Commencer le contrôle de départ';
      route = Routes.departurePreparation(m.id);
    } else if (m.inProgress) {
      // Not in the prototype: a mission already started is resumed from here (C07).
      action = 'Reprendre la mission en cours';
      route = Routes.inProgress(m.id);
    } else {
      action = null;
      route = null;
    }
    return WhiteCard(
      border: ParcColors.primary,
      borderWidth: 1.5,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              m.returnCheckDone
                  // Same wording as the planning (C11) once the return is recorded.
                  ? const StatusChip('Retour enregistré', bg: ParcColors.primarySoft, fg: ParcColors.primary)
                  : StatusChip('Départ à ${FrenchDates.time(m.departure)}', bg: ParcColors.primarySoft, fg: ParcColors.primary),
              Text(m.number, style: parcText(12, weight: 600, color: ParcColors.textMuted)),
            ],
          ),
          const SizedBox(height: 10),
          Text(m.destination, style: parcText(17, weight: 800)),
          const SizedBox(height: 10),
          Text('${m.vehicle.label} · ${m.requester} · ${_passengers(m.passengers)}',
              style: parcText(13, color: ParcColors.textMuted)),
          if (action != null) ...[
            const SizedBox(height: 10),
            ParcPrimaryButton(
              label: action,
              height: 48,
              radius: 12,
              fontSize: 15,
              onPressed: () => context.push(route!),
            ),
          ],
        ],
      ),
    );
  }
}
