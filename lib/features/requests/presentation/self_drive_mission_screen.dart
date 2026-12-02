import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/clock.dart';
import '../../../core/french_dates.dart';
import '../../../core/theme/parcsur_colors.dart';
import '../../../core/theme/parcsur_text.dart';
import '../../../core/widgets/parc_buttons.dart';
import '../../../core/widgets/parc_error_alert.dart';
import '../../../core/widgets/parc_icon.dart';
import '../../missions/data/missions_providers.dart';
import '../../missions/domain/mission.dart';
import '../../missions/domain/mission_rules.dart';
import '../../missions/presentation/journey_widgets.dart';
import 'request_end_screen.dart';
import 'request_widgets.dart';

enum _Step { before, departure, end, done }

/// Mob-D12 · Mission sans chauffeur (decision of 30/11/2026): the requester drives and does the departure and end
/// checks with the driver screens (C05 → C06, C08 → C09 → C10), from `mes_missions_demandeur()`.
/// A mission the server no longer returns (closed, or past its window) shows the end of mission (D09).
class SelfDriveMissionScreen extends ConsumerWidget {
  const SelfDriveMissionScreen({super.key, required this.requestId});

  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(requesterMissionByIdProvider(requestId));
    final m = async.value;
    if (m != null) return _SelfDrive(mission: m, now: ref.watch(clockProvider)());
    if (!async.isLoading && !async.hasError) return RequestEndScreen(requestId: requestId);
    return Scaffold(
      backgroundColor: ParcColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: async.isLoading
              ? const Center(child: CircularProgressIndicator(color: ParcColors.primary))
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const ParcErrorAlert(message: 'Impossible de charger la mission.'),
                    const SizedBox(height: 12),
                    ParcOutlinedButton(
                      label: 'Retour',
                      height: 46,
                      onPressed: () => requestBack(context, Routes.myRequests),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _SelfDrive extends StatelessWidget {
  const _SelfDrive({required this.mission, required this.now});

  final Mission mission;
  final DateTime now;

  _Step get _step {
    final m = mission;
    if (m.returnCheck != null) return _Step.done;
    if (m.departureCheck != null) return _Step.end;
    return departureCheckOpen(m, now) ? _Step.departure : _Step.before;
  }

  /// `Mar. 3 nov. 07:02 · 61 480 km`, with what the server gives.
  static String _check(ControlSummary c) => [
        if (c.at != null) '${FrenchDates.shortDay(c.at!)} ${FrenchDates.time(c.at!)}',
        if (c.odometerKm != null) '${FrenchDates.km(c.odometerKm!)} km',
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final m = mission;
    final step = _step;
    final (String chip, Color dot) = switch (step) {
      _Step.before => ('Validée', ParcColors.checkboxBorder),
      _Step.departure => ('Départ aujourd’hui', ParcColors.accent),
      _Step.end => ('Mission en cours', ParcColors.liveDot),
      _Step.done => ('Mission terminée', ParcColors.checkboxBorder),
    };
    final departure = switch (step) {
      _Step.before => const _Check.waiting('Le jour du départ'),
      _Step.departure => const _Check.todo('Kilométrage, carburant, état du véhicule'),
      _ => _Check.done(_check(m.departureCheck!)),
    };
    final end = switch (step) {
      _Step.done => _Check.done(_check(m.returnCheck!)),
      _Step.end => const _Check.todo('Au retour, avant de rendre le véhicule'),
      _ => const _Check.waiting('Après le contrôle de départ'),
    };
    return Scaffold(
      backgroundColor: ParcColors.background,
      body: Column(
        children: [
          _Header(mission: m, chip: chip, dot: dot),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StatGrid(tiles: [
                    StatTile(
                      label: 'Départ prévu',
                      value: '${FrenchDates.shortDay(m.departure)} ${FrenchDates.time(m.departure)}',
                      valueSize: 16,
                    ),
                    StatTile(
                      label: 'Retour prévu',
                      value: '${FrenchDates.shortDay(m.plannedReturn)} ${FrenchDates.time(m.plannedReturn)}',
                      valueSize: 16,
                    ),
                  ]),
                  const SizedBox(height: 14),
                  WhiteCard(
                    radius: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(color: ParcColors.primarySoft, borderRadius: BorderRadius.circular(12)),
                          alignment: Alignment.center,
                          child: const ParcIcon(ParcIcons.car, size: 22, color: ParcColors.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Vous conduisez', style: parcText(14, weight: 800)),
                              Text(
                                'Mission sans chauffeur · ${m.vehicle.label}',
                                style: parcText(12, color: ParcColors.textMuted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  WhiteCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(header: true, child: Text('Contrôles du véhicule', style: parcText(15, weight: 800))),
                        const SizedBox(height: 12),
                        _CheckRow(index: 1, title: 'Contrôle de départ', check: departure),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Divider(height: 1, thickness: 1, color: ParcColors.dividerSoft),
                        ),
                        _CheckRow(index: 2, title: 'Contrôle de fin', check: end),
                      ],
                    ),
                  ),
                  if (step == _Step.before) ...[
                    const SizedBox(height: 14),
                    const _Banner(
                      icon: ParcIcons.clock,
                      text: 'Le contrôle de départ s’ouvre le jour du départ.',
                      bg: ParcColors.dividerSoft,
                      fg: ParcColors.textSecondary,
                    ),
                  ],
                  if (step == _Step.departure) ...[
                    const SizedBox(height: 14),
                    const _Banner(
                      icon: ParcIcons.warning,
                      text: 'Faites le contrôle avant de prendre la route.',
                      bg: ParcColors.pendingBg,
                      fg: ParcColors.pendingText,
                    ),
                  ],
                ],
              ),
            ),
          ),
          JourneyFooter(children: switch (step) {
            _Step.before => [JourneyActionButton(label: 'Faire le contrôle de départ', ready: false, onPressed: () {})],
            _Step.departure => [
                ParcPrimaryButton(
                  label: 'Faire le contrôle de départ',
                  onPressed: () => context.push(Routes.selfDrivePreparation(m.id)),
                ),
              ],
            _Step.end => [
                ParcPrimaryButton(
                  label: 'Faire le contrôle de fin',
                  onPressed: () => context.push(Routes.selfDriveArrival(m.id)),
                ),
                DangerSoftButton(
                  label: 'Signaler un problème',
                  onPressed: () => context.push(Routes.requestTracking(m.id)),
                ),
              ],
            _Step.done => [
                ParcPrimaryButton(label: 'Voir la fin de mission', onPressed: () => context.push(Routes.requestEnd(m.id))),
              ],
          }),
        ],
      ),
    );
  }
}

/// State of one check: to do (orange), not yet (grey) or done (green), with its detail line.
class _Check {
  const _Check.todo(this.detail) : chip = 'À faire', bg = ParcColors.pendingBg, fg = ParcColors.pendingText;
  const _Check.waiting(this.detail) : chip = 'Pas encore', bg = ParcColors.dividerSoft, fg = ParcColors.textMuted;
  const _Check.done(this.detail) : chip = 'Fait', bg = ParcColors.successBg, fg = ParcColors.success;

  final String detail;
  final String chip;
  final Color bg;
  final Color fg;
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.index, required this.title, required this.check});

  final int index;
  final String title;
  final _Check check;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(color: check.bg, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Text('$index', style: parcText(13, weight: 800, color: check.fg)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: parcText(14, weight: 800)),
              Text(check.detail, style: parcText(12, color: ParcColors.textMuted)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: check.bg, borderRadius: BorderRadius.circular(999)),
          child: Text(check.chip, style: parcText(12, weight: 800, color: check.fg)),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text, required this.bg, required this.fg});

  final String icon;
  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          ParcIcon(icon, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: parcText(13, weight: 700, color: fg))),
        ],
      ),
    );
  }
}

/// Dark header of the mission, as on D08.
class _Header extends StatelessWidget {
  const _Header({required this.mission, required this.chip, required this.dot});

  final Mission mission;
  final String chip;
  final Color dot;

  @override
  Widget build(BuildContext context) {
    final m = mission;
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      color: ParcColors.navy,
      padding: EdgeInsets.fromLTRB(20, 20 + top, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ParcHeaderBackButton(
                semanticLabel: 'Retour',
                onPressed: () => requestBack(context, Routes.myRequests),
                icon: const ParcIcon(ParcIcons.back, size: 20, color: ParcColors.surface),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: ParcColors.headerChip, borderRadius: BorderRadius.circular(999)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Flexible(child: Text(chip, style: parcText(12, weight: 800, color: ParcColors.surface))),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 52),
            ],
          ),
          const SizedBox(height: 14),
          Text('${m.number} · Destination', style: parcText(13, color: ParcColors.onDarkMuted)),
          Semantics(
            header: true,
            child: Text(m.destination, style: parcText(30, weight: 800, color: ParcColors.surface, letterSpacing: -0.5)),
          ),
          if (m.purpose != null) Text(m.purpose!, style: parcText(13, color: ParcColors.onDarkMuted)),
        ],
      ),
    );
  }
}
