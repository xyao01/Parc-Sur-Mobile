import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parc_sur_mobile/core/app_role.dart';
import 'package:parc_sur_mobile/features/auth/domain/mobile_profile.dart';
import 'package:parc_sur_mobile/features/missions/presentation/arrival_screen.dart';
import 'package:parc_sur_mobile/features/missions/presentation/closure_screen.dart';
import 'package:parc_sur_mobile/features/missions/presentation/departure_preparation_screen.dart';
import 'package:parc_sur_mobile/features/missions/presentation/departure_validation_screen.dart';
import 'package:parc_sur_mobile/features/missions/presentation/end_check_screen.dart';
import 'package:parc_sur_mobile/features/requests/domain/vehicle_request.dart';
import 'package:parc_sur_mobile/features/requests/presentation/request_end_screen.dart';
import 'package:parc_sur_mobile/features/requests/presentation/request_tracking_screen.dart';
import 'package:parc_sur_mobile/features/requests/presentation/request_widgets.dart';
import 'package:parc_sur_mobile/features/requests/presentation/requester_home_screen.dart';
import 'package:parc_sur_mobile/features/requests/presentation/self_drive_mission_screen.dart';

import '../../helpers/fake_missions_gateway.dart';
import '../../helpers/fake_requests_gateway.dart';
import '../../helpers/pump_app.dart';

/// Mob-D12 · Mission sans chauffeur (decision of 30/11/2026): the requester drives and does the departure and end
/// checks himself, with the driver's check screens.

const requester = MobileProfile(firstName: 'Koffi', lastName: 'Ouattara', roles: {AppRole.demandeur});

/// Tuesday 3 November 2026, 09:16: D-0156 left at 07:02.
final duringMission = DateTime(2026, 11, 3, 9, 16);

/// `demande_vue` row of D-0156 (validated, without driver).
Map<String, dynamic> selfDriveRequest(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  String at(int day, int h) => today.add(Duration(days: day, hours: h)).toUtc().toIso8601String();
  return {
    ...prototypeRequestRows(now).first,
    'id': 'm-156',
    'numero': 'D-0156',
    'statut': 'validee',
    'avec_chauffeur': false,
    'depart': at(0, 7),
    'retour': at(2, 18),
    'vehicule': 'Toyota Prado · 3302 EA 01',
    'chauffeur': null,
  };
}

FakeRequestsGateway requestsWithSelfDrive(DateTime now) =>
    FakeRequestsGateway(rows: [selfDriveRequest(now), ...prototypeRequestRows(now)]);

const _departure = {'id': 'c-1', 'saisiLe': '2026-11-03T07:02:00.000Z', 'kilometrage': 61480};

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> openD12(WidgetTester tester, FakeMissionsGateway missions, {DateTime? now}) => pumpApp(
      tester,
      location: '/demandes/m-156/mission',
      profile: requester,
      now: now,
      missions: missions,
      requests: requestsWithSelfDrive(now ?? prototypeNow),
    );

void main() {
  test('a mission without driver is followed on D12, a mission with driver on D08', () {
    final selfDrive = VehicleRequest.fromJson(selfDriveRequest(prototypeNow));
    final withDriver = VehicleRequest.fromJson({...selfDriveRequest(prototypeNow), 'avec_chauffeur': true});
    expect(routeForRequest(selfDrive, duringMission), '/demandes/m-156/mission');
    expect(routeForRequest(selfDrive, DateTime(2026, 11, 6)), '/demandes/m-156/mission', reason: 'end check still to do');
    expect(routeForRequest(withDriver, duringMission), '/demandes/m-156/suivi');
  });

  testWidgets('« Suivre ma mission » of a validated mission without driver opens D12', (tester) async {
    await pumpApp(
      tester,
      location: '/demandes/m-156/decision',
      profile: requester,
      missions: FakeMissionsGateway(requesterRows: selfDriveRows(prototypeNow)),
      requests: requestsWithSelfDrive(prototypeNow),
    );
    await tapText(tester, 'Suivre ma mission');
    expect(find.byType(SelfDriveMissionScreen), findsOneWidget);
  });

  testWidgets('on the departure day, D12 asks for the departure check like the prototype', (tester) async {
    final missions = FakeMissionsGateway(requesterRows: selfDriveRows(prototypeNow));
    await openD12(tester, missions);

    expect(find.text('Départ aujourd’hui'), findsOneWidget);
    expect(find.text('D-0156 · Destination'), findsOneWidget);
    expect(find.text('Bouaké'), findsOneWidget);
    expect(find.text('Inspection de dépôts pétroliers'), findsOneWidget);
    expect(find.text('Départ prévu'), findsOneWidget);
    expect(find.text('Mar. 3 nov. 07:00'), findsOneWidget);
    expect(find.text('Retour prévu'), findsOneWidget);
    expect(find.text('Jeu. 5 nov. 18:00'), findsOneWidget);
    expect(find.text('Vous conduisez'), findsOneWidget);
    expect(find.text('Mission sans chauffeur · Toyota Prado · 3302 EA 01'), findsOneWidget);
    expect(find.text('Contrôles du véhicule'), findsOneWidget);
    expect(find.text('Contrôle de départ'), findsOneWidget);
    expect(find.text('Kilométrage, carburant, état du véhicule'), findsOneWidget);
    expect(find.text('À faire'), findsOneWidget);
    expect(find.text('Contrôle de fin'), findsOneWidget);
    expect(find.text('Après le contrôle de départ'), findsOneWidget);
    expect(find.text('Pas encore'), findsOneWidget);
    expect(find.text('Faites le contrôle avant de prendre la route.'), findsOneWidget);
    expect(find.text('Faire le contrôle de départ'), findsOneWidget);
    expect(find.text('Signaler un problème'), findsNothing, reason: 'only once under way');
    expect(missions.fetches, 0, reason: 'no driver call for a requester');
    expect(tester.takeException(), isNull);
  });

  testWidgets('before the departure day, the departure check stays closed', (tester) async {
    await openD12(tester, FakeMissionsGateway(requesterRows: selfDriveRows(prototypeNow, departDay: 2)));

    expect(find.text('Validée'), findsOneWidget);
    expect(find.text('Le jour du départ'), findsOneWidget);
    expect(find.text('Le contrôle de départ s’ouvre le jour du départ.'), findsOneWidget);
    await tapText(tester, 'Faire le contrôle de départ');
    expect(find.byType(DeparturePreparationScreen), findsNothing);
  });

  testWidgets('the departure check is recorded with the driver screens, then D12 asks for the end check', (tester) async {
    final missions = FakeMissionsGateway(requesterRows: selfDriveRows(prototypeNow));
    await openD12(tester, missions);
    await tapText(tester, 'Faire le contrôle de départ');

    expect(find.byType(DeparturePreparationScreen), findsOneWidget);
    expect(find.text('Toyota Prado · 3302 EA 01'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('preparation.odometer')), '61 480');
    await tester.pump();
    for (final label in [
      'Pneus et roue de secours',
      'Feux et clignotants',
      'Documents à bord',
      'Carrosserie sans nouveau dommage',
      'Propreté et équipements',
    ]) {
      await tapText(tester, label);
    }
    await tapText(tester, 'Continuer vers la validation');
    expect(find.byType(DepartureValidationScreen), findsOneWidget);
    await tapText(tester, 'Je confirme que le véhicule est prêt à partir et que les informations saisies sont exactes.');
    await tapText(tester, 'Valider et démarrer la mission');

    final sent = missions.recorded.single;
    expect(sent['missionId'], 'm-156');
    expect(sent['type'], 'depart');
    expect(sent['km'], 61480);
    expect(find.byType(SelfDriveMissionScreen), findsOneWidget);
    expect(find.text('Mission en cours'), findsOneWidget);
    expect(find.text('Fait'), findsOneWidget);
    expect(find.text('Faire le contrôle de fin'), findsOneWidget);
  });

  testWidgets('the end check goes through the arrival, the end check and the closure, then back home', (tester) async {
    final missions = FakeMissionsGateway(requesterRows: selfDriveRows(duringMission, departureCheck: _departure));
    await openD12(tester, missions, now: duringMission);

    expect(find.text('Mission en cours'), findsOneWidget);
    expect(find.text('Mar. 3 nov. 07:02 · 61 480 km'), findsOneWidget);
    expect(find.text('Au retour, avant de rendre le véhicule'), findsOneWidget);
    await tapText(tester, 'Faire le contrôle de fin');

    expect(find.byType(ArrivalScreen), findsOneWidget);
    await tester.enterText(find.byKey(const Key('arrival.odometer')), '61836');
    await tester.pump();
    await tapText(tester, "Enregistrer l'arrivée");
    expect(find.byType(EndCheckScreen), findsOneWidget);
    await tapText(tester, 'Continuer vers la clôture');
    expect(find.byType(ClosureScreen), findsOneWidget);
    await tapText(tester, "Je confirme la fin de la mission et l'exactitude des informations ci-dessus.");
    await tapText(tester, 'Clôturer la demande');

    final sent = missions.recorded.single;
    expect(sent['missionId'], 'm-156');
    expect(sent['type'], 'retour');
    expect(sent['km'], 61836);
    expect(find.text('Fin de mission enregistrée'), findsOneWidget);
    await tapText(tester, "Retour à l'accueil");
    expect(find.byType(RequesterHomeScreen), findsOneWidget);
  });

  testWidgets('under way, « Signaler un problème » opens the mission tracking (D08)', (tester) async {
    await openD12(
      tester,
      FakeMissionsGateway(requesterRows: selfDriveRows(duringMission, departureCheck: _departure)),
      now: duringMission,
    );
    await tapText(tester, 'Signaler un problème');
    expect(find.byType(RequestTrackingScreen), findsOneWidget);
  });

  testWidgets('both checks done: « Voir la fin de mission »', (tester) async {
    final missions = FakeMissionsGateway(
      requesterRows: selfDriveRows(
        duringMission,
        departureCheck: _departure,
        returnCheck: const {'id': 'c-2', 'saisiLe': '2026-11-05T18:05:00.000Z', 'kilometrage': 61812},
      ),
    );
    await openD12(tester, missions, now: duringMission);

    expect(find.text('Mission terminée'), findsOneWidget);
    expect(find.text('Jeu. 5 nov. 18:05 · 61 812 km'), findsOneWidget);
    expect(find.text('Fait'), findsNWidgets(2));
    await tapText(tester, 'Voir la fin de mission');
    expect(find.byType(RequestEndScreen), findsOneWidget);
  });

  testWidgets('a mission no longer open (closed or past) shows the end of mission', (tester) async {
    await openD12(tester, FakeMissionsGateway(requesterRows: const []));
    expect(find.byType(RequestEndScreen), findsOneWidget);
  });
}
