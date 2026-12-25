class HospitalModel {
  final int id;
  final String name;
  final double latitude;
  final double longitude;
  final String? address;
  final String? phone;
  final double distanceKm;

  const HospitalModel({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.address,
    this.phone,
    this.distanceKm = 0,
  });

  factory HospitalModel.fromJson(Map<String, dynamic> json) {
    return HospitalModel(
      id: (json['id'] as num).toInt(),
      name: json['name']?.toString() ?? 'Hospital',
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      address: json['address']?.toString(),
      phone: json['phone']?.toString(),
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0,
    );
  }

  HospitalModel copyWith({double? distanceKm}) => HospitalModel(
        id: id,
        name: name,
        latitude: latitude,
        longitude: longitude,
        address: address,
        phone: phone,
        distanceKm: distanceKm ?? this.distanceKm,
      );

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      'phone': phone,
      'distanceKm': distanceKm,
    };
  }
}
