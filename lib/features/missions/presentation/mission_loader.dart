import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/theme/parcsur_colors.dart';
import '../../../core/widgets/parc_buttons.dart';
import '../../../core/widgets/parc_error_alert.dart';
import '../data/missions_providers.dart';
import '../domain/mission.dart';

/// Who goes through the check screens (Mob-C05…C10): the driver, or the requester who drives a mission without
/// driver (Mob-D12, decision of 30/11/2026). Same screens; the data source and the routes differ.
class MissionJourney {
  const MissionJourney._({required this.requesterDrives});

  static const driver = MissionJourney._(requesterDrives: false);
  static const selfDrive = MissionJourney._(requesterDrives: true);

  final bool requesterDrives;

  /// The journey of the screen: [selfDrive] under a [MissionJourneyScope], else [driver].
  static MissionJourney of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MissionJourneyScope>()?.journey ?? driver;

  ProviderListenable<AsyncValue<Mission?>> mission(String id) =>
      requesterDrives ? requesterMissionByIdProvider(id) : missionByIdProvider(id);

  /// Reloads the missions after a check.
  void refresh(WidgetRef ref) => ref.invalidate(requesterDrives ? requesterMissionsProvider : missionsProvider);

  String validation(String id) => requesterDrives ? Routes.selfDriveValidation(id) : Routes.departureValidation(id);
  String endCheck(String id) => requesterDrives ? Routes.selfDriveEndCheck(id) : Routes.endCheck(id);
  String closure(String id) => requesterDrives ? Routes.selfDriveClosure(id) : Routes.closure(id);

  /// Once the departure is validated: the mission in progress (C07), or D12 for the requester.
  String afterDeparture(String id) => requesterDrives ? Routes.selfDriveMission(id) : Routes.inProgress(id);

  /// « Retour à l'accueil »: the driver or requester home.
  String get home => requesterDrives ? Routes.requesterHome : Routes.missions;
}

/// Marks the check screens as the requester's journey (routes under `/demandes/:id/mission`).
class MissionJourneyScope extends InheritedWidget {
  const MissionJourneyScope({super.key, required this.journey, required super.child});

  final MissionJourney journey;

  @override
  bool updateShouldNotify(MissionJourneyScope oldWidget) => journey != oldWidget.journey;
}

/// Resolves a mission (or pending request) by id for the journey screens:
/// spinner while loading, message when it is no longer assigned.
class MissionLoader extends ConsumerWidget {
  const MissionLoader({super.key, required this.missionId, required this.builder});

  final String missionId;
  final Widget Function(BuildContext context, Mission mission) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final journey = MissionJourney.of(context);
    final async = ref.watch(journey.mission(missionId));
    final mission = async.value;
    if (mission != null) return builder(context, mission);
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
                    ParcErrorAlert(
                      message: async.hasError
                          ? 'Impossible de charger la mission.'
                          : 'Cette mission ne vous est plus attribuée.',
                    ),
                    const SizedBox(height: 12),
                    ParcOutlinedButton(label: "Retour à l'accueil", height: 46, onPressed: () => context.go(journey.home)),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Back navigation of the journey: previous screen, or the driver (requester) home.
void journeyBack(BuildContext context) =>
    context.canPop() ? context.pop() : context.go(MissionJourney.of(context).home);
