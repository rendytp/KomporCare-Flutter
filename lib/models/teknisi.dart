import 'layanan.dart' show asDouble, asInt;
import 'pesanan.dart' show OrderItem;

double? _d(dynamic v) => v == null ? null : asDouble(v);
int? _i(dynamic v) => v == null ? null : asInt(v);

class TechProfile {
  TechProfile({
    required this.name,
    required this.email,
    required this.phone,
    required this.available,
    required this.verified,
    required this.city,
    this.areas,
    required this.experienceYear,
    required this.ratingAvg,
    required this.totalJobs,
  });

  final String name;
  final String email;
  final String phone;
  final bool available;
  final bool verified;
  final String city;
  final String? areas;
  final int experienceYear;
  final double ratingAvg;
  final int totalJobs;

  String get firstName => name.trim().split(' ').first;

  factory TechProfile.fromJson(Map<String, dynamic> j) => TechProfile(
        name: j['name'] as String,
        email: (j['email'] as String?) ?? '',
        phone: (j['phone'] as String?) ?? '',
        available: j['available'] == true,
        verified: j['verified'] == true,
        city: (j['service_city'] as String?) ?? '-',
        areas: j['service_areas'] as String?,
        experienceYear: asInt(j['experience_year']),
        ratingAvg: asDouble(j['rating_avg']),
        totalJobs: asInt(j['total_jobs']),
      );
}

class TechPart {
  TechPart({required this.name, required this.qty, required this.price});

  final String name;
  final int qty;
  final double price;

  double get amount => price * qty;

  factory TechPart.fromJson(Map<String, dynamic> j) =>
      TechPart(name: j['name'] as String, qty: asInt(j['qty']), price: asDouble(j['price']));

  Map<String, dynamic> toJson() => {'name': name, 'qty': qty, 'price': price};
}

class TechJob {
  TechJob({
    required this.orderCode,
    required this.status,
    required this.scheduledAt,
    this.completedAt,
    required this.serviceName,
    required this.extraItems,
    required this.items,
    this.durationMin,
    required this.customerName,
    required this.address,
    required this.addressLabel,
    this.distanceKm,
    this.etaMinutes,
    required this.subtotal,
    required this.transportFee,
    required this.totalPrice,
    required this.finished,
    this.paymentStatus,
    this.paymentType,
    this.paymentMethod,
    this.customerPhone,
    this.complaintNote,
    this.destLat,
    this.destLng,
    this.techLat,
    this.techLng,
    this.parts = const [],
    this.checks = const [],
  });

  final String orderCode;
  final String status;
  final DateTime scheduledAt;
  final DateTime? completedAt;
  final String serviceName;
  final int extraItems;
  final List<OrderItem> items;
  final int? durationMin;
  final String customerName;
  final String address;
  final String addressLabel;
  final double? distanceKm;
  final int? etaMinutes;
  final double subtotal;
  final double transportFee;
  final double totalPrice;
  final bool finished;
  final String? paymentStatus;
  final String? paymentType;
  final String? paymentMethod;

  // hanya pada detail
  final String? customerPhone;
  final String? complaintNote;
  final double? destLat;
  final double? destLng;
  final double? techLat;
  final double? techLng;
  final List<TechPart> parts;
  final List<String> checks;

  bool get hasDestination => destLat != null && destLng != null;
  bool get hasTechLocation => techLat != null && techLng != null;
  bool get isPaid => paymentStatus == 'paid';
  String get customerFirstName => customerName.trim().split(' ').first;
  String get title => extraItems > 0 ? '$serviceName +$extraItems' : serviceName;

  factory TechJob.fromJson(Map<String, dynamic> j) {
    final dest = j['destination'] as Map<String, dynamic>?;
    final tech = j['technician_location'] as Map<String, dynamic>?;
    return TechJob(
      orderCode: j['order_code'] as String,
      status: j['status'] as String,
      scheduledAt: DateTime.parse(j['scheduled_at'] as String),
      completedAt:
          j['completed_at'] == null ? null : DateTime.parse(j['completed_at'] as String),
      serviceName: (j['service_name'] as String?) ?? '-',
      extraItems: asInt(j['extra_items']),
      items: ((j['items'] as List?) ?? [])
          .map((e) => OrderItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      durationMin: _i(j['est_duration_min']),
      customerName: (j['customer_name'] as String?) ?? '',
      address: (j['address'] as String?) ?? '',
      addressLabel: (j['address_label'] as String?) ?? '',
      distanceKm: _d(j['distance_km']),
      etaMinutes: _i(j['eta_minutes']),
      subtotal: asDouble(j['subtotal']),
      transportFee: asDouble(j['transport_fee']),
      totalPrice: asDouble(j['total_price']),
      finished: j['finished'] == true,
      paymentStatus: j['payment_status'] as String?,
      paymentType: j['payment_type'] as String?,
      paymentMethod: j['payment_method'] as String?,
      customerPhone: j['customer_phone'] as String?,
      complaintNote: j['complaint_note'] as String?,
      destLat: dest == null ? null : _d(dest['lat']),
      destLng: dest == null ? null : _d(dest['lng']),
      techLat: tech == null ? null : _d(tech['lat']),
      techLng: tech == null ? null : _d(tech['lng']),
      parts: ((j['parts'] as List?) ?? [])
          .map((e) => TechPart.fromJson(e as Map<String, dynamic>))
          .toList(),
      checks: ((j['checks'] as List?) ?? []).map((e) => e as String).toList(),
    );
  }
}

class TechHome {
  TechHome({
    required this.profile,
    required this.today,
    required this.waiting,
    required this.doneToday,
    this.next,
    required this.others,
    required this.unread,
  });

  final TechProfile profile;
  final int today;
  final int waiting;
  final int doneToday;
  final TechJob? next;
  final List<TechJob> others;
  final int unread;

  bool get hasActiveJob => next != null;

  factory TechHome.fromJson(Map<String, dynamic> j) {
    final stats = j['stats'] as Map<String, dynamic>;
    return TechHome(
      profile: TechProfile.fromJson(j['technician'] as Map<String, dynamic>),
      today: asInt(stats['today']),
      waiting: asInt(stats['waiting']),
      doneToday: asInt(stats['done_today']),
      next: j['next'] == null ? null : TechJob.fromJson(j['next'] as Map<String, dynamic>),
      others: ((j['others'] as List?) ?? [])
          .map((e) => TechJob.fromJson(e as Map<String, dynamic>))
          .toList(),
      unread: asInt(j['unread']),
    );
  }
}

class TechHistory {
  TechHistory({
    required this.from,
    required this.to,
    required this.count,
    required this.total,
    required this.jobs,
  });

  final DateTime from;
  final DateTime to;
  final int count;
  final double total;
  final List<TechJob> jobs;

  factory TechHistory.fromJson(Map<String, dynamic> j) => TechHistory(
        from: DateTime.parse(j['from'] as String),
        to: DateTime.parse(j['to'] as String),
        count: asInt(j['count']),
        total: asDouble(j['total']),
        jobs: ((j['history'] as List?) ?? [])
            .map((e) => TechJob.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class TechAccount {
  TechAccount({required this.profile, required this.services});

  final TechProfile profile;
  final List<String> services;

  factory TechAccount.fromJson(Map<String, dynamic> j) => TechAccount(
        profile: TechProfile.fromJson(j['technician'] as Map<String, dynamic>),
        services: ((j['services'] as List?) ?? []).map((e) => e as String).toList(),
      );
}
