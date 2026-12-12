import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import '../services/location_service.dart';
import 'package:latlong2/latlong.dart';

/// Made-up sample data for Explore, Missions, Collections and Profile,
/// like SampleDashboardRepository does for the dashboard. Replace each
/// getter with a Firestore query when that feature's collection exists.
class SampleContentRepository {
  const SampleContentRepository();

  /// The real hidden gems of Batangas City (plan D1), collected by the team
  /// in December 2026. They are uploaded once to Firestore `places/{id}`
  /// (see ContentProvider.uploadPlaces) and also used as the fallback list
  /// until Firestore has them.
  ///
  /// The ids p1, p2, p4 and p5 keep their categories from the old sample
  /// places, so the Mystery clues and tests stay valid.
  List<Place> places() => [
        _place('p1', 'Unang Palengke (Lumang Palengke)', GemCategory.streetFood,
            'The old public market, full of affordable Batangueño meals, kakanin and street food from independent vendors.',
            13.757033754464372, 121.05532449118702),
        _place('p2', 'Kape?', GemCategory.smallBusiness,
            'A neighborhood coffee shop for a slow cup and a relaxing break, run as a local business.',
            13.760601814600797, 121.05898238669009),
        _place('p3', 'NG Wanam Food House', GemCategory.smallBusiness,
            'A local food house serving affordable Filipino meals and home-style dishes.',
            13.757526269948837, 121.05533592038363),
        _place('p4', 'Minor Basilica of the Immaculate Conception', GemCategory.cultural,
            'A historic church with roots in the Spanish colonial period, and a landmark of the city\'s Catholic heritage.',
            13.754404880350062, 121.05922033996809),
        _place('p5', 'New Batangas City Public Market', GemCategory.streetFood,
            'Food stalls and small eateries with affordable Filipino meals, traditional snacks and local specialties.',
            13.749927661092363, 121.05563286859129),
        _place('p6', 'Kakang Emong\'s Place Lomi Haus', GemCategory.streetFood,
            'Known for Batangas-style lomi and chami: a hearty bowl of traditional Batangueño noodles.',
            13.80370226792078, 121.0886518382164),
        _place('p7', 'AA\'s Lomi House', GemCategory.streetFood,
            'Batangas-style lomi with generous toppings, plus other Filipino comfort food.',
            13.792535404515597, 121.07159931181039),
        _place('p8', 'Thread Setter', GemCategory.smallBusiness,
            'Handmade macramé and woven pieces, made and sold by a local crafts business.',
            13.778824544997677, 121.07205497785803),
        _place('p9', 'Ann\'s Home Cakes and Pastries', GemCategory.smallBusiness,
            'Homemade-style carrot cake, red velvet and other baked treats, good for pasalubong.',
            13.774055499168364, 121.06600845581363),
        _place('p10', 'Museo Puntong Batangan', GemCategory.cultural,
            'A local history museum about Batangas City\'s heritage, artifacts and the everyday life of Batangueños.',
            13.754960048201564, 121.05839416314886),
        _place('p11', 'Plaza Mabini', GemCategory.cultural,
            'A public plaza named after the revolutionary hero Apolinario Mabini, and a classic town gathering place.',
            13.755377832308463, 121.05907909569001),
        _place('p12', 'Montemaria Pilgrimage and Conference Center', GemCategory.cultural,
            'A pilgrimage site with the Mother of All Asia monument, overlooking Batangas Bay.',
            13.64258133320564, 121.04316233856598),
        _place('p13', 'Acosta-Pastor Ancestral House', GemCategory.cultural,
            'A historic ancestral home showing how prominent Batangueño families lived in earlier generations.',
            13.758895741762377, 121.05940602704025),
        _place('p14', 'Borbon-Rosales Ancestral House', GemCategory.cultural,
            'An ancestral home tied to prominent Batangas City families, with architecture from past generations.',
            13.755939968704805, 121.0599237960562),
        _place('p15', 'Laurel Park', GemCategory.cultural,
            'A public park and historical landmark named after the Laurel family, at the Capitol Site.',
            13.766810205921313, 121.06321656567424),
        _place('p16', 'Batangas Provincial Capitol', GemCategory.cultural,
            'The provincial government landmark, part of the province\'s political and architectural history.',
            13.765497203990245, 121.06422507628358),
        _place('p17', 'Pedestrian Museum: Hilltop', GemCategory.cultural,
            'An overpass turned into a gallery, with murals and displays on the city\'s history, sea life and traditions.',
            13.764084589525861, 121.0588988608393),
        _place('p18', 'Pedestrian Museum: Diversion Road', GemCategory.cultural,
            'One of the city\'s pedestrian museums: an overpass with murals on local history and culture.',
            13.790525643309776, 121.06107895335893),
        _place('p19', 'Pedestrian Museum: Alangilan', GemCategory.cultural,
            'One of the city\'s pedestrian museums: an overpass with murals on local history and culture.',
            13.78725040126538, 121.06936110457748),
      ];

  List<Mission> missions() => const [
        Mission(
          id: 'd1',
          title: 'Try a street food vendor you’ve never visited',
          detail: 'Any vendor within 2 km',
          points: 50,
          period: MissionPeriod.daily,
        ),
        Mission(
          id: 'd2',
          title: 'Share one story about a local spot',
          detail: 'At least one photo',
          points: 30,
          period: MissionPeriod.daily,
        ),
        Mission(
          id: 'd3',
          title: 'Support one local business',
          detail: 'Tap Support on a place you love',
          points: 20,
          period: MissionPeriod.daily,
          done: 1,
        ),
        Mission(
          id: 'w1',
          title: 'Visit 3 independent businesses',
          detail: 'Check in at each place',
          points: 150,
          period: MissionPeriod.weekly,
          done: 1,
          goal: 3,
        ),
        Mission(
          id: 'w2',
          title: 'Add a photo to a Neighborhood Collection',
          detail: 'A then or now photo',
          points: 100,
          period: MissionPeriod.weekly,
        ),
        Mission(
          id: 'w3',
          title: 'Complete 5 daily missions',
          detail: 'Any 5 this week',
          points: 120,
          period: MissionPeriod.weekly,
          done: 2,
          goal: 5,
        ),
      ];

  /// Badge definitions. Whether each one is earned is worked out per user
  /// by ContentProvider.badges.
  List<MissionBadge> badges() => const [
        MissionBadge(
          id: 'first_story',
          name: 'First Story',
          icon: 'story',
          rule: BadgeRule.storiesShared,
          minimum: 1,
          howTo: 'Post 1 story.',
        ),
        MissionBadge(
          id: 'street_food_scout',
          name: 'Street Food Scout',
          icon: 'food',
          rule: BadgeRule.streetFoodCheckIns,
          minimum: 3,
          howTo: 'Check in at 3 street food spots.',
        ),
        MissionBadge(
          id: 'local_patron',
          name: 'Local Patron',
          icon: 'support',
          rule: BadgeRule.placesSupported,
          minimum: 3,
          howTo: 'Support 3 businesses.',
        ),
        MissionBadge(
          id: 'mystery_solver',
          name: 'Mystery Solver',
          icon: 'mystery',
          rule: BadgeRule.mysteriesSolved,
          minimum: 1,
          howTo: 'Solve 1 Mystery Mission.',
        ),
        MissionBadge(
          id: 'historian',
          name: 'Historian',
          icon: 'history',
          rule: BadgeRule.culturalCheckIns,
          minimum: 3,
          howTo: 'Check in at 3 cultural spots.',
        ),
        MissionBadge(
          id: 'legend',
          name: 'Legend',
          icon: 'legend',
          rule: BadgeRule.points,
          minimum: 500,
          howTo: 'Earn 500 points.',
        ),
      ];

  /// Points already earned (sample). Level = every 100 points.
  int points() => 240;

  /// Neighborhood Transformation collections that come with the app: real
  /// Batangas City landmarks, with dates from the city and provincial
  /// governments, the Philippine Ports Authority and published histories.
  /// They are always shown, before the collections users start, and users
  /// can add their own photos to them.
  List<TransformationCollection> collections() => const [
        TransformationCollection(
          id: '${builtInCollectionPrefix}basilica',
          title: 'Minor Basilica of the Immaculate Conception',
          kind: CollectionKind.city,
          placeId: 'p4',
          timeline: [
            TimelineEntry(
              year: 1581,
              caption: 'Fr. Diego Mojica, an Augustinian, builds the first church on this site.',
            ),
            TimelineEntry(
              year: 1857,
              caption: 'The present church is completed. It still stands today.',
            ),
            TimelineEntry(
              year: 1948,
              caption: 'Pope Pius XII names it a minor basilica, the second in the Philippines.',
            ),
            TimelineEntry(
              year: 1950,
              caption: 'An old postcard labeled "Church, Batangas, P.I." It is undated; '
                  'the library places it around the 1950s.',
              asset: 'assets/collections/basilica_1950s.jpg',
              credit: 'Ortigas Foundation Library (OFI-000523)',
            ),
            TimelineEntry(
              year: 2014,
              caption: 'The bell tower and white facade today, facing Plaza Mabini.',
              asset: 'assets/collections/basilica_today.jpg',
              credit: 'Eric Jam, CC BY-SA 3.0, via Wikimedia Commons',
            ),
          ],
        ),
        TransformationCollection(
          id: '${builtInCollectionPrefix}capitol',
          title: 'Batangas Provincial Capitol',
          kind: CollectionKind.city,
          placeId: 'p16',
          timeline: [
            TimelineEntry(
              year: 1914,
              caption: 'Before the Capitol: the old Spanish-era Provincial Government '
                  'Building in the town center, with calesas waiting outside.',
              asset: 'assets/collections/capitol_1914.jpg',
              credit: 'Bureau of Public Works Quarterly Bulletin, July 1914 '
                  '(via Batangas History, Culture and Folklore)',
            ),
            TimelineEntry(
              year: 1926,
              caption: 'The new Capitol rises on the hilltop, still wrapped in scaffolding.',
              asset: 'assets/collections/capitol_1926.jpg',
              credit: 'Annual Report of the Director of Public Works, 1926 '
                  '(via Batangas History, Culture and Folklore)',
            ),
            TimelineEntry(
              year: 1935,
              caption: 'From the air: the finished Capitol stands among open fields, '
                  'outside the town proper.',
              asset: 'assets/collections/capitol_1935.jpg',
              credit: 'United States National Archives, 1935 '
                  '(via Batangas History, Culture and Folklore)',
            ),
            TimelineEntry(
              year: 2025,
              caption: 'Today: the same building with its plaza and fountains, '
                  'now surrounded by the city.',
              asset: 'assets/collections/capitol_today.jpg',
            ),
          ],
        ),
        TransformationCollection(
          id: '${builtInCollectionPrefix}plaza_mabini',
          title: 'Plaza Mabini',
          kind: CollectionKind.city,
          placeId: 'p11',
          timeline: [
            TimelineEntry(
              year: 1915,
              caption: 'Plaza Mabini is inaugurated on July 25.',
            ),
            TimelineEntry(
              year: 1951,
              caption: 'The modern plaza is built, with a bust of Apolinario Mabini at its center.',
            ),
            TimelineEntry(
              year: 1993,
              caption: 'Renovated with Philippine Tourism Authority funds. '
                  'The two old fountains run again.',
            ),
            TimelineEntry(
              year: 2012,
              caption: 'Palms, lamp posts and a fountain lead to the Mabini monument.',
              asset: 'assets/collections/plaza_mabini_2012.jpg',
            ),
            TimelineEntry(
              year: 2025,
              caption: 'Repaved in wide curves of yellow and grey, '
                  'with a steel pavilion beside the monument.',
              asset: 'assets/collections/plaza_mabini_recent.jpg',
            ),
          ],
        ),
        TransformationCollection(
          id: '${builtInCollectionPrefix}port',
          title: 'Batangas Port',
          kind: CollectionKind.city,
          timeline: [
            TimelineEntry(
              year: 1956,
              caption: 'The Batangas pier is declared a national port.',
            ),
            TimelineEntry(
              year: 2005,
              caption: 'From the air: new port land is built out into Batangas Bay.',
              asset: 'assets/collections/port_2005.jpg',
            ),
            TimelineEntry(
              year: 2008,
              caption: 'Phase II of the container port opens in January.',
            ),
            TimelineEntry(
              year: 2024,
              caption: 'A new passenger terminal opens on April 26, '
                  'with room for 8,000 passengers.',
              asset: 'assets/collections/port_today.jpg',
              credit: 'Philippine Ship Spotters\' Society (PSSS Aerials)',
            ),
          ],
        ),
        TransformationCollection(
          id: '${builtInCollectionPrefix}downtown',
          title: 'Batangas City downtown',
          kind: CollectionKind.city,
          placeId: 'p1',
          timeline: [
            TimelineEntry(
              year: 1909,
              caption: 'The Municipal Hall opens on June 19, at the heart of the town.',
            ),
            TimelineEntry(
              year: 1969,
              caption: 'Batangas becomes a city on July 23.',
            ),
            TimelineEntry(
              year: 1970,
              label: 'For decades',
              caption: 'The Lumang Palengke (old public market) is the center of '
                  'downtown trade. It is still open today.',
            ),
            TimelineEntry(
              year: 2014,
              label: 'Later',
              caption: 'Bay City Mall on D. Silang Street and the New Batangas City '
                  'Public Market in Cuta, along Pastor Road, become shopping stops '
                  'for the whole city.',
            ),
            TimelineEntry(
              year: 2020,
              caption: 'The city council takes up a proposal to renovate Bay City Mall.',
            ),
          ],
        ),
      ];
}

/// Downtown Batangas City (Plaza Mabini). Distances are measured from here
/// while the phone's location isn't known.
const cityCenterLat = 13.755377832308463;
const cityCenterLng = 121.05907909569001;

/// Distance from downtown, used until GPS gives the real distance.
double distanceFromCenterKm(double lat, double lng) =>
    distanceBetweenKm(const LatLng(cityCenterLat, cityCenterLng), LatLng(lat, lng));

Place _place(String id, String name, GemCategory category, String blurb, double lat, double lng) =>
    Place(
      id: id,
      name: name,
      category: category,
      blurb: blurb,
      lat: lat,
      lng: lng,
      distanceKm: distanceFromCenterKm(lat, lng),
      storyCount: 0,
    );
