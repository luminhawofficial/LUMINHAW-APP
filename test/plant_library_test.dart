import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luminhaw/core/models/plant_record.dart';
import 'package:luminhaw/core/services/local_plant_data_store.dart';
import 'package:luminhaw/core/services/plant_enrichment_service.dart';
import 'package:luminhaw/core/services/plan_entitlement_store.dart';
import 'package:luminhaw/features/garden/add_garden_plant_page.dart';
import 'package:luminhaw/features/garden/garden_page.dart';
import 'package:luminhaw/features/library/library_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _mango = PlantRecord(
  commonName: 'Papaya',
  scientificName: 'Carica papaya',
  category: 'Plants',
  water: '',
  image: '',
  family: 'Caricaceae',
  tagalogName: 'Papaya',
  bisayaName: 'Kapayas',
  source: 'GBIF',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlanEntitlementStore.instance.tier.value = PlanTier.free;
    LocalPlantDataStore.instance.retryLoad();
  });

  testWidgets('Library searches local names without adding garden records', (
    tester,
  ) async {
    final store = LocalPlantDataStore.instance;
    await store.load();
    String? searched;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibraryPage(
            searchCatalog: (query) async {
              searched = query;
              return [_mango];
            },
          ),
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('plant-catalog-search')),
      'Kapayas',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(searched, 'Kapayas');
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Papaya'), findsOneWidget);
    expect(find.text('No photo available'), findsOneWidget);
    expect(find.text('Tagalog: Papaya'), findsOneWidget);
    expect(find.text('Cebuano/Bisaya: Kapayas'), findsOneWidget);
    expect(store.gardenPlantNames.value, isEmpty);
  });

  testWidgets('plant profiles show enrichment without a Garden action', (
    tester,
  ) async {
    PlanEntitlementStore.instance.tier.value = PlanTier.premium;
    PlanEntitlementStore.instance.expiresAt.value = DateTime.now().toUtc().add(
      const Duration(days: 1),
    );
    final store = LocalPlantDataStore.instance;
    await store.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlantDetailPage(
            plant: _mango,
            enrichmentLoader: (_) async => const PlantEnrichment(
              fields: {
                'dailyCare': 'Let the top layer of soil dry before watering.',
                'originHabitat': 'Native to Central America.',
                'soilCompatibility': 'Well-drained soil',
                'wateringFrequency': 'Check soil before watering',
              },
              sources: {
                'dailyCare': 'Lumin AI (Gemini)',
                'originHabitat': 'Lumin AI (Gemini)',
                'soilCompatibility': 'Lumin AI (Gemini)',
                'wateringFrequency': 'Perenual',
              },
              aiGeneratedFields: {
                'dailyCare',
                'originHabitat',
                'soilCompatibility',
              },
              unavailableFields: {'humidity'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Advanced plant information'), findsWidgets);
    expect(find.text('Origin and natural habitat'), findsOneWidget);
    expect(find.text('Native to Central America.'), findsOneWidget);
    expect(find.text('Daily care'), findsOneWidget);
    expect(
      find.text('Let the top layer of soil dry before watering.'),
      findsOneWidget,
    );
    expect(find.text('Well-drained soil'), findsOneWidget);
    expect(find.textContaining('AI-generated estimate'), findsWidgets);
    expect(
      find.textContaining(
        'No reliable details available for: Preferred humidity',
      ),
      findsWidgets,
    );
    expect(find.text('Track This Plant'), findsNothing);
    expect(store.gardenPlantNames.value, isEmpty);
  });

  testWidgets('plant profiles show the actual entered source references', (
    tester,
  ) async {
    const source = 'https://example.com/pechay-care';
    const plant = PlantRecord(
      commonName: 'Pechay',
      scientificName: 'Brassica rapa',
      category: 'Vegetable',
      water: '',
      image: '',
      fieldReferences: {
        'water_requirement': [source],
      },
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PlantDetailPage(
            plant: plant,
            enrichmentLoader: _emptyEnrichment,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sources & references'), findsOneWidget);
    expect(find.text('Water requirements'), findsOneWidget);
    expect(find.text(source), findsOneWidget);
  });

  testWidgets('plant profile shows information before sources and references', (
    tester,
  ) async {
    PlanEntitlementStore.instance.tier.value = PlanTier.premium;
    PlanEntitlementStore.instance.expiresAt.value = DateTime.now().toUtc().add(
      const Duration(days: 1),
    );
    const plant = PlantRecord(
      commonName: 'Pechay',
      scientificName: 'Brassica rapa',
      category: 'Vegetable',
      water: '',
      image: '',
      description: 'A leafy vegetable.',
      source: 'GBIF',
      imageUrl: 'https://example.com/pechay.jpg',
      imageAttribution: 'Plant photographer',
      imageReferenceUrl: 'https://example.com/photo',
      enrichmentSources: {'dailyCare': 'Perenual'},
      fieldReferences: {
        'water_requirement': ['https://example.com/pechay-care'],
      },
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PlantDetailPage(
            plant: plant,
            enrichmentLoader: _pechayEnrichment,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final informationTop = tester.getTopLeft(find.text('Plant information')).dy;
    final aboutTop = tester.getTopLeft(find.text('About this plant')).dy;
    final careTop = tester.getTopLeft(find.text('Basic care')).dy;
    final advancedTop = tester
        .getTopLeft(find.text('Advanced plant information'))
        .dy;
    final sourcesTop = tester.getTopLeft(find.text('Sources & references')).dy;

    expect(informationTop, lessThan(aboutTop));
    expect(aboutTop, lessThan(careTop));
    expect(careTop, lessThan(advancedTop));
    expect(advancedTop, lessThan(sourcesTop));
    expect(find.text('Plant record source'), findsOneWidget);
    expect(find.text('Perenual'), findsOneWidget);
    expect(
      find.text('Photo credit: Plant photographer (cropped to fit)'),
      findsOneWidget,
    );
    expect(
      find.text('Photo source: https://example.com/photo'),
      findsOneWidget,
    );
    expect(find.text('https://example.com/pechay-care'), findsOneWidget);
  });

  testWidgets('manual Garden registration saves initial growth tracking data', (
    tester,
  ) async {
    final store = LocalPlantDataStore.instance;
    await store.load();
    await tester.pumpWidget(const MaterialApp(home: AddGardenPlantPage()));

    await tester.enterText(
      find.byKey(const ValueKey('garden-plant-name')),
      'Papaya',
    );
    await tester.enterText(
      find.byKey(const ValueKey('garden-initial-height')),
      '24',
    );
    await tester.enterText(
      find.byKey(const ValueKey('garden-initial-observation')),
      'First observation',
    );
    await tester.ensureVisible(find.text('Add to My Garden'));
    await tester.tap(find.text('Add to My Garden'));
    await tester.pumpAndSettle();

    expect(store.gardenPlantNames.value, ['Papaya']);
    expect(
      store.gardenPlantDetails.value['Papaya']?['growthStage'],
      'Seedling',
    );
    expect(
      store.gardenPlantDetails.value['Papaya']?['initialObservation'],
      'First observation',
    );
    expect(store.growthEntries.value.single.heightCm, 24);
    expect(store.growthEntries.value.single.notes, 'First observation');
  });

  testWidgets('Garden cards show the saved initial observation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'local_garden_plant_names': ['Papaya'],
      'local_garden_plant_details': jsonEncode({
        'Papaya': {'initialObservation': 'First observation'},
      }),
    });
    final store = LocalPlantDataStore.instance;
    store.retryLoad();
    await store.load();

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: GardenPage())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Initial observation: First observation'), findsOneWidget);
  });
}

Future<PlantEnrichment> _emptyEnrichment(PlantRecord _) async =>
    const PlantEnrichment(
      fields: {},
      sources: {},
      aiGeneratedFields: {},
      unavailableFields: {},
    );

Future<PlantEnrichment> _pechayEnrichment(PlantRecord _) async =>
    const PlantEnrichment(
      fields: {'dailyCare': 'Water when the soil starts to dry.'},
      sources: {'dailyCare': 'Perenual'},
      aiGeneratedFields: {},
      unavailableFields: {},
    );
