/// The cars you can buy in the showroom. Plain Dart: colours are ARGB ints.
enum CarStyle { hatchback, sedan, suv, muscle, sports }

/// Converts world units per second to the km/h shown on screen.
const double kmhPerUnit = 0.3;

class CarModel {
  const CarModel({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.maxSpeed,
    required this.acceleration,
    required this.turnRate,
    required this.length,
    required this.width,
    required this.color,
    required this.style,
  });

  final String id;
  final String name;
  final String description;
  final int price;

  /// Top speed on the road, in world units per second.
  final double maxSpeed;
  final double acceleration;
  final double turnRate;

  final double length;
  final double width;

  /// Factory paint colour (ARGB).
  final int color;
  final CarStyle style;

  int get topSpeedKmh => (maxSpeed * kmhPerUnit).round();
}

const carCatalog = <CarModel>[
  CarModel(
    id: 'hatch',
    name: 'هاتشباك',
    description: 'سيارة صغيرة وخفيفة، سيارتك الأولى',
    price: 0,
    maxSpeed: 430,
    acceleration: 300,
    turnRate: 2.8,
    length: 46,
    width: 26,
    color: 0xFF4FC3F7,
    style: CarStyle.hatchback,
  ),
  CarModel(
    id: 'sedan',
    name: 'سيدان عائلية',
    description: 'سيدان مريحة واعتمادية، تمشي معك في كل المشاوير',
    price: 1500,
    maxSpeed: 500,
    acceleration: 340,
    turnRate: 2.6,
    length: 54,
    width: 28,
    color: 0xFFECEFF1,
    style: CarStyle.sedan,
  ),
  CarModel(
    id: 'suv',
    name: 'جيب الصحراء',
    description: 'دفع رباعي قوي، أسرع من غيره خارج الشارع',
    price: 3000,
    maxSpeed: 480,
    acceleration: 320,
    turnRate: 2.3,
    length: 56,
    width: 32,
    color: 0xFFC8A96E,
    style: CarStyle.suv,
  ),
  CarModel(
    id: 'muscle',
    name: 'مسل كار V8',
    description: 'سيارة أمريكية عضلية بمحرك V8 وخطوط سباق',
    price: 6000,
    maxSpeed: 640,
    acceleration: 460,
    turnRate: 2.4,
    length: 58,
    width: 30,
    color: 0xFFC62828,
    style: CarStyle.muscle,
  ),
  CarModel(
    id: 'sports',
    name: 'سوبر كار',
    description: 'أسرع سيارة في المدينة',
    price: 12000,
    maxSpeed: 760,
    acceleration: 560,
    turnRate: 2.9,
    length: 54,
    width: 29,
    color: 0xFFFFC107,
    style: CarStyle.sports,
  ),
];

/// Paint colours offered in the showroom, on top of each car's own colour.
const paintColors = <int>[
  0xFFFFFFFF,
  0xFF212121,
  0xFF9E9E9E,
  0xFFC62828,
  0xFF1565C0,
  0xFF2E7D32,
  0xFFFF6F00,
  0xFF6A1B9A,
];

CarModel carById(String id) =>
    carCatalog.firstWhere((c) => c.id == id, orElse: () => carCatalog.first);
