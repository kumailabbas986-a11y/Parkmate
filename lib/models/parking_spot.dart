class ParkingSpot {
  const ParkingSpot({
    required this.id,
    required this.name,
    required this.landmark,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.hourlyRate,
    required this.availableSpaces,
    required this.totalSpaces,
    required this.rating,
    required this.isCovered,
    required this.vehicleTypes,
    this.university,
  });

  final String id;
  final String name;
  final String landmark;
  final String address;
  final double latitude;
  final double longitude;
  final int hourlyRate;
  final int availableSpaces;
  final int totalSpaces;
  final double rating;
  final bool isCovered;
  final String vehicleTypes;
  final String? university;

  String get typeLabel => isCovered ? 'Covered' : 'Outdoor';

  String get availabilityLabel =>
      availableSpaces == 0 ? 'Full' : '$availableSpaces spaces left';

  List<String> get vehicleList => vehicleTypes
      .split(',')
      .map((type) => type.trim())
      .where((type) => type.isNotEmpty)
      .toList();

  factory ParkingSpot.fromJson(Map<String, dynamic> json) {
    return ParkingSpot(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Parking',
      landmark: json['landmark'] as String? ?? '',
      address: json['address'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      hourlyRate: (json['hourlyRate'] as num?)?.round() ?? 0,
      availableSpaces: (json['availableSpaces'] as num?)?.round() ?? 0,
      totalSpaces: (json['totalSpaces'] as num?)?.round() ?? 0,
      rating: (json['rating'] as num?)?.toDouble() ?? 0,
      isCovered: json['isCovered'] as bool? ?? false,
      vehicleTypes: json['vehicleTypes'] as String? ?? 'Car',
      university: json['university'] as String?,
    );
  }

  ParkingSpotDraft toDraft() => ParkingSpotDraft.fromSpot(this);

  ParkingSpot copyWith({int? availableSpaces}) {
    return ParkingSpot(
      id: id,
      name: name,
      landmark: landmark,
      address: address,
      latitude: latitude,
      longitude: longitude,
      hourlyRate: hourlyRate,
      availableSpaces: availableSpaces ?? this.availableSpaces,
      totalSpaces: totalSpaces,
      rating: rating,
      isCovered: isCovered,
      vehicleTypes: vehicleTypes,
      university: university,
    );
  }
}

class ParkingSpotDraft {
  const ParkingSpotDraft({
    required this.name,
    required this.landmark,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.hourlyRate,
    required this.totalSpaces,
    required this.rating,
    required this.isCovered,
    required this.vehicleTypes,
    this.university,
  });

  final String name;
  final String landmark;
  final String address;
  final double latitude;
  final double longitude;
  final int hourlyRate;
  final int totalSpaces;
  final double rating;
  final bool isCovered;
  final String vehicleTypes;
  final String? university;

  factory ParkingSpotDraft.fromSpot(ParkingSpot spot) {
    return ParkingSpotDraft(
      name: spot.name,
      landmark: spot.landmark,
      address: spot.address,
      latitude: spot.latitude,
      longitude: spot.longitude,
      hourlyRate: spot.hourlyRate,
      totalSpaces: spot.totalSpaces,
      rating: spot.rating,
      isCovered: spot.isCovered,
      vehicleTypes: spot.vehicleTypes,
      university: spot.university,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name.trim(),
      'landmark': landmark.trim(),
      'address': address.trim(),
      'latitude': latitude,
      'longitude': longitude,
      'hourlyRate': hourlyRate,
      'totalSpaces': totalSpaces,
      'rating': rating,
      'isCovered': isCovered,
      'vehicleTypes': vehicleTypes,
      'university': university,
    };
  }
}
