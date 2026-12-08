import 'package:intl/intl.dart';

class StudentFinanceResponse {
  final String semesterId;
  final String semesterName;
  final List<StudentBillItem> tagihan;
  final List<StudentBillItem> tagihanLainnya;
  final List<StudentBillItem> tagihanSp;

  const StudentFinanceResponse({
    required this.semesterId,
    required this.semesterName,
    required this.tagihan,
    required this.tagihanLainnya,
    required this.tagihanSp,
  });

  List<StudentBillItem> get allBills => [
        ...tagihan,
        ...tagihanLainnya,
        ...tagihanSp,
      ];

  int get totalAmount => allBills.fold<int>(0, (sum, b) => sum + b.totalTagihan);

  int get paidAmount => allBills
      .where((b) => b.isPaid)
      .fold<int>(0, (sum, b) => sum + b.totalTagihan);

  int get unpaidAmount => allBills
      .where((b) => !b.isPaid)
      .fold<int>(0, (sum, b) => sum + b.totalTagihan);

  int get paidCount => allBills.where((b) => b.isPaid).length;

  int get unpaidCount => allBills.where((b) => !b.isPaid).length;

  bool get isAllPaid => allBills.isNotEmpty && unpaidCount == 0;

  double get paidProgress =>
      totalAmount > 0 ? (paidAmount / totalAmount).clamp(0.0, 1.0) : 0.0;

  static List<StudentBillItem> _parseBillList(dynamic raw) {
    if (raw is! List) return const [];
    final items = raw
        .whereType<Map<String, dynamic>>()
        .map(StudentBillItem.fromJson)
        .toList();
    items.sort((a, b) => a.nomorUrut.compareTo(b.nomorUrut));
    return items;
  }

  factory StudentFinanceResponse.fromJson(Map<String, dynamic> json) {
    final sem = json['semester'];
    final semMap = sem is Map<String, dynamic> ? sem : const <String, dynamic>{};
    return StudentFinanceResponse(
      semesterId: semMap['id_semester_registrasi']?.toString().trim() ?? '',
      semesterName:
          semMap['nama_semester_registrasi']?.toString().trim() ?? 'Semester Aktif',
      tagihan: _parseBillList(json['tagihan']),
      tagihanLainnya: _parseBillList(json['tagihan_lainnya']),
      tagihanSp: _parseBillList(json['tagihan_sp']),
    );
  }

  static String formatRupiah(int amount) {
    final formatter = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    return formatter.format(amount);
  }
}

class StudentBillItem {
  final String noTagihan;
  final int nomorUrut;
  final String keterangan;
  final int totalTagihan;
  final String? channel;
  final String? tanggalBayar;
  final String? peruntukan;
  final String? namaTempatBayar;
  final String status;

  const StudentBillItem({
    required this.noTagihan,
    required this.nomorUrut,
    required this.keterangan,
    required this.totalTagihan,
    this.channel,
    this.tanggalBayar,
    this.peruntukan,
    this.namaTempatBayar,
    required this.status,
  });

  bool get isPaid => status.trim().toUpperCase() == 'LUNAS';

  String get formattedAmount => StudentFinanceResponse.formatRupiah(totalTagihan);

  String get formattedPaymentDate {
    final raw = (tanggalBayar ?? '').trim();
    if (raw.isEmpty) return '-';
    try {
      final dt = DateTime.parse(raw);
      return DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(dt);
    } catch (_) {
      return raw.split(' ').first;
    }
  }

  static int _parseAmount(dynamic value) {
    if (value is num) return value.round();
    final digits = (value?.toString() ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  factory StudentBillItem.fromJson(Map<String, dynamic> json) {
    return StudentBillItem(
      noTagihan: json['no_tagihan']?.toString().trim() ?? '',
      nomorUrut: int.tryParse(json['nomor_urut']?.toString().trim() ?? '') ?? 0,
      keterangan: json['keterangan']?.toString().trim() ?? 'Tagihan',
      totalTagihan: _parseAmount(json['total_tagihan']),
      channel: json['channel']?.toString().trim(),
      tanggalBayar: json['tanggal_bayar']?.toString().trim(),
      peruntukan: json['peruntukan']?.toString().trim(),
      namaTempatBayar: json['nama_tempat_bayar']?.toString().trim(),
      status: json['status']?.toString().trim() ?? 'BELUM LUNAS',
    );
  }
}
