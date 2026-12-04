enum ParkingAvailabilityStatus {
  unknown('unknown', 'Unknown'),
  available('available', 'Available'),
  fillingUp('filling-up', 'Filling up'),
  veryBusy('very-busy', 'Very busy'),
  full('full', 'Full');

  const ParkingAvailabilityStatus(this.id, this.label);

  final String id;
  final String label;
}

ParkingAvailabilityStatus? parkingAvailabilityStatusFromId(String? id) {
  if (id == null) return null;
  for (final status in ParkingAvailabilityStatus.values) {
    if (status.id == id) return status;
  }
  return null;
}

class OccupancyReport {
  const OccupancyReport({
    required this.lotId,
    required this.status,
    required this.reportedAt,
    this.tip,
  });

  final String lotId;
  final ParkingAvailabilityStatus status;
  final DateTime reportedAt;
  final String? tip;

  Map<String, dynamic> toJson() => {
    'lotId': lotId,
    'status': status.id,
    'reportedAt': reportedAt.toUtc().toIso8601String(),
    if (tip != null) 'tip': tip,
  };

  static OccupancyReport? fromJson(Map<String, dynamic> json) {
    final lotId = json['lotId'];
    final statusId = json['status'];
    final timestamp = json['reportedAt'];
    if (statusId is! String || timestamp is! String) return null;
    final status = parkingAvailabilityStatusFromId(statusId);
    final reportedAt = DateTime.tryParse(timestamp);
    if (lotId is! String ||
        lotId.isEmpty ||
        status == null ||
        reportedAt == null) {
      return null;
    }
    return OccupancyReport(
      lotId: lotId,
      status: status,
      reportedAt: reportedAt,
      tip: json['tip'] is String ? json['tip'] as String : null,
    );
  }
}
