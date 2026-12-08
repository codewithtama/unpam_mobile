import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/features/academic/domain/models/student_finance_model.dart';

void main() {
  group('StudentFinanceResponse', () {
    test('memetakan respons /api/keuangan dan menghitung total/lunas/sisa', () {
      final res = StudentFinanceResponse.fromJson({
        'semester': {
          'id_semester_registrasi': '20261',
          'nama_semester_registrasi': 'GANJIL 2026/2027',
        },
        'tagihan': [
          {
            'no_tagihan': '2610129828202201',
            'nomor_urut': '1',
            'keterangan': 'Registrasi',
            'total_tagihan': '550000',
            'channel': 'IBANKING',
            'tanggal_bayar': '2026-08-01 15:49:05.557000',
            'nama_tempat_bayar': 'Bank MANDIRI',
            'status': 'LUNAS',
          },
          {
            'no_tagihan': '2610129828202301',
            'nomor_urut': '2',
            'keterangan': 'ANGSURAN KE-2',
            'total_tagihan': '300000',
            'channel': null,
            'tanggal_bayar': null,
            'nama_tempat_bayar': null,
            'status': 'BELUM LUNAS',
          },
        ],
        'tagihan_lainnya': [],
        'tagihan_sp': [],
      });

      expect(res.semesterId, '20261');
      expect(res.semesterName, 'GANJIL 2026/2027');
      expect(res.allBills.length, 2);
      expect(res.totalAmount, 850000);
      expect(res.paidAmount, 550000);
      expect(res.unpaidAmount, 300000);
      expect(res.paidCount, 1);
      expect(res.unpaidCount, 1);
      expect(res.isAllPaid, isFalse);
      expect(res.tagihan.first.isPaid, isTrue);
      expect(res.tagihan.last.isPaid, isFalse);
    });
  });
}
