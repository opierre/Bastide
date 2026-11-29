import 'package:bastide/features/properties/domain/property.dart';

/// The frame's résidence principale (`15-synthese.md` §Biens, card 1).
Property testProperty({
  String id = 'p1',
  String label = 'Appartement Lyon 3e',
  String? address,
  PropertyKind kind = PropertyKind.primaryResidence,
  int marketValueMinor = 42000000,
  DateTime? valuedOn,
  int ownershipBps = 10000,
  int? acquisitionPriceMinor = 38500000,
  DateTime? acquiredOn,
  bool archived = false,
  int userShareValueMinor = 42000000,
  int? acquisitionDeltaMinor = 3500000,
}) => Property(
  id: id,
  label: label,
  address: address,
  kind: kind,
  marketValueMinor: marketValueMinor,
  valuedOn: valuedOn ?? DateTime(2026, 1, 12),
  ownershipBps: ownershipBps,
  acquisitionPriceMinor: acquisitionPriceMinor,
  acquiredOn: acquiredOn ?? DateTime(2023, 9, 1),
  archived: archived,
  currency: 'EUR',
  userShareValueMinor: userShareValueMinor,
  acquisitionDeltaMinor: acquisitionDeltaMinor,
);

/// The frame's locatif held at 50 % (`15-synthese.md` §Biens, card 2).
Property testStudio({bool archived = false, String? address}) => testProperty(
  id: 'p2',
  label: 'Studio Villeurbanne',
  address: address,
  kind: PropertyKind.rental,
  marketValueMinor: 14500000,
  valuedOn: DateTime(2026, 3, 5),
  ownershipBps: 5000,
  acquisitionPriceMinor: 13200000,
  acquiredOn: DateTime(2021, 6, 14),
  archived: archived,
  userShareValueMinor: 7250000,
  acquisitionDeltaMinor: 650000,
);
